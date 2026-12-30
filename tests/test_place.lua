--[[ Everything that touches REAPER, against a REAPER that only records.

       lua5.4 tests/test_place.lua
]]

local HERE = (arg and arg[0] or ""):match("^(.*)[/\\]") or "."
local C = dofile(HERE .. "/check.lua")
local ok, eq = C.ok, C.eq
local P = dofile(HERE .. "/reaper_mock.lua")
P.install()
local Place = dofile(C.SCRIPTS .. "ms_place.lua")
local F = dofile(HERE .. "/fixtures.lua")

------------------------------------------------------------------------------
-- Reading
------------------------------------------------------------------------------

do
  P.reset()
  local src, why = Place.read()
  eq(src, nil, "nothing selected, nothing read")
  eq(why, Place.NO_ITEM, "and it says why")
end

do
  -- Twinkle, on a track, starting at bar 3 (quarter note 8).
  P.reset()
  local tr = P.track("Piano", 2)
  local item = P.item(tr, 8, 16, F.twinkle, "Twinkle")
  P.selected = { item }
  local src = Place.read()
  eq(#src.notes, #F.twinkle, "every note read")
  eq(src.notes[1].start, 0, "counted from the item's bar line")
  eq(src.originQN, 8, "which is quarter note 8")
  eq(src.barBeats, 4, "4/4")
  eq(src.pulse, 1, "counted in quarters")
  eq(src.notes[#src.notes].start, 14, "the last note on beat 15")
  eq(src.name, "Twinkle", "the take's name")
  eq(src.track, tr, "and its track")
end

do
  -- An item that starts part-way through a bar keeps the bar's counting:
  -- a pickup note on beat 4 of bar 1 is at 3, not 0.
  P.reset()
  local tr = P.track("Lead")
  P.selected = { P.item(tr, 3, 5, { { pitch = 67, start = 0, len = 1 }, { pitch = 72, start = 1, len = 4 } }) }
  local src = Place.read()
  eq(src.originQN, 0, "a pickup counts from the bar before")
  eq(src.notes[1].start, 3, "on beat four")
end

do
  -- Muted notes and anything outside a trimmed item are left out.
  P.reset()
  local tr = P.track("Lead")
  local item = P.item(tr, 0, 4, {
    { pitch = 60, start = 0, len = 1 },
    { pitch = 62, start = 1, len = 1, muted = true },
    { pitch = 64, start = 3, len = 3 },     -- rings past the item's end
    { pitch = 65, start = 5, len = 1 },     -- starts after it
  })
  P.selected = { item }
  local src = Place.read()
  eq(#src.notes, 2, "the muted note and the one past the end are gone")
  eq(src.notes[2].len, 1, "a note ringing past the end is cut at it")
end

do
  -- Several items read as one piece, counted from the earliest.
  P.reset()
  local tr = P.track("Keys")
  local a = P.item(tr, 4, 4, { { pitch = 60, start = 0, len = 4 } })
  local b = P.item(tr, 8, 4, { { pitch = 67, start = 0, len = 4 } })
  P.selected = { b, a }
  local src = Place.read()
  eq(src.items, 2, "two items")
  eq(src.originQN, 4, "counted from the earlier one")
  eq(src.notes[2].start, 4, "the later one a bar on")
end

do
  -- Nothing selected, but the MIDI editor has a take open.
  P.reset()
  local tr = P.track("Keys")
  local item = P.item(tr, 0, 4, { { pitch = 60, start = 0, len = 4 } })
  P.editorTake = item.take
  local src = Place.read()
  ok(src and #src.notes == 1, "the MIDI editor's take is read")
end

do
  -- An item of audio, or an empty one.
  P.reset()
  local tr = P.track("Keys")
  local item = P.item(tr, 0, 4, {})
  P.selected = { item }
  local src, why = Place.read()
  eq(why, Place.NOTHING, "an empty item has nothing to read")
  item.take.midi = false
  src, why = Place.read()
  eq(why, Place.NO_ITEM, "an audio item is not a MIDI item")
end

do
  -- 6/8 is counted in dotted quarters, and a bar is three quarter notes.
  P.reset()
  P.num, P.den = 6, 8
  local tr = P.track("Lead")
  P.selected = { P.item(tr, 0, 6, { { pitch = 60, start = 0, len = 1 } }) }
  local src = Place.read()
  eq(src.barBeats, 3, "a bar of 6/8 is three quarter notes")
  eq(src.pulse, 1.5, "counted in dotted quarters")
  eq(Place.pulse(3, 4), 1, "3/4 in quarters")
  eq(Place.pulse(7, 8), 0.5, "7/8 in eighths")
  eq(Place.pulse(2, 2), 2, "cut time in halves")
end

do
  -- A looped item is read as it plays: every pass, the last cut at the item's end.
  local function read(pos, len, notes, source)
    P.reset()
    P.selected = { P.item(P.track("Keys"), pos, len, notes, "Loop", source) }
    local out = {}
    for _, n in ipairs(Place.read().notes) do out[#out + 1] = ("%d@%g+%g"):format(n.pitch, n.start, n.len) end
    return table.concat(out, " ")
  end
  local two = { { pitch = 60, start = 0, len = 1 }, { pitch = 64, start = 2, len = 2 } }
  eq(read(0, 11, two, { len = 4 }), "60@0+1 64@2+2 60@4+1 64@6+2 60@8+1 64@10+1", "every pass of a loop")
  eq(read(0, 11, two, { len = 4, loop = false }), "60@0+1 64@2+2", "with Loop Source off, one")
  eq(read(0, 4, two, { len = 4 }), "60@0+1 64@2+2", "an item as long as its source is one pass")
  eq(read(8, 8, two, { len = 4, offset = 2 }), "64@0+2 60@2+1 64@4+2 60@6+1",
     "an item starting part-way into its source")
  eq(read(0, 4, two, { len = 4, offset = -1 }), "64@0+1 60@1+1 64@3+1",
     "an item pulled out to the left plays the end of the loop first")
  eq(read(0, 4, two, { len = 4, rate = 2 }), "60@0+0.5 64@1+1 60@2+0.5 64@3+1", "at double speed, twice as often")
  eq(read(0, 8, { { pitch = 60, start = 3, len = 4 } }, { len = 4 }), "60@3+1 60@7+1",
     "a note ringing past the loop is cut where it comes round")
  eq(read(0, 8, { { pitch = 60, start = 0, len = 0.001 } }, { len = 0.001 }), "60@0+0.001",
     "a sliver of a loop is read once")
end

------------------------------------------------------------------------------
-- Inserting
------------------------------------------------------------------------------

local function setup()
  P.reset()
  local drums = P.track("Drums", 1)
  local piano = P.track("Piano", 2)
  local bass = P.track("Bass", 1)
  P.selected = { P.item(piano, 8, 16, F.twinkle, "Twinkle") }
  return Place.read(), piano, drums, bass
end

do
  local src, piano = setup()
  local notes = { { pitch = 48, start = 0, len = 4, vel = 100 }, { pitch = 53, start = 4, len = 4, vel = 100 } }
  eq(Place.insert(notes, 16, src, "Chords: I IV"), Place.OK, "inserted")
  eq(#P.tracks, 4, "on a new track")
  local new = P.tracks[3]
  eq(P.tracks[2], piano, "the source stays where it was")
  eq(new.name, "Chords: I IV", "named for what is on it")
  eq(new.fx, 2, "carrying a copy of the source's two FX")
  eq(new.copiedFrom, piano, "copied from the source")
  eq(P.tracks[4].name, "Bass", "and the track that was under it is under it still")
  local item = new.items[1]
  eq(item.pos * 2, 8, "lined up with the source's bar line")
  eq(item.len * 2, 16, "and as long as the piece")
  eq(#item.take.notes, 2, "both notes")
  eq(item.take.notes[2].sp, 4 * 960, "in the right place")
  ok(item.take.notes[1].noSort and item.take.sorted, "inserted unsorted, then sorted once")
  eq(item.take.name, "Chords: I IV", "the take named too")
  eq(P.undoDepth, 0, "the undo block closed")
  eq(P.undoNames[#P.undoNames], "Midi Suggester: Chords: I IV", "one named undo step")
  eq(P.refreshDepth, 0, "UI refresh let go")
end

do
  local src = setup()
  eq(Place.insert({}, 16, src, "x"), Place.NOTHING, "nothing to insert")
  eq(#P.tracks, 3, "and no track made")
end

do
  -- REAPER refusing the item still closes the undo block, and leaves no
  -- empty track behind.
  local src = setup()
  local realInsert = reaper.InsertTrackAtIndex
  reaper.InsertTrackAtIndex = function(idx, d) realInsert(idx, d); P.tracks[idx + 1].refuses = true end
  eq(Place.insert({ { pitch = 60, start = 0, len = 1 } }, 16, src, "x"), Place.FAILED, "refused")
  reaper.InsertTrackAtIndex = realInsert
  eq(P.undoDepth, 0, "the undo block still closed")
  eq(#P.tracks, 3, "and the empty track taken away")
end

do
  -- REAPER refusing any one note takes the whole track away and says so,
  -- rather than leaving part of a suggestion and calling it done.
  local src = setup()
  local real, calls = reaper.MIDI_InsertNote, 0
  reaper.MIDI_InsertNote = function(...)
    calls = calls + 1
    if calls == 2 then return false end
    return real(...)
  end
  local r, err = Place.insert(F.twinkle, 16, src, "x")
  eq(r, Place.FAILED, "a refused note is a failure")
  eq(err, "REAPER refused a note", "which says what went wrong")
  eq(#P.tracks, 3, "with no half-made track")
  eq(P.undoDepth, 0, "the undo block closed")
  eq(P.refreshDepth, 0, "and the screen let go")
  eq(Place.auditionStart(F.twinkle, 16, src), Place.OK, "one refusal does not stop the next try")
  Place.auditionStop()
  calls = 1
  eq(Place.auditionStart(F.twinkle, 16, src), Place.FAILED, "an audition is refused the same way")
  eq(#P.tracks, 3, "and leaves nothing")
  ok(not P.playing and not Place.auditioning(), "nor plays")
  reaper.MIDI_InsertNote = real
end

-- An error anywhere on the way - in the notes, or while the track is still
-- being made - is tidied up as a refusal is.
for _, call in ipairs({ "MIDI_InsertNote", "TrackFX_CopyToTrack", "CreateNewMIDIItemInProj", "MIDI_Sort" }) do
  local src = setup()
  local real = reaper[call]
  reaper[call] = function() error("boom") end
  local fine, r, err = pcall(Place.insert, F.twinkle, 16, src, "x")
  reaper[call] = real
  ok(fine and r == Place.FAILED, call .. " raising is a failure, not a crash")
  ok(tostring(err):find("boom", 1, true), call .. ": what was raised is passed on")
  eq(#P.tracks, 3, call .. ": no half-made track")
  eq(P.undoDepth, 0, call .. ": the undo block closed")
  eq(P.refreshDepth, 0, call .. ": the screen let go")
end

------------------------------------------------------------------------------
-- The source's own project
------------------------------------------------------------------------------

local NOTE = { { pitch = 60, start = 0, len = 4, vel = 100 } }

do
  -- Another project in front: nothing is put in it.
  local src, piano = setup()
  local home = P.front
  P.openProject()
  P.track("Other", 1)
  eq(Place.insert(NOTE, 16, src, "x"), Place.ELSEWHERE, "no insert into another project")
  eq(Place.auditionStart(NOTE, 16, src), Place.ELSEWHERE, "and no audition in it")
  eq(#P.tracks, 1, "which is left as it was")
  eq(#P.undoNames, 0, "with no undo step")
  ok(not P.playing, "and not playing")
  P.showProject(home)
  eq(Place.insert(NOTE, 16, src, "x"), Place.OK, "back in its own project it inserts")
  eq(P.tracks[2], piano, "under the source")
  eq(P.tracks[3].name, "x", "as it always did")
end

do
  -- Another project opened in the same tab: the same project pointer, but
  -- none of the same tracks. A deleted source track looks just like it.
  local src = setup()
  P.tracks = {}
  P.track("Other", 1)
  eq(Place.insert(NOTE, 16, src, "x"), Place.ELSEWHERE, "no insert without the source's track")
  eq(#P.tracks, 1, "and no track made")
end

do
  -- Undo can bring a track back as a new pointer: it is the same track.
  local src, piano = setup()
  reaper.DeleteTrack(piano)
  eq(Place.insert(NOTE, 16, src, "x"), Place.ELSEWHERE, "gone while it is deleted")
  local back = { kind = "track", name = "Piano", items = {}, fx = 2, ext = {}, alive = true, guid = piano.guid }
  table.insert(P.tracks, 2, back)
  eq(Place.insert(NOTE, 16, src, "x"), Place.OK, "found again by its GUID")
  eq(P.tracks[3].copiedFrom, back, "with its instrument")
end

do
  -- Going to another project mid-audition ends it where it was started, and
  -- does nothing to the one now in front.
  local src = setup()
  local home = P.front
  P.cursor = 30
  Place.auditionStart(NOTE, 16, src)
  P.openProject()
  P.track("Other", 1)
  P.cursor, P.playing = 7, true
  eq(Place.auditionTick(), nil, "another project in front ends the audition")
  eq(#home.tracks, 3, "its temporary track is gone")
  ok(not home.playing, "its transport stopped")
  eq(home.cursor, 30, "its cursor put back")
  ok(P.playing and P.cursor == 7 and #P.tracks == 1, "the one in front is untouched")
end

do
  -- Closing the project mid-audition: nothing left to tidy, nothing raised.
  local src = setup()
  local home = P.front
  Place.auditionStart(NOTE, 16, src)
  P.openProject()
  P.closeProject(home)
  ok(pcall(Place.auditionTick), "a closed project does not raise")
  ok(not Place.auditioning(), "and the audition is over")
end

do
  -- A track a crash left in a project that is not in front is swept too.
  local src = setup()
  local home = P.front
  Place.auditionStart(NOTE, 16, src)
  Place.audition.track = nil
  P.openProject()
  Place.sweep()
  eq(#home.tracks, 3, "swept from every open project")
end

------------------------------------------------------------------------------
-- Auditioning
------------------------------------------------------------------------------

do
  local src = setup()
  P.cursor = 30
  local notes = { { pitch = 60, start = 0, len = 4, vel = 100 } }
  eq(Place.auditionStart(notes, 16, src), Place.OK, "audition starts")
  eq(#P.tracks, 4, "on a temporary track")
  local tmp = P.tracks[3]
  eq(tmp.ext.MidiSuggester, Place.PREVIEW, "marked as one")
  eq(P.cursor, 4, "playing from the source's bar line (8 quarters at 120 is 4s)")
  ok(P.playing, "playing")
  eq(P.undoDepth, 0, "no undo block opened")
  ok(Place.auditioning(), "auditioning")

  P.playPos = 8
  local at = Place.auditionTick()
  eq(at, 0.5, "half way through the eight seconds")

  P.playPos = 12.5
  eq(Place.auditionTick(), nil, "past the end, it stops")
  ok(not P.playing, "and stops the transport")
  eq(#P.tracks, 3, "the temporary track is gone")
  eq(P.cursor, 30, "and the edit cursor is back where it was")
  ok(not Place.auditioning(), "not auditioning")
end

do
  -- Stopped from REAPER's own transport.
  local src = setup()
  Place.auditionStart({ { pitch = 60, start = 0, len = 4, vel = 100 } }, 16, src)
  P.playing = false
  eq(Place.auditionTick(), nil, "REAPER's stop ends it")
  eq(#P.tracks, 3, "and tidies up")
end

do
  -- Starting another replaces the first; stopping twice is harmless.
  local src = setup()
  Place.auditionStart({ { pitch = 60, start = 0, len = 4, vel = 100 } }, 16, src)
  Place.auditionStart({ { pitch = 64, start = 0, len = 4, vel = 100 } }, 16, src)
  eq(#P.tracks, 4, "one temporary track, not two")
  eq(P.tracks[3].items[1].take.notes[1].pitch, 64, "holding the new one")
  Place.auditionStop()
  Place.auditionStop()
  eq(#P.tracks, 3, "gone")
end

do
  -- A preview track left behind by a crash is swept away at startup, and
  -- nothing else is.
  local src = setup()
  Place.auditionStart({ { pitch = 60, start = 0, len = 4, vel = 100 } }, 16, src)
  Place.audition.track = nil       -- as if the script had died mid-audition
  eq(#P.tracks, 4, "left behind")
  Place.sweep()
  eq(#P.tracks, 3, "swept")
  eq(P.tracks[1].name .. P.tracks[2].name .. P.tracks[3].name, "DrumsPianoBass", "and only it")
end

C.done()
