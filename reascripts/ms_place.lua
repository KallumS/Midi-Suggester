--[[ Midi Suggester - everything that talks to REAPER.

     Reading the MIDI that was imported, putting a suggestion into the
     project, and letting it be heard first. Nothing here draws, so
     tests/test_place.lua can run it against a REAPER that only records what
     it is asked to do.

     Every signature used here was checked against REAPER's API
     documentation, not guessed: TimeMap_GetTimeSigAtTime returns
     num, denom, tempo with no retval in front, and TimeMap_QNToMeasures
     returns the measure index first and the measure's start and end in
     quarter notes after it.
]]

local M = {}

M.OK, M.NOTHING, M.NO_ITEM, M.FAILED, M.ELSEWHERE = 0, 1, 2, 3, 4

-- Marks the audition track, so one left behind by a crash can be found and
-- removed the next time the script starts.
M.EXT_KEY    = "P_EXT:MidiSuggester"
M.PREVIEW    = "preview"
M.PREVIEW_NAME = "Midi Suggester Audition"

------------------------------------------------------------------------------
-- Reading
------------------------------------------------------------------------------

--[[  The takes to read: every selected MIDI item, or - if none is selected -
      whatever the MIDI editor has open. An imported .mid file lands in the
      project as a MIDI item, so "select it" is the whole of importing. ]]
function M.sourceTakes()
  local takes = {}
  for i = 0, reaper.CountSelectedMediaItems(0) - 1 do
    local item = reaper.GetSelectedMediaItem(0, i)
    local take = item and reaper.GetActiveTake(item)
    if take and reaper.TakeIsMIDI(take) then takes[#takes + 1] = take end
  end
  if #takes == 0 and reaper.MIDIEditor_GetActive then
    local editor = reaper.MIDIEditor_GetActive()
    local take = editor and reaper.MIDIEditor_GetTake(editor)
    if take and reaper.TakeIsMIDI(take) then takes[1] = take end
  end
  return takes
end

-- The project in the front tab.
function M.project() return (reaper.EnumProjects(-1)) end

-- A loop shorter than this, in quarter notes, is read once: it is a slip of
-- the mouse, not music, and would come round thousands of times.
M.SHORTEST_PASS = 1 / 16

-- The beat the ear counts in, in quarter notes: a quarter in 4/4, an eighth
-- in 5/8, a dotted quarter in 6/8 and 12/8.
function M.pulse(num, den)
  if den == 8 and num % 3 == 0 and num > 3 then return 1.5 end
  return 4 / den
end

--[[  How often a take comes round inside its item: the quarter note its first
      pass starts at, how long a pass is, and the first and last pass that
      reach into the item. An item with Loop Source off, or no longer than
      its source, is one pass. MIDI's length comes in the source's own
      quarter notes, so a play rate of 2 halves it. ]]
local function passes(item, take, pos, itemStart, itemEnd)
  local start = reaper.MIDI_GetProjQNFromPPQPos(take, 0)
  if reaper.GetMediaItemInfo_Value(item, "B_LOOPSRC") ~= 1 then return start, nil, 0, 0 end
  local length, inQN = reaper.GetMediaSourceLength(reaper.GetMediaItemTake_Source(take))
  local rate = reaper.GetMediaItemTakeInfo_Value(take, "D_PLAYRATE")
  if not length or length <= 0 or not rate or rate <= 0 then return start, nil, 0, 0 end
  length = length / rate
  if not inQN then length = reaper.TimeMap2_timeToQN(0, pos + length) - itemStart end
  if length < M.SHORTEST_PASS then return start, nil, 0, 0 end
  return start, length, math.floor((itemStart - start) / length + 1e-6),
         math.ceil((itemEnd - start) / length - 1e-6) - 1
end

--[[  The notes, ready for the engine: in quarter notes, counted from the bar
      line at or before the first selected item, so the engine's bars are the
      project's bars. Muted notes are left out, and so is anything outside
      the item's edges - a trimmed item plays only what is inside it. A looped
      item is read as it plays, every time round.

      Returns a source table, or nil and NO_ITEM / NOTHING. ]]
function M.read()
  local takes = M.sourceTakes()
  if #takes == 0 then return nil, M.NO_ITEM end

  local firstPos, firstTrack, name
  for _, take in ipairs(takes) do
    local item = reaper.GetMediaItemTake_Item(take)
    local pos = reaper.GetMediaItemInfo_Value(item, "D_POSITION")
    if not firstPos or pos < firstPos then
      firstPos, firstTrack = pos, reaper.GetMediaItem_Track(item)
      name = reaper.GetTakeName(take)
    end
  end

  local startQN = reaper.TimeMap2_timeToQN(0, firstPos)
  -- A hair past the item's start, so an item that begins exactly on a bar
  -- line is counted in that bar and not the one before it.
  local _, barStart, barEnd = reaper.TimeMap_QNToMeasures(0, startQN + 1e-6)
  local num, den = reaper.TimeMap_GetTimeSigAtTime(0, firstPos)
  if not num or num <= 0 or not den or den <= 0 then num, den = 4, 4 end
  local barBeats = barEnd - barStart
  if not barBeats or barBeats <= 0 then barBeats = num * 4 / den end

  local notes = {}
  for _, take in ipairs(takes) do
    local item = reaper.GetMediaItemTake_Item(take)
    local pos = reaper.GetMediaItemInfo_Value(item, "D_POSITION")
    local len = reaper.GetMediaItemInfo_Value(item, "D_LENGTH")
    local itemStart = reaper.TimeMap2_timeToQN(0, pos)
    local itemEnd = reaper.TimeMap2_timeToQN(0, pos + len)
    local first, length, from, to = passes(item, take, pos, itemStart, itemEnd)
    local _, count = reaper.MIDI_CountEvts(take)
    for i = 0, count - 1 do
      local ok, _, muted, sp, ep, _, pitch, vel = reaper.MIDI_GetNote(take, i)
      if ok and not muted then
        local on = reaper.MIDI_GetProjQNFromPPQPos(take, sp)
        local off = reaper.MIDI_GetProjQNFromPPQPos(take, ep)
        -- Each pass plays only what is inside the source.
        if length then off = math.min(off, first + length) end
        for pass = from, to do
          local shift = pass * (length or 0)
          local s, e = math.max(itemStart, on + shift), math.min(itemEnd, off + shift)
          if e - s > 1e-6 then
            notes[#notes + 1] = { pitch = pitch, start = s - barStart, len = e - s, vel = vel }
          end
        end
      end
    end
  end
  if #notes == 0 then return nil, M.NOTHING end
  table.sort(notes, function(a, b)
    if a.start ~= b.start then return a.start < b.start end
    return a.pitch < b.pitch
  end)

  return {
    notes = notes, barBeats = barBeats, pulse = M.pulse(num, den),
    num = num, den = den, originQN = barStart, track = firstTrack,
    trackId = reaper.GetTrackGUID(firstTrack), project = M.project(),
    name = (name and name ~= "") and name or "MIDI item", items = #takes,
  }
end

------------------------------------------------------------------------------
-- Writing
------------------------------------------------------------------------------

local function validTrack(project, track)
  return track ~= nil and reaper.ValidatePtr2(project, track, "MediaTrack*")
end

--[[  The source's track, or nil when what is open is not where it came from:
      another project tab is in front, another project was opened in the same
      tab, or the track was deleted. Undo can hand the same track back as a
      new pointer, so a lost one is looked for by its GUID. ]]
function M.sourceTrack(source)
  if M.project() ~= source.project then return nil end
  if validTrack(source.project, source.track) then return source.track end
  for i = 0, reaper.CountTracks(source.project) - 1 do
    local track = reaper.GetTrack(source.project, i)
    if reaper.GetTrackGUID(track) == source.trackId then
      source.track = track
      return track
    end
  end
end

--[[  A new track straight under the source, carrying a copy of the source's
      FX. A new empty track is silent, and someone who has just imported a
      melody onto a piano wants the chords on a piano too - so they hear the
      suggestion the moment it lands, and can change the instrument after.
      `made.track` is set the moment the track exists, so that whatever goes
      wrong after it can be taken away. ]]
local function newTrackBelow(src, name, made)
  local idx = reaper.GetMediaTrackInfo_Value(src, "IP_TRACKNUMBER")   -- 1-based, so the slot after it
  reaper.InsertTrackAtIndex(idx, true)
  local track = reaper.GetTrack(0, idx)
  made.track = track
  reaper.GetSetMediaTrackInfo_String(track, "P_NAME", name, true)
  for fx = 0, reaper.TrackFX_GetCount(src) - 1 do
    reaper.TrackFX_CopyToTrack(src, fx, track, fx, false)
  end
  return track
end

local function fill(track, notes, beats, source, name)
  local t0 = reaper.TimeMap2_QNToTime(0, source.originQN)
  local t1 = reaper.TimeMap2_QNToTime(0, source.originQN + beats)
  local item = reaper.CreateNewMIDIItemInProj(track, t0, t1, false)
  if not item then error("REAPER made no item", 0) end
  local take = reaper.GetActiveTake(item)
  for _, n in ipairs(notes) do
    local sp = reaper.MIDI_GetPPQPosFromProjQN(take, source.originQN + n.start)
    local ep = reaper.MIDI_GetPPQPosFromProjQN(take, source.originQN + n.start + n.len)
    -- The last argument is noSort: every note in the batch, then one sort.
    if reaper.MIDI_InsertNote(take, false, false, sp, ep, 0, n.pitch, n.vel or 100, true) == false then
      error("REAPER refused a note", 0)
    end
  end
  reaper.MIDI_Sort(take)
  reaper.GetSetMediaItemTakeInfo_String(take, "P_NAME", name, true)
end

--[[  The suggestion on a new track: all of it, or nothing. Whatever goes
      wrong on the way, the half-made track is taken away and the screen is
      let go. Returns the track, or nil and what went wrong. ]]
local function build(src, notes, beats, source, name, mark)
  local made = {}
  reaper.PreventUIRefresh(1)
  local fine, err = pcall(function()
    local track = newTrackBelow(src, name, made)
    if mark then reaper.GetSetMediaTrackInfo_String(track, M.EXT_KEY, mark, true) end
    fill(track, notes, beats, source, name)
  end)
  if not fine and validTrack(source.project, made.track) then reaper.DeleteTrack(made.track) end
  reaper.PreventUIRefresh(-1)
  if not fine then return nil, tostring(err) end
  return made.track
end

-- Puts a suggestion into the project, on its own new track under the
-- source, lined up with it bar for bar. One undo step. Returns OK, or why
-- not - with FAILED, what went wrong as well.
function M.insert(notes, beats, source, name)
  if not notes or #notes == 0 then return M.NOTHING end
  local src = M.sourceTrack(source)
  if not src then return M.ELSEWHERE end
  reaper.Undo_BeginBlock()
  local track, err = build(src, notes, beats, source, name)
  reaper.TrackList_AdjustWindows(false)
  reaper.UpdateArrange()
  reaper.Undo_EndBlock("Midi Suggester: " .. name, -1)   -- a refusal still closes its block
  if not track then return M.FAILED, err end
  return M.OK
end

------------------------------------------------------------------------------
-- Hearing one first
--
-- The suggestion goes on a temporary track under the source and the project
-- plays from the source's first bar, so it is heard with the melody or the
-- chords it was written for, through the source's own instrument. Stopping -
-- here, or with REAPER's own transport, or by reaching the end - takes the
-- track away again and puts the edit cursor back where it was.
--
-- The temporary track is added and removed outside any undo block, so it
-- leaves nothing in the undo history; it is marked so that one left behind
-- by a crash is swept up the next time the script starts.
------------------------------------------------------------------------------

-- Everything below names the audition's own project, because another tab may
-- have come to the front since it started.
local audition = { track = nil, project = nil, stopAt = 0, startAt = 0, cursor = 0 }
M.audition = audition

function M.auditionStop()
  local track, project = audition.track, audition.project
  if not track then return end
  audition.track, audition.project = nil, nil
  -- Its project was closed, and took the track with it.
  if not reaper.ValidatePtr2(0, project, "ReaProject*") then return end
  if reaper.GetPlayStateEx(project) & 1 == 1 then reaper.OnStopButtonEx(project) end
  if validTrack(project, track) then
    reaper.DeleteTrack(track)
    reaper.SetEditCurPos2(project, audition.cursor, false, false)
  end
  reaper.TrackList_AdjustWindows(false)
  reaper.UpdateArrange()
end

function M.auditionStart(notes, beats, source)
  M.auditionStop()
  if not notes or #notes == 0 then return M.NOTHING end
  local src = M.sourceTrack(source)
  if not src then return M.ELSEWHERE end
  local track, err = build(src, notes, beats, source, M.PREVIEW_NAME, M.PREVIEW)
  if not track then return M.FAILED, err end
  audition.track, audition.project = track, source.project
  audition.cursor = reaper.GetCursorPositionEx(source.project)
  audition.startAt = reaper.TimeMap2_QNToTime(0, source.originQN)
  audition.stopAt = reaper.TimeMap2_QNToTime(0, source.originQN + beats)
  reaper.SetEditCurPos2(source.project, audition.startAt, false, false)
  reaper.OnPlayButtonEx(source.project)
  return M.OK
end

function M.auditioning() return audition.track ~= nil end

-- Called every frame, whether or not the window is drawn. Returns how far
-- through the audition is, 0 to 1, or nil once it has stopped for any
-- reason - going to another project is one.
function M.auditionTick()
  if not audition.track then return nil end
  if M.project() ~= audition.project or not validTrack(audition.project, audition.track)
     or reaper.GetPlayStateEx(audition.project) & 1 == 0 then
    M.auditionStop()
    return nil
  end
  local at = reaper.GetPlayPositionEx(audition.project)
  if at >= audition.stopAt then M.auditionStop(); return nil end
  local span = math.max(audition.stopAt - audition.startAt, 1e-9)
  return math.max(0, math.min(1, (at - audition.startAt) / span))
end

-- Removes any audition track a crash left behind, in every open project.
function M.sweep()
  local p = 0
  local project = reaper.EnumProjects(p)
  while project do
    for i = reaper.CountTracks(project) - 1, 0, -1 do
      local track = reaper.GetTrack(project, i)
      local _, mark = reaper.GetSetMediaTrackInfo_String(track, M.EXT_KEY, "", false)
      if mark == M.PREVIEW then reaper.DeleteTrack(track) end
    end
    p = p + 1
    project = reaper.EnumProjects(p)
  end
end

return M
