--[[ Reading imported notes: melody or chords, the line, the chords.

       lua5.4 tests/test_read.lua
]]

local HERE = (arg and arg[0] or ""):match("^(.*)[/\\]") or "."
local C = dofile(HERE .. "/check.lua")
local ok, eq, eqList = C.ok, C.eq, C.eqList
local T = dofile(C.SCRIPTS .. "ms_theory.lua")
local R = dofile(C.SCRIPTS .. "ms_read.lua")
local F = dofile(HERE .. "/fixtures.lua")

local function names(segs)
  local out = {}
  for _, s in ipairs(segs) do out[#out + 1] = s.name end
  return out
end
local function starts(segs)
  local out = {}
  for _, s in ipairs(segs) do out[#out + 1] = tostring(s.start) end
  return out
end
local function keyName(r)
  return T.ROOTS[r.keys[1].root].name .. " " .. T.SCALES[r.keys[1].scale].name
end

------------------------------------------------------------------------------
-- Melody or chords
------------------------------------------------------------------------------

for _, case in ipairs({
  { "twinkle", "Melody" }, { "ode", "Melody" }, { "minorTune", "Melody" },
  { "popChords", "Chords" }, { "strummed", "Chords" }, { "arpeggios", "Chords" },
  { "walking", "Chords" },
}) do
  eq((R.classify(F[case[1]])), case[2], case[1] .. " is " .. case[2])
end

-- The arpeggios are the case the density exists for: no two notes are
-- struck together, so the share of chordal events is nothing.
do
  local _, share, density = R.classify(F.arpeggios)
  eq(share, 0, "arpeggios strike one note at a time")
  ok(density >= R.CHORD_DENSITY, "but ring into each other: " .. density)
end

-- A melody with a double-stop in it is still a melody.
do
  local m = {}
  for i, n in ipairs(F.twinkle) do m[i] = n end
  m[#m + 1] = { pitch = 55, start = 0, len = 1, vel = 100 }
  m[#m + 1] = { pitch = 52, start = 0, len = 1, vel = 100 }
  eq((R.classify(m)), "Melody", "one three-note event among fourteen is a melody")
end

eq((R.classify({})), nil, "nothing is neither")

-- A part that strikes some chords and breaks others is chords; a tune that
-- only touches on one is not.
do
  local function block(out, at, len, ...)
    for _, p in ipairs({ ... }) do out[#out + 1] = { pitch = p, start = at, len = len, vel = 100 } end
  end
  local function run(out, at, step, ...)
    for i, p in ipairs({ ... }) do out[#out + 1] = { pitch = p, start = at + (i - 1) * step, len = step, vel = 100 } end
  end
  local function chordsOf(m)
    local out = {}
    for _, s in ipairs(R.analyse(m, 4, T).chords or {}) do out[#out + 1] = s.name .. "@" .. s.start end
    return out
  end

  local m = {}
  block(m, 0, 4, 60, 64, 67)
  run(m, 4, 0.5, 53, 57, 60, 65, 60, 57, 53, 57)
  eqList(chordsOf(m), { "C@0", "F@4" }, "a struck chord, then a broken one")
  run(m, 8, 0.5, 55, 59, 62, 67, 62, 59, 55, 59)
  block(m, 12, 4, 57, 60, 64)
  eqList(chordsOf(m), { "C@0", "F@4", "G@8", "Amin@12" }, "struck, broken, broken, struck")

  m = {}
  block(m, 0.03, 3.9, 60, 64, 67)
  run(m, 3.97, 0.5, 53, 57, 60, 57, 55, 59, 62, 59)
  eq((R.classify(m, 4)), "Chords", "by hand, a hair early, changing chord half way through the bar")

  m = {}
  for i, n in ipairs(F.twinkle) do m[i] = n end
  block(m, 14, 2, 52, 55)
  block(m, 16, 4, 60, 64, 67)
  eq((R.classify(m, 4)), "Melody", "a tune that ends on struck chords is a melody")

  m = {}
  for bar = 0, 3 do run(m, bar * 4, 0.5, 60, 64, 67, 72, 67, 64, 60, 64) end
  eq((R.classify(m, 4)), "Melody", "one note at a time with nothing struck could be a tune")
  block(m, 0, 0.5, 52, 55)
  eq((R.classify(m, 4)), "Melody", "nor does one short chord under it settle it")

  m = {}
  block(m, 0, 4, 60, 64, 67)
  run(m, 4, 0.5, 60, 62, 64, 65, 67, 65, 64, 62, 60, 62, 64, 65, 67, 69, 71, 72)
  eq((R.classify(m, 4)), "Melody", "a chord, then a tune running up the scale")
end

------------------------------------------------------------------------------
-- The line
------------------------------------------------------------------------------

do
  -- A harmony note under the tune is dropped, and a note that rings past
  -- the next one is cut where the next one starts.
  local notes = {
    { pitch = 67, start = 0, len = 3, vel = 100 },
    { pitch = 60, start = 0.05, len = 1, vel = 100 },
    { pitch = 69, start = 1, len = 1, vel = 90 },
  }
  local l = R.melodyLine(notes)
  eq(#l, 2, "two events, two notes")
  eq(l[1].pitch, 67, "the top note of a double-stop")
  eq(l[1].len, 1, "cut where the next note starts")
  eq(l[2].vel, 90, "velocity carried")
end

------------------------------------------------------------------------------
-- Cutting and naming chords
------------------------------------------------------------------------------

local function read(fixture)
  return R.analyse(F[fixture], 4, T)
end

do
  local r = read("popChords")
  eqList(names(r.chords), { "C", "G", "Amin", "F" }, "block chords, named")
  eqList(starts(r.chords), { "0", "4", "8", "12" }, "one a bar")
  eq(keyName(r), "C Major", "in C")
  eq(r.beats, 16, "four bars")
end

do
  local r = read("strummed")
  eqList(names(r.chords), { "C", "G/B", "Amin/C", "F/C" }, "a strum is one chord held")
  eqList(starts(r.chords), { "0", "4", "8", "12" }, "and changes where the chord does")
  eq(r.chords[1].len, 4, "held for the bar")
end

do
  local r = read("arpeggios")
  eqList(names(r.chords), { "Amin", "Dmin", "E", "Amin" }, "arpeggios, cut by the bar")
  eq(keyName(r), "A Minor (Natural)", "in A minor")
end

do
  local r = read("walking")
  eqList(names(r.chords), { "Dmin7", "G7", "Cmaj7" }, "the walking bass does not cut the chords")
  eqList(starts(r.chords), { "0", "4", "8" }, "they change where they are struck")
  eq(r.chords[3].len, 8, "the last lasts to the end")
  eq(keyName(r), "C Major", "ii V I is in C")
end

-- A key change re-spells without re-cutting.
do
  local r = read("popChords")
  R.nameSegments(r.chords, T.key(T.rootIndex("C"), T.MINOR), T)
  eq(#r.chords, 4, "still four")
end

-- Forcing the kind is honoured, whatever the notes look like.
do
  local r = R.analyse(F.popChords, 4, T, "Melody")
  eq(r.kind, "Melody", "forced to a melody")
  eq(r.detected, "Chords", "but it knows what it found")
  eq(#r.line, 4, "the top notes of four chords")
  local r2 = R.analyse(F.twinkle, 4, T, "Chords")
  ok(#r2.chords >= 1, "a melody forced to chords is cut by the bar")
end

do
  local r = read("twinkle")
  eq(r.kind, "Melody", "twinkle is a melody")
  eq(#r.line, 14, "fourteen notes")
  eq(r.firstPc, 0, "starts on C"); eq(r.lastPc, 0, "ends on C")
  eq(keyName(r), "C Major", "in C")
end

do
  local r = read("minorTune")
  eq(keyName(r), "A Minor (Natural)", "the minor tune is in A minor")
end

-- A piece that stops short of a bar line is still a whole number of bars.
do
  local r = R.analyse({ { pitch = 60, start = 0, len = 5, vel = 100 } }, 4, T)
  eq(r.beats, 8, "five beats round up to two bars")
end

-- Kalibre's finder (0010): a tune's passing notes over broken chords and a
-- walking bass do not make chords of their own.
do
  local notes = {}
  local function put(p, at, len) notes[#notes + 1] = { pitch = p, start = at, len = len, vel = 100 } end
  local broken = { { 60, 64, 67 }, { 57, 60, 64 }, { 57, 60, 65 }, { 59, 62, 67 } }
  local bass = { { 36, 38, 40, 43 }, { 45, 47, 48, 45 }, { 41, 43, 45, 41 }, { 43, 45, 47, 43 } }
  local tune = { { 76, 77, 79, 77, 76, 74, 72, 74 }, { 76, 74, 72, 71, 72, 74, 76, 77 },
                 { 77, 76, 74, 72, 74, 76, 77, 79 }, { 79, 77, 76, 74, 71, 72, 74, 71 } }
  for bar = 1, 4 do
    for i = 0, 7 do
      put(broken[bar][i % 4 == 3 and 2 or i % 4 + 1], bar * 4 - 4 + i / 2, 0.48)
      put(tune[bar][i + 1], bar * 4 - 4 + i / 2, 0.45)
    end
    for i = 0, 3 do put(bass[bar][i + 1], bar * 4 - 4 + i, 0.9) end
  end
  local r = R.analyse(notes, 4, T, "Chords")
  eqList(names(r.chords), { "C", "Amin", "F", "G" }, "a whole arrangement, a chord a bar")
  eqList(starts(r.chords), { "0", "4", "8", "12" }, "changing on the bars")
  eq(keyName(r), "C Major", "and its key")
end

-- The same four notes are a C6 over C and an A minor seventh over A.
do
  local function one(...)
    local notes = {}
    for _, p in ipairs({ ... }) do notes[#notes + 1] = { pitch = p, start = 0, len = 4, vel = 100 } end
    return names(R.analyse(notes, 4, T, "Chords").chords)
  end
  eqList(one(48, 64, 67, 69), { "C6" }, "over C")
  eqList(one(45, 60, 64, 67), { "Amin7" }, "over A")
end

C.done()
