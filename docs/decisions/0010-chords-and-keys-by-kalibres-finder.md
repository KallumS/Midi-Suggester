# 0010. Chords and keys are found by Kalibre's finder

Taken 2026-12-24. Stands.

## Context

Chords were cut where two or more notes were struck together, or by the bar
for arpeggios. A whole arrangement - tune, broken chords, bass - came out as a
chord every half beat. Kalibre's finder was measured and written again (its
decision 0232).

## Decision

`ms_theory.findChords` is Kalibre's finder in Lua, and `detectKey` and
`ms_read.chordSegments` go by it. Change it in Kalibre first, where the songs
it is scored on are, and then here.

- The whole of the music is cut at once, a chord to each stretch, in the way
  that explains it best. A change of chord costs something, least on the bar.
- A tune on top tells little; a broken chord's short notes tell more.
- The key is told by the chords as well as the notes; a tune by itself by its
  home notes and the note it ends on.
- C E G A over C is C6, over A it is Amin7. A walking bass does not make
  slash chords.

ScaleView Pro's reader still names everything, unchanged (0002).

## Consequences

Scored on songs made for it (never the ones its settings were chosen with):
72 block chords in every voicing, an 80-bar band arrangement, 24 clips for
their keys, and 150 practice songs with tunes, broken chords and basses.

| | Kalibre before | Now |
| --- | --- | --- |
| Block chords wrong | 9 of 72 | 0 |
| Arrangement wrong | 22 of 80 | 3 |
| Practice songs exactly right | 56 % | 87 % |
| Clips' keys right | 20 of 24 | 23 |

- All the tunes in `test_theory.lua` read as before, Ode to Joy's pinned miss
  included. `KEY_OUTSIDE`, `KEY_TRIAD` and the two bonuses are gone: the finder
  has its own.
- Chords change on beats, not where a strum starts a little early or late.
- `detectKey` keeps its first and last notes for its callers, and does not use
  them.

## Alternatives

**Only the key finder.** Rejected: most of what was wrong was where chords were
cut.
