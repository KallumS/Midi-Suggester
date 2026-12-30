# Midi Suggester

A REAPER script that listens to a MIDI item and suggests what goes with it.

- **Import a melody** and it suggests **chord progressions** to go under it.
- **Import a chord progression** and it suggests **melodies** to go over it.

Pick a suggestion, hear it played against your original, and drop it onto a
new track lined up bar for bar.

It works out by itself whether the item is a melody or chords, and what key
it is in. Both are shown, and both can be changed with one click if it has
guessed wrong.

## Installing

**1. Install ReaImGui.** The script will not start without it.

In REAPER: Extensions -> ReaPack -> Browse packages, search for `ReaImGui`,
right-click it and Install. Then Extensions -> ReaPack -> Apply changes, and
restart REAPER.

If you have no ReaPack, get it from [reapack.com](https://reapack.com), put
the file it gives you in `UserPlugins` inside the resource path below, restart,
and then do the above.

**2a. The easy way - ReaPack.** In REAPER,
Extensions -> ReaPack -> Import repositories, and paste exactly this:

```
https://raw.githubusercontent.com/KallumS/Midi-Suggester/main/index.xml
```

Then Extensions -> ReaPack -> Browse packages, find Midi Suggester, install,
and skip to *Using it*. It has to be that URL, ending in `index.xml` - the
repository's web page will not work.

**2b. By hand - put all six files in one folder under Scripts.**

Options -> Show REAPER resource path in explorer/finder, then into `Scripts/`.
Make a folder and put these six in it together:

```
Scripts/Midi Suggester/
  Midi Suggester.lua
  ms_theory.lua
  ms_read.lua
  ms_harmony.lua
  ms_melody.lua
  ms_place.lua
```

They are all in the [`reascripts`](reascripts) folder of this repository.

**3. Load it.** Actions -> Show action list -> New action -> Load ReaScript,
and pick `Midi Suggester.lua`. Put it on a toolbar or a key if you like: its
button lights up while the window is open.

## Using it

1. **Get your MIDI in.** Drag a `.mid` file onto a track (or record
   something). REAPER turns it into a MIDI item. A looped item is read as it
   plays, every time round.
2. **Select that item** and run Midi Suggester. If the window is already
   open, click **Use Selected Items**.
3. **Check the two guesses** at the top: is it a *Melody* or *Chords*, and is
   the *Key* right? Click to change either.
4. **Pick a suggestion** from the list. The picture underneath shows your
   notes in grey and the suggestion in yellow.
5. Click **Audition** to hear it with your original, **Insert on New Track**
   to keep it, or **More Ideas** for a different set.

### For a melody - chord progressions

| Control | What it does |
| --- | --- |
| **Change chord** | How often the chord can change: *2 a Bar*, *1 a Bar*, *1 per 2 Bars*, or **Auto**. With the first three, a chord still carries on into the next bar when it suits the melody better than a change would. |
| **Chords from** | *Triads* - the seven basic chords of the key. *Sevenths* - those plus their seventh chords. *Colourful* - those plus chords borrowed from the minor/major key (like the bVII in rock) and "secondary dominants" that lead strongly into the next chord. |
| **Bass Note** | Adds each chord's root, low down. |

Each suggestion shows the progression as Roman numerals (I IV V ...), the
chord names in your key, and how much of your melody lands on the chord's own
notes ("fits 100%").

For *Twinkle Twinkle Little Star* in C, two chords a bar, the first
suggestion is the one in every songbook:

```
I IV I IV I V I     C F C F C G C     fits 100%
I V vi I IV I V I   C G Amin C F C G C
I ii I IV vi V I    C Dmin C F Amin G C
```

#### Auto: chords where the melody puts them

With **Change chord: Auto**, the melody decides where the chords change and
how long each one lasts. A chord can last half a bar, a bar, or several bars;
changes land on the bar line, or on the half bar when the tune really moves
there. For a short minor tune that sits on its home note at the end, Auto
gives **Amin** (a bar) | **Dmin E** (half a bar each) | **Amin** (two bars).

#### Changing one chord

The chosen progression is shown as a row of chord buttons, each as wide as
the chord is long, so they line up with the picture underneath. Click a chord
(its stretch lights up in the picture) and you can:

| | |
| --- | --- |
| **Swap it** | Pick from the chords that fit the melody there and flow from the chord before into the chord after, best first. Hover one to see how much of the melody it fits. |
| **Split** | Cut it in two and put a *passing chord* in the second half, chosen to lead into the next chord - C before F becomes C then C7, for example. A chord that must go straight to the next one, like that C7, keeps the second half, and the passing chord goes before it. |
| **Remove** | Take it out; the chord before carries on in its place. |
| **Put Back as Suggested** | Undo every change you made to this progression. **Restore the Changes** then brings them back, if you change your mind. |

Split is not shown on a chord only a beat long, or where no other chord fits
(the D7 in A7 D7 G7), and Remove is not shown when there is only one chord left. Audition and Insert use the progression as you
have edited it.

Your changes live only in the window. Anything that makes new suggestions -
another key, another chord rhythm, *More Ideas*, another item - or closing
the window would throw them away, so it **asks first**: click *Cancel*, then
*Insert on New Track*, to keep them.

### For chords - melodies

| Control | What it does |
| --- | --- |
| **Notes** | *Sparse* (long notes), *Medium*, or *Busy* (quick runs). |
| **Register** | Where the tune sits: low, middle or high. |

The melodies follow the rules songwriters use: a chord note on every strong
beat, mostly small steps, a leap answered by a step back, a shape that rises
and comes home, a rhythm that repeats like a real tune does, and a last note
on the key's home note.

### What "Insert on New Track" does

It adds a new track right under your original, named after the suggestion
(for example `Chords: C F C G`), with the MIDI lined up with your original
bar for bar. **The new track gets a copy of your original track's
instrument**, so it plays straight away - change it to whatever you like.
It is one undo step: Ctrl+Z (Cmd+Z) takes it all back.

### What "Audition" does

It puts the suggestion on a temporary track and plays your project from the
start of your item, so you hear the suggestion together with the original.
Click **Stop** (or stop REAPER) and the temporary track disappears again, and
the edit cursor goes back to where it was.

## Bigger text, and the keyboard

The window follows Apple's design guidelines for Mac apps
([what that covers](docs/apple-hig-review.md)).

- **View → Text Size** makes everything bigger, up to twice the size: 100%,
  125%, 150% or 200%. **Cmd+=** and **Cmd+-** (Ctrl on Windows) do the same,
  and **Cmd+0** goes back to 100%. It remembers your choice.
- **The keyboard alone works.** Press **Tab** or an arrow key and a white
  ring appears round a control; Tab and the arrows move it, and **Space** or
  **Return** clicks. **Esc** first lets go of the ring (or closes the View
  menu); pressed again, with nothing held, it closes the window.
- **Messages appear at the top** and stay until you click **Dismiss**.
- A chosen button is yellow **and** has a dark bar under its name, so it
  doesn't depend on seeing colour. In the picture, your original's notes are
  the darker ones and the suggestion's the bright ones, and a line under it
  says so.
- Rows of buttons and long lines of text wrap at the window's edge, so
  nothing is cut off at 200%; the window will not shrink smaller than its
  widest button. Its title names the item you are working on.

## If something goes wrong

**It says it needs ReaImGui.** The extension is not installed, or REAPER has
not been restarted since it was.

**It says "Select a MIDI item first".** Click the item in the arrange view
so it is highlighted, then click **Use Selected Items**. Audio items are not
MIDI - it needs a MIDI item.

**It cannot find `ms_theory.lua`** (or another `ms_` file). The six files are
not all in the same folder.

**It guessed melody when it is chords (or the other way round).** Click the
right one next to *It is*. Chords played one note at a time (arpeggios) can
look like a melody if none of them is ever struck together or left ringing. A
part that strikes some chords and breaks others is read as chords.

**It says the item "isn't in the project that's open".** You have gone to
another project, or deleted the original track. Go back to the item's
project, or select an item in this one and click **Use Selected Items**.
Going to another project also stops an audition.

**It guessed the wrong key.** Click the right one. Short melodies are the
hardest: the first phrase of *Ode to Joy* ends on D and genuinely sounds as
much like D minor as C major until the tune continues.

**Audition makes no sound.** The temporary track copies your original
track's instrument. If the original track has no instrument on it (the MIDI
is going out to hardware, say), the preview has none either - use Insert
instead, and set up the new track's output.

## For developers

Everything musical is plain Lua with no REAPER in it, and is tested outside
REAPER:

```
tools/test.sh          # every test suite
lua5.4 tools/demo.lua  # what it suggests for the test tunes, printed
```

[`CLAUDE.md`](CLAUDE.md) explains how it is put together and why;
[`docs/decisions`](docs/decisions) records the choices that shaped it.
