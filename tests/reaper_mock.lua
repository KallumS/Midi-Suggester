--[[ A REAPER that records instead of doing, for test_place and test_ui.

     Written from the API documentation's signatures, not from what the
     scripts expect: a mock shaped by the code agrees with the code's bugs.
     (Starting Blocks learned that the hard way, with a TimeMap_GetTimeSigAtTime
     mock that had the same wrong return shape as the code that called it.)

     Anything the scripts call that is not here raises, so a call to a
     function REAPER does not have fails in the test, not in REAPER.

     The project: tracks in a list, items on tracks, notes in takes in PPQ at
     960 a quarter, one tempo (120 unless set) and one time signature.

     Several projects can be open: P.openProject() adds a tab and brings it to
     the front, P.showProject(p) goes back to one, P.closeProject(p) closes
     one. P.tracks, P.cursor, P.playing and P.playPos are the front one's.
     The project of 0 means the front one, as in REAPER.
]]

local P = {
  tracks = {}, selected = {}, editorTake = nil,
  tempo = 120, num = 4, den = 4,
  cursor = 0, playing = false, playPos = 0,
  undoDepth = 0, undoNames = {}, refreshDepth = 0,
  ext = {}, calls = {},
}

local PPQ = 960
local function qnPerSec() return P.tempo / 60 end
local function barQN() return P.num * 4 / P.den end

local guids = 0
local function guid()
  guids = guids + 1
  return ("{GUID-%d}"):format(guids)
end

function P.track(name, fxCount)
  local t = { kind = "track", name = name or "", items = {}, fx = fxCount or 0, ext = {}, alive = true, guid = guid() }
  P.tracks[#P.tracks + 1] = t
  return t
end

-- An item of notes given in quarter notes from its source's start. `source`
-- is what differs from an item just as imported: its length in quarter notes
-- (len), how far in the item starts (offset), its play rate, and loop = false.
function P.item(track, posQN, lenQN, notes, name, source)
  local take = { kind = "take", midi = true, notes = {}, name = name or "", sorted = true }
  local item = { kind = "item", track = track, pos = posQN / qnPerSec(), len = lenQN / qnPerSec(), take = take }
  take.item = item
  source = source or {}
  take.offset, take.rate, item.loop = source.offset or 0, source.rate or 1, source.loop ~= false
  take.length = source.len or lenQN
  for _, n in ipairs(notes or {}) do
    if not source.len then take.length = math.max(take.length, n.start + n.len) end
    take.notes[#take.notes + 1] = {
      sp = (n.start) * PPQ, ep = (n.start + n.len) * PPQ, pitch = n.pitch,
      vel = n.vel or 100, muted = n.muted or false, chan = 0,
    }
  end
  track.items[#track.items + 1] = item
  return item
end

-- What belongs to one project, kept in P while it is in front and put away
-- in its own table while it is not.
local OWN = { "tracks", "selected", "editorTake", "cursor", "playing", "playPos" }
local function blank() return { kind = "project", tracks = {}, selected = {}, cursor = 0, playing = false, playPos = 0 } end
P.projects = { blank() }
P.front = P.projects[1]
function P.showProject(p)
  for _, k in ipairs(OWN) do P.front[k] = P[k] end
  P.front = p
  for _, k in ipairs(OWN) do P[k] = p[k] end
end
function P.openProject()
  local p = blank()
  P.projects[#P.projects + 1] = p
  P.showProject(p)
  return p
end
function P.closeProject(p)
  for i, q in ipairs(P.projects) do if q == p then table.remove(P.projects, i) end end
  if P.front == p then P.showProject(P.projects[1]) end
end
local function isOpen(p)
  for _, q in ipairs(P.projects) do if q == p then return true end end
  return false
end
-- Where a project's own things are now: P for the front one.
local function own(p)
  if p == 0 or p == nil or p == P.front then return P end
  if not isOpen(p) then error("a project that is not open") end
  return p
end

-- A track's place, and the list it is in, whichever project that is.
local function indexOf(track)
  for _, p in ipairs(P.projects) do
    for i, t in ipairs(own(p).tracks) do if t == track then return i, own(p).tracks end end
  end
end

-- Where the take's source starts: the item's start, less the offset into it.
local function takeStartQN(take)
  return take.item.pos * qnPerSec() - (take.offset or 0) / (take.rate or 1)
end
local function takePPQ(take) return PPQ * (take.rate or 1) end


local api = {
  -- Selection and takes
  CountSelectedMediaItems = function(_) return #P.selected end,
  GetSelectedMediaItem = function(_, i) return P.selected[i + 1] end,
  GetActiveTake = function(item) return item.take end,
  TakeIsMIDI = function(take) return take.midi end,
  MIDIEditor_GetActive = function() return P.editorTake and "editor" or nil end,
  MIDIEditor_GetTake = function(_) return P.editorTake end,
  GetMediaItemTake_Item = function(take) return take.item end,
  GetMediaItem_Track = function(item) return item.track end,
  GetTakeName = function(take) return take.name end,
  GetMediaItemInfo_Value = function(item, parm)
    if parm == "D_POSITION" then return item.pos end
    if parm == "D_LENGTH" then return item.len end
    if parm == "B_LOOPSRC" then return item.loop and 1 or 0 end
    error("mock has no item parm " .. parm)
  end,

  GetMediaItemTake_Source = function(take) return { kind = "source", take = take } end,
  -- number retval, boolean lengthIsQN = GetMediaSourceLength(PCM_source source)
  GetMediaSourceLength = function(source) return source.take.length, true end,
  GetMediaItemTakeInfo_Value = function(take, parm)
    if parm == "D_PLAYRATE" then return take.rate or 1 end
    error("mock has no take parm " .. parm)
  end,

  -- Projects
  -- ReaProject retval, optional string projfn = EnumProjects(integer idx); -1 is the front one
  EnumProjects = function(idx)
    local p = idx == -1 and P.front or P.projects[idx + 1]
    if p then return p, "" end
  end,

  -- Time
  TimeMap2_timeToQN = function(_, t) return t * qnPerSec() end,
  TimeMap2_QNToTime = function(_, qn) return qn / qnPerSec() end,
  -- integer retval, optional number qnMeasureStart, optional number qnMeasureEnd
  TimeMap_QNToMeasures = function(_, qn)
    local b = barQN()
    local idx = math.floor(qn / b + 1e-9)
    return idx + 1, idx * b, (idx + 1) * b
  end,
  -- integer timesig_num, integer timesig_denom, number tempo: no retval first.
  TimeMap_GetTimeSigAtTime = function(_, _) return P.num, P.den, P.tempo end,

  -- MIDI
  -- integer retval, integer notecnt, integer ccevtcnt, integer textsyxevtcnt
  MIDI_CountEvts = function(take) return 1, #take.notes, 0, 0 end,
  -- boolean retval, boolean selected, boolean muted, number startppqpos,
  -- number endppqpos, integer chan, integer pitch, integer vel
  MIDI_GetNote = function(take, i)
    local n = take.notes[i + 1]
    if not n then return false end
    return true, false, n.muted, n.sp, n.ep, n.chan, n.pitch, n.vel
  end,
  MIDI_GetProjQNFromPPQPos = function(take, ppq) return takeStartQN(take) + ppq / takePPQ(take) end,
  MIDI_GetPPQPosFromProjQN = function(take, qn) return (qn - takeStartQN(take)) * takePPQ(take) end,
  MIDI_InsertNote = function(take, sel, muted, sp, ep, chan, pitch, vel, noSort)
    take.notes[#take.notes + 1] = { sp = sp, ep = ep, pitch = pitch, vel = vel, chan = chan,
                                    muted = muted, noSort = noSort }
    take.sorted = false
    return true
  end,
  MIDI_Sort = function(take) take.sorted = true end,
  GetSetMediaItemTakeInfo_String = function(take, parm, value, set)
    if parm ~= "P_NAME" then error("mock has no take string " .. parm) end
    if set then take.name = value end
    return true, take.name
  end,
  CreateNewMIDIItemInProj = function(track, t0, t1, qnIn)
    if qnIn then error("the scripts pass seconds") end
    if track.refuses then return nil end
    local take = { kind = "take", midi = true, notes = {}, name = "", sorted = true }
    local item = { kind = "item", track = track, pos = t0, len = t1 - t0, take = take }
    take.item = item
    track.items[#track.items + 1] = item
    return item
  end,

  -- Tracks
  CountTracks = function(p) return #own(p).tracks end,
  GetTrack = function(p, i) return own(p).tracks[i + 1] end,
  GetTrackGUID = function(track) return track.guid end,
  InsertTrackAtIndex = function(idx, defaults)
    local t = { kind = "track", name = "", items = {}, fx = 0, ext = {}, alive = true, guid = guid() }
    table.insert(P.tracks, idx + 1, t)
  end,
  DeleteTrack = function(track)
    local i, list = indexOf(track)
    if not i then error("deleting a track that is not in any open project") end
    table.remove(list, i)
    track.alive = false
  end,
  -- The project is ignored when the pointer is itself a project.
  ValidatePtr2 = function(p, ptr, kind)
    if kind == "ReaProject*" then return isOpen(ptr) end
    if kind ~= "MediaTrack*" then error("mock validates tracks and projects only") end
    if not ptr or not ptr.alive then return false end
    for _, t in ipairs(own(p).tracks) do if t == ptr then return true end end
    return false
  end,
  GetMediaTrackInfo_Value = function(track, parm)
    if parm == "IP_TRACKNUMBER" then return indexOf(track) or 0 end
    error("mock has no track parm " .. parm)
  end,
  GetSetMediaTrackInfo_String = function(track, parm, value, set)
    if parm == "P_NAME" then
      if set then track.name = value end
      return true, track.name
    end
    local key = parm:match("^P_EXT:(.+)$")
    if key then
      if set then track.ext[key] = value end
      return true, track.ext[key] or ""
    end
    error("mock has no track string " .. parm)
  end,
  TrackFX_GetCount = function(track) return track.fx end,
  TrackFX_CopyToTrack = function(src, fx, dest, destFx, move)
    if move then error("the scripts copy FX, never move them") end
    if fx >= src.fx then error("copying an FX the source does not have") end
    dest.fx = dest.fx + 1
    dest.copiedFrom = src
  end,

  -- Transport
  GetCursorPositionEx = function(p) return own(p).cursor end,
  SetEditCurPos2 = function(p, t, moveview, seekplay) own(p).cursor = t end,
  OnPlayButtonEx = function(p)
    own(p).playing = true; own(p).playPos = own(p).cursor; P.calls.play = (P.calls.play or 0) + 1
  end,
  OnStopButtonEx = function(p) own(p).playing = false; P.calls.stop = (P.calls.stop or 0) + 1 end,
  GetPlayStateEx = function(p) return own(p).playing and 1 or 0 end,
  GetPlayPositionEx = function(p) return own(p).playPos end,

  -- Housekeeping
  Undo_BeginBlock = function() P.undoDepth = P.undoDepth + 1 end,
  Undo_EndBlock = function(name, flags)
    P.undoDepth = P.undoDepth - 1
    if P.undoDepth < 0 then error("Undo_EndBlock without a begin") end
    if type(name) ~= "string" or name == "" then error("an undo block needs a name") end
    P.undoNames[#P.undoNames + 1] = name
  end,
  PreventUIRefresh = function(n)
    P.refreshDepth = P.refreshDepth + n
    if P.refreshDepth < 0 then error("PreventUIRefresh went negative") end
  end,
  TrackList_AdjustWindows = function() end,
  UpdateArrange = function() end,

  -- Settings
  GetExtState = function(s, k) return P.ext[s .. ":" .. k] or "" end,
  SetExtState = function(s, k, v, persist) P.ext[s .. ":" .. k] = v end,

  -- string GetOS(): "Win32", "Win64", "OSX32", "OSX64", "macOS-arm64", or "Other"
  GetOS = function() return P.os end,

  -- integer ShowMessageBox(string msg, string title, integer type)
  -- type 0 OK, 1 OK/Cancel, 2 Abort/Retry/Ignore, 3 Yes/No/Cancel, 4 Yes/No,
  -- 5 Retry/Cancel; returns 1 OK, 2 Cancel, 3 Abort, 4 Retry, 5 Ignore, 6 Yes, 7 No.
  -- The test answers with P.answer (OK unless it says otherwise).
  ShowMessageBox = function(msg, title, kind)
    if type(msg) ~= "string" or type(title) ~= "string" or math.type(kind) ~= "integer" then
      error("ShowMessageBox(msg, title, type)")
    end
    P.calls.ask = (P.calls.ask or 0) + 1
    P.asked = { msg = msg, title = title, kind = kind }
    return P.answer or 1
  end,
}

function P.install()
  reaper = setmetatable({}, {
    __index = function(_, k)
      local f = api[k]
      if f == nil then error("the script called reaper." .. tostring(k) .. ", which the mock does not have") end
      return f
    end,
    __newindex = function(_, k, v) api[k] = v end,
  })
  return reaper
end

function P.reset()
  P.projects = { blank() }
  P.front = P.projects[1]
  P.tracks, P.selected, P.editorTake = {}, {}, nil
  P.tempo, P.num, P.den = 120, 4, 4
  P.cursor, P.playing, P.playPos = 0, false, 0
  P.undoDepth, P.undoNames, P.refreshDepth = 0, {}, 0
  P.calls = {}
  P.os = P.os or "macOS-arm64"
end

return P
