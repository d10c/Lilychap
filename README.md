# Lilypond-chapman-stick

**StaffTab notation library for the [Chapman Stick](https://en.wikipedia.org/wiki/Chapman_Stick) in [LilyPond](https://lilypond.org).**

Requires **LilyPond 2.26** or newer. Public domain (**CC0-1.0**).

![A basic scale and chord in StaffTab notation](screenshots/basic-scale-and-chord.png)

[StaffTab](https://en.wikipedia.org/wiki/Chapman_Stick#Notation) is a notation system developed by Emmett Chapman and Greg Howard for the Chapman Stick. As on piano, music is written on the grand staff and the left hand plays the bottom staff (called the bass staff), while the right hand plays the top staff (called the melody staff). The system incorporates **string**, **fret**, and **finger** information into standard music notation.:

- **String**: a hollow box drawn on the staff line that corresponds to the string on the instrument, as indicated by the labeled lines on the left of the staff. 
- **Finger**: the notehead's *shape* (index = circle, middle = diamond, ring =
  triangle, pinky = square); fill follows duration as usual. 
- **Fret**: a number above the melody staff / below the bass staff

---

## Contents

- [Installation](#installation)
- [Quick start](#quick-start)
- [Writing notes](#writing-notes)
  - [Auto derivation of strings and frets](#auto-derivation-of-strings-and-frets)
  - [The octave convention](#the-octave-convention)
- [Staves](#staves)
- [Tunings](#tunings)
  - [Built-in tunings](#built-in-tunings)
  - [Custom tunings](#custom-tunings)
  - [Printing the tuning name](#printing-the-tuning-name)
- [A note on how much to annotate](#a-note-on-how-much-to-annotate)
- [Examples](#examples)
- [License](#license)

---

## Installation

Download the latest release and unzip it in your desired location.

Add the unzipped folder to Lilypond's path. This can be done in [Frescrobaldi](https://frescobaldi.org/) as follows.

1. Inside Frescobaldi, open the Preferences window by selecting from the top menu: **File -> Preferences**

![](docs/images/installation/02.png)

2. Navigate to the **LilyPond** preferences on the left hand side

![](docs/images/installation/03.png)

3. On the bottom right, in the **LilyPond Include Path** section, click **+ Add...**, and add the unzipped folder to the path
![](docs/images/installation/04.png)

Then, you can create a new file Lilypond file which imports the library via 

```lilypond
\include "lilypond-chapman-stick.ily"
```

## Quick start

See the [Basic Scale and Chord](./examples/basic-scale-and-chord.ly) example:
```lilypond
\version "2.26.0"

\include "lilypond-chapman-stick.ily"

melody = \fixed c {
  \clef "treble_8" 
  \time 4/4
  \key c \major
  
  \tempo ""
  \slurUp
  
  f-1\5 g-2\5 a-1\4 b-2\4 | c'1-3\4
}

bass = \fixed c, {
  \clef "bass_8"
  \time 4/4
  \key c \major
  
  <g=-1\3 b'-4\5 d'-2\4>1 | <c-1\2 g-2\3 e'-4\4>1
  \bar "|."
}

\score {
  \new ChapmanStickStaff \with { stickTuning = \stickTwelveStringMatchedReciprocal } <<
    \new ChapmanStickMelodyStaff \melody
    \new ChapmanStickBassStaff \bass
  >>
}

```

---

## Writing Notes

### Basic functionality: annotating Strings, Fingers, and Frets

Pitches, fingers, and String use standard Lilypond notation (see [pitches](https://lilypond.org/doc/v2.24/Documentation/notation/writing-pitches), [fingerings](https://lilypond.org/doc/v2.26/Documentation/learning/fingering.html), and [string numbers](https://lilypond.org/doc/v2.26/Documentation/notation/common-notation-for-fretted-strings.html) ). Lilypod usually derives fret information from the string and the pitch, and has no native way to support explicitly setting the fret of a note, but this library adds an additional operator, `\fr`, to explicitly annotate the fret. Examples of all 3 found below:

|Expression|Meaning|Image|
|---|---|---|
| `c` | C note (specifically C3), with no extra information | ![](docs/images/expressions/plain.png)
| `c\1 c\2 c\3 c\4 c\5 c\6` | on **string 1,2,3,4**, draws string indicator box on line 3 from the top. | ![](docs/images/expressions/string_indicators.png)
| `c4-1 c-2 c-3 c-4 c2-1 c-2 c-3 c-4` | **finger 1 (index), 2 (middle), 3 (ring), 4 (pinky)**  sets notehead to circle, diamond, triangle, square | ![](docs/images/expressions/finger_indicators.png)
| `c4-0 c2-0` | **thumb (0)** sets the notehead to a downward triangle (not part of the original StaffTab materials) | |
| `c\fr12 c\fr 5` | **fret 12, fret 5**. Fret numbers placed above(melody) / below (bass) the staff. Note that space is allowed between `\fr` and the fret number | ![](docs/images/expressions/fret_indicators.png)
| `c\fr X` or `c\fr0` | the "X" fret; `\fr X` and `\fr0` are equivalent. Spelling it "X" rather than "0" requires a space between `\fr` and `X` though | ![](docs/images/expressions/fret_x_indicator.png)
| `c\5-1\fr7` | set the string, finger and fret at the same time. Order doesn't matter. `c-1\5\fr7` and `c\fr7-1\5` etc are equivalent | ![](docs/images/expressions/all_indicators.png)
| `<c-1\2\fr1 e'-4\4\fr2 g-2\3\fr3>` | apply all 3 to each note inside a chord. String indicators are horizontally offset to show the relative fret positions (string 2 is at fret 1, which is lowest so it is shifted left; string 3 is at fret 3 which is highest, it shifts right; string 4 is at fret 2 which is in the middle, it doesn't shift) | ![](docs/images/expressions/all_indicators_chord.png)
| `\onString 6 { a4 b c d e f g a }` | put a whole run on string 6 | ![](docs/images/expressions/group_string_indicator.png)

### Auto derivation of strings and frets

If a tuning is configured for a `ChapmanStickStaff`, then when a pitch and a fret is provided, there is enough information to uniquely identify the string the note is played on. Or when a pitch and a string is provided, the fret can be identified. Lilypond-chapman-stick supports automatically displaying the string or the fret, whenever it has enough information to do so. 

To enable auto-derivation of frets, enable `stickAutoFret` in the `ChapmanStickStaff`.

To enable auto-derivation of strings, enable `stickAutoString` in the `ChapmanStickStaff`

```lilypond
\new ChapmanStickStaff \with { 
  % ...tuning etc...

  stickAutoFret = ##t % NOTE: Remove this line to disable auto fret annotations. Or you could set it to false (##f)
  stickAutoString = ##t % NOTE: Remove this line to disable auto string annotations. Or you could set it to false (##f)
}
```


<table>
<tr>
<td>

```lilypond
score {
  \new ChapmanStickStaff \with { 
    stickTuning = \stickTwelveStringMatchedReciprocal 
    stickAutoFret = ##t % NOTE: Remove this line to disable auto fret annotations
    stickAutoString = ##t % NOTE: Remove this line to disable auto string annotations
    
  } <<
    \new ChapmanStickMelodyStaff {
      \clef "treble_8"
      
      % note: only strings are provided, frets 12, 19, 13, 10 are computed
      a\4 b\5 c\6 d\5
    }
    \new ChapmanStickBassStaff \fixed c,{
      \clef "bass_8"
      %note: only frets are provided, string 2 is computed 
      a\fr14 b\fr16 c\fr5 d\fr7 
      
      % This library will not stop you from entering wrong pitch + string + fret combinations such as below.
      % Explicit fret/string/finger annotations always override derived values
      a\2\fr1
    }
  >>
}
```

</td>
<td>

![](./docs/images/auto_fret_and_string.png)

</td>
</tr>
</table>

### Notes without explicit fingerings

Notes without an explicit fingering (so, a note like `c` rather than `c-1` (index finger)) are shown as standard ovals. Greg Howard and Emmett Chapman never explicitly stated this convention in their StaffTab publications to my knowledge, but it's a conservative and in my opinion necessary  

### The Octave Convention

Typically in StaffTab, pitches are written one octave higher than they sound. This can be achieved in Lilypond by using transpose blocks:

<table>
<tr>
<td>

```lilypond
melody = \transpose c c' \fixed c {
  \clef treble
 a b c d
}
bass = \transpose c c' \fixed c, {
  \clef bass
 a b c d
}
```
</td>
<td>

![](./docs/images/transposed.png) 
</td>
</tr>
</table>

However, I prefer to be more explicit by using [Octave Clefs](https://en.wikipedia.org/wiki/Clef#Octave_clefs), like this (note the small "8" below the clefs):

<table>
<tr>
<td>

```lilypond
melody = \fixed c {
  \clef "bass_8"
  a b c d 
}
bass = \fixed c, {
  \clef "bass_8"
  a b c d 
}
```
</td>
<td>

![](./docs/images/octave_clefs.png) 
</td>
</tr>
</table>



---

## Staves

The library gives you a grand-staff group and three single staves. Every staff
`\alias`es `Staff` and is accepted wherever a `Staff` is, so they behave like
ordinary staves. They nest in `StaffGroup` / `PianoStaff` / `GrandStaff` / your
own layout, take any `\with` overrides, and work on their own.
`ChapmanStickStaff` is accepted wherever a `PianoStaff` is.

| Context | Use |
|---|---|
| `ChapmanStickStaff` | braces a melody + bass pair into one Stick grand staff; declare the tuning once here |
| `ChapmanStickMelodyStaff` | the melody (top) half — string boxes and frets sit above the staff |
| `ChapmanStickBassStaff` | the bass (bottom) half — string boxes and frets sit below the staff |
| `ChapmanStaff` | a generic staff; you pick the side yourself with `\stickMelody` / `\stickBass` |

The usual setup: declare the tuning on the group, then a melody and a bass staff
inside. The melody/bass staves already know which half they are, so no side
marker is needed:

```lilypond
melody = { \clef "treble_8" \time 4/4 a b c d}
bass = { \clef "bass_8" \time 4/4 a b c d}
\new ChapmanStickStaff \with { stickTuning = \stickTwelveStringClassic } <<
  \new ChapmanStickMelodyStaff \melody
  \new ChapmanStickBassStaff   \bass
>>
```

A single staff works on its own too, just set the tuning directly on it, and add
any overrides you like:

```lilypond
\new ChapmanStickMelodyStaff \with {
  stickTuning = \stickTwelveStringClassic
  \override StaffSymbol.thickness = #1.2 % this line just to demonstrate that user overrides work normally
} \melody
```

If you need a Chapman staff whose side you set by hand (for example nesting in
your own `StaffGroup`), use the generic `ChapmanStaff` with `\stickMelody` or
`\stickBass`:

```lilypond
\new ChapmanStaff \with { stickTuning = \stickTwelveStringClassic \stickMelody } \melody
```

Fret numbers follow the staff's side (above a melody staff, below a bass
staff). To put them on the other side, for example between two staves, set
`stickFretDirection` to `#UP` or `#DOWN`; the string boxes stay on the side of
their strings. (`stickSide` and `stickFretDirection` accept the same values:
`#'melody`, `#'up` or `#UP` for up, and `#'bass`, `#'down` or `#DOWN` for down.)

```lilypond
\new ChapmanStickMelodyStaff \with { stickFretDirection = #DOWN } \melody
```

Two staves can also share one row of fret numbers, as if all their notes were
on one staff: add `\consists Stk_fret_engraver` to a staff group (`GrandStaff`,
`StaffGroup`, `ChapmanStickStaff`, ...) around them, e.g. a staff and a smaller
staff for part of its range. The row lists the melody strings, then the bass
strings, each from the top string down, joined with dots. The group's
`stickFretDirection` places it among the staves shown in each system (for
example, `\RemoveEmptyStaves` may remove some): `#CENTER` (the default) between
the first two, `#UP` above the first, `#DOWN` below the last. If only one staff
is shown, `#CENTER` puts the row above it, as on a single staff.

```lilypond
\new GrandStaff \with { \consists Stk_fret_engraver } <<
  \new ChapmanStickBassStaff \with { \magnifyStaff #(magstep -2) } { \clef "treble_8" \upperBass }
  \new ChapmanStickBassStaff \lowerBass
>>
```

Each line of a Chapman staff is labelled, left of the clef, with the open
string it stands for. `Stk_tuning_labels_engraver` prints the labels as the
staff's `instrumentName`; the Chapman staves consist it. For a staff without
labels, `\remove #Stk_tuning_labels_engraver` (or `\omit InstrumentName`); to
label another staff that has `stickTuning` and `stickSide`, `\consists` it
there. Its properties:

| Property | Values | Default |
|---|---|---|
| `stickLabelStyle` | `'letter` (`F#`) or `'spn` (scientific pitch notation: `F♯` with a small octave number `3`) | `'letter` |
| `stickLabelAlign` | how the names line up within the column: `#LEFT`, `#CENTER` or `#RIGHT` | `#RIGHT` |
| `stickLabelColumnAlign` | line the column up with the other instrument names of the system by its `#LEFT` or `#RIGHT` edge or its `#CENTER` | unset (each column beside its own staff) |
| `stickLabelPositions` | a procedure `(n count up)` giving the staff position of the label of string `n` of `count` (`up` is `#t` on the melody side), for a staff whose lines differ from a Chapman staff's | the Chapman staff lines |

```lilypond
\new ChapmanStickStaff \with {
  stickTuning = \stickTwelveStringClassic
  stickLabelStyle = #'spn
  stickLabelAlign = #LEFT
  stickLabelColumnAlign = #LEFT
} << … >>
```

---

## Tunings

A `stickTuning` value can be:

- a **built-in variable**: `stickTuning = \stickTwelveStringClassic` (see the
  tables below)
- a **custom tuning** built with `\makeStickTuning`: `stickTuning = \myTuning`
- an **inline pair** of Scientific Pitch Notation (SPN, i.e. `C#3`, `Eb2` etc) pitch lists (melody then bass,
  `C4` = middle C): `stickTuning = #'(("C4" "G3" ...) ("C1" "G1" ...))`. The order is always _player's left_ -> _player's right_ (or if you're looking at the instrument from the front, it would be right->left)
- a **single side's** SPN list, for a lone staff

Set it on a `ChapmanStickStaff` (shared by both halves) or on an individual
staff.

### Built-in tunings

Select a built-in tuning by its `\stick...` variable. Open strings (or, really, top-fret notes) are in Scientific Pitch Notation (SPN)
(`C4` = middle C).

**10-string** (5 melody + 5 bass):

| Variable | Melody (player's left -> mid-instrument) | Bass (mid-instrument -> player's right) |
|---|---|---|
| `\stickTenStringMatchedReciprocal` | C4 G3 D3 A2 E2 | C1 G1 D2 A2 E3 |
| `\stickTenStringClassic` | D4 A3 E3 B2 F#2 | C1 G1 D2 A2 E3 |
| `\stickTenStringBaritoneMelody` | A3 E3 B2 F#2 C#2 | C1 G1 D2 A2 E3 |
| `\stickTenStringDeepMatchedReciprocal` | Bb3 F3 C3 G2 D2 | Bb0 F1 C2 G2 D3 |
| `\stickTenStringRaisedMatchedReciprocal` | D4 A3 E3 B2 F#2 | D1 A1 E2 B2 F#3 |
| `\stickTenStringFullBaritone` | A3 E3 B2 F#2 C#2 | D1 A1 E2 B2 F#3 |
| `\stickTenStringDualBassReciprocal` | C4 G3 D3 A2 E2 | B0 F#1 C#2 G#2 D#3 |
| `\stickTenStringAlto` | G4 D4 A3 E3 B2 | C2 G2 D3 A3 E4 |
| `\stickTenStringGregHowardExtendedAlto` | A4 E4 B3 F#3 C#3 | C2 G2 D3 A3 E4 |
| `\stickTenStringBobCulbertsonExpandedAlto` | A4 E4 B3 F#3 C#3 | A2 E3 B3 F#4 C#5 |

**12-string** (6 melody + 6 bass):

| Variable | Melody (top→bottom) | Bass (top→bottom) |
|---|---|---|
| `\stickTwelveStringMatchedReciprocal` | C4 G3 D3 A2 E2 B1 | C1 G1 D2 A2 E3 B3 |
| `\stickTwelveStringClassic` | D4 A3 E3 B2 F#2 C#2 | C1 G1 D2 A2 E3 B3 |
| `\stickTwelveStringMatchedReciprocalHighBassFourth` | C4 G3 D3 A2 E2 B1 | C1 G1 D2 A2 E3 A3 |
| `\stickTwelveStringClassicHighBassFourth` | C4 G3 D3 A2 E2 A1 | C1 G1 D2 A2 E3 A3 |
| `\stickTwelveStringDeepMatchedReciprocal` | Bb3 F3 C3 G2 D2 A1 | Bb0 F1 C2 G2 D3 A3 |
| `\stickTwelveStringDualBassReciprocal` | F4 C4 G3 D3 A2 E2 | B0 F#1 C#2 G#2 D#3 A#3 |
| `\stickTwelveStringMirroredFourths` | C4 G3 D3 A2 E2 B1 | E1 A1 D2 G2 C3 F3 |

### Custom tunings

**Build one with `\makeStickTuning`**: give it a name and two **chords** of
open-string pitches (melody then bass), ordering the pitches from player's left
-> player's right — i.e. the first pitch is the top staff line. Assign it to a
variable and use it anywhere a tuning is accepted; its name is available to
`\stickTuningName` (see below):

```lilypond
myStickTuning = \makeStickTuning "My Stick Tuning" <d' a e b, fis, cis,>
                                                   <c,, g,, d, a, e b>

melody = {\clef "treble_8" a1}
bass = {\clef "bass_8" a1}
\score {
  \new ChapmanStickStaff \with { stickTuning = \myStickTuning } <<
    \new ChapmanStickMelodyStaff \melody
    \new ChapmanStickBassStaff   \bass
  >>
}
```

The pitches are ordinary LilyPond pitches — the same language you write the notes
in — so LilyPond checks them for you; there's nothing extra to get right.

**Inline, without a variable**: for a one-off, give `stickTuning` the pair of
lists directly, or a single side's list on a lone staff:

```lilypond
\new ChapmanStickStaff \with {
  stickTuning = #'(("D4" "A3" "E3" "B2" "F#2" "C#2")   %% melody
                   ("C1" "G1" "D2" "A2" "E3" "B3"))    %% bass
} <<
  \new ChapmanStickMelodyStaff \melody
  \new ChapmanStickBassStaff   \bass
>>

\new ChapmanStickMelodyStaff \with {
  stickTuning = #'("D4" "A3" "E3" "B2" "F#2" "C#2")
} \melody
```

### Printing the tuning name

`\stickTuningName` yields a tuning's name as markup - handy in a title or
instrument name. Pass the tuning as a Scheme value with `#` (a built-in variable
or a `\makeStickTuning` one):

```lilypond
\new ChapmanStickStaff \with {
  stickTuning    = \myStickTuning
  instrumentName = \markup { "Chapman Stick in " \stickTuningName #myStickTuning }
} << … >>
```

---

## Note on how much to annotate

People have differing philosophies. It's perfectly valid to have every string, finger, and fret annotated. Others may find it's clearer to only annotate when there's a change in a string, or where a non-obvious finger/pinky/string is used, and to leave the rest as implied. 

This library attempts to support both schools of thought. 





---

## Examples

The [`examples/`](./examples) directory has complete scores:

- [`basic-scale-and-chord.ly`](./examples/basic-scale-and-chord.ly) — the
  quick-start snippet above
- [`ode-to-joy.ly`](./examples/ode-to-joy.ly) — *Ode to Joy* for a 12-string
  matched-reciprocal Stick, showing strings, finger shapes, explicit frets, and
  both staves braced.

---

## License

Public domain — dedicated under [CC0 1.0](LICENSE.txt). Use it however you like.
