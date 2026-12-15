\version "2.26.0"

%% ============================================================================
%% lilypond-chapman-stick -- StaffTab notation for the Chapman Stick in LilyPond
%% Requires LilyPond 2.26+  .  Public domain (CC0-1.0)
%%
%% \include this file, then use \new ChapmanStickStaff / \new ChapmanStaff.
%% ============================================================================
%%
%% Write music the normal way; three things per note shape it into StaffTab, and
%% each is a plain LilyPond post-event -- no special command:
%%
%%   PITCH        the note itself -> staff position, and (with the staff's
%%                tuning) the FRET, printed above the melody staff / below the
%%                bass staff.  Frets read X (the open-string position), 1, 2,
%%                3, ...; chord frets are joined by "." (e.g. "5.5.7", "X.3.5").
%%   \1 .. \6     STRING -> a hollow box drawn ON that string's staff line.
%%   -1 .. -4     FINGER -> notehead SHAPE: 1 index = circle, 2 middle = diamond,
%%                3 ring = triangle, 4 little = square.  FILL follows DURATION
%%                (short = filled, half/whole = open) -- StaffTab's fill rule.
%%
%% FRET and STRING are complementary: give either one and the other CAN be derived
%% from the note's pitch (fret = note - open string).  Derivation is OFF by
%% default -- only what you type is shown -- and each direction is a separate
%% opt-in toggle:
%%   \with { stickAutoFret   = ##t }  -- \3 alone then also shows the derived fret
%%   \with { stickAutoString = ##t }  -- \fr 12 alone then also draws the box on
%%                                       whichever string plays that fret
%% Give both a string and a fret to pin them exactly, no toggle needed.
%% As is standard for the Chapman Stick, notate an octave above sounding and use
%% the octave-down clefs (\clef "treble_8" / "bass_8"); the tunings below are in
%% that same written pitch, so notes and open strings line up directly.
%% Get a "note below open string" warning?  The note is lower than that string's
%% open pitch -- write it higher (') or use a lower-numbered string.

%%   Single note:  g'8\1-2        string 1, middle finger (fret from pitch)
%%   Explicit fret: c'8\fr 12     fret 12; string (box) derived from it
%%   Open position: c'\fr X       the "X" fret (open string); \fr 0 works too
%%   In a chord:   <c\5-1 e'\4-3> each note carries its own string/finger
%%   Whole passage: \onString 6 { a b c }   put a run of notes on one string
%%
%% Every staff line is labelled with its open-string pitch.  On a Chapman staff
%% \1..\6 and -0..-4 REPLACE LilyPond's usual string-number / fingering marks
%% (the plain circled number / digit is suppressed).
%%
%% STAVES -- make Stick staves like any other; declare the tuning ONCE on the
%% group and use the melody / bass staff for each half:
%%   \new ChapmanStickStaff \with { stickTuning = \stickTwelveStringClassic } <<
%%     \new ChapmanStickMelodyStaff \melodyMusic
%%     \new ChapmanStickBassStaff   \bassMusic
%%   >>
%% ChapmanStickStaff braces the two halves (the whole instrument).  The staves
%% \alias Staff, so they also nest in StaffGroup / your own layout and take any
%% \with overrides.  (A generic ChapmanStaff + \stickMelody / \stickBass is also
%% available for manual side control.)
%% A tuning is a built-in variable (\stickTwelveStringClassic), your own
%% \makeStickTuning struct, an inline '(("D4"..)("C1"..)) SPN pair, or a
%% single side's SPN list (top line -> bottom, C4 = middle C).
%% ============================================================================


%% define-record-type is SRFI-9; LilyPond's Guile doesn't import it by default.
#(use-modules (srfi srfi-9))

%% ---- string number -> staff line ----------------------------------------
%% Staff lines are at staff-positions 4, 2, 0, -2, -4 (top -> bottom).  With
%% the usual 5 strings/staff, string 1 = top line ... string 5 = bottom line.
%% A 12-string Stick has 6 strings/staff, so one string falls OFF the 5 lines:
%%   * melody grows UPWARD  -- string 1 sits at +6 (first ledger position above)
%%   * bass   grows DOWNWARD -- the last string sits at -6 (low-E ledger below)
%% We never draw a ledger line there; the box/label just floats at that height.
%% stk-count (strings on this staff) and stk-up (melody? -> overflow upward) are
%% set per-staff and read here; for 5 strings the two directions coincide.
#(define (stk-string-pos n count up?)
   (if up?
       (- (* 2 (- count n)) 4)          ; melody: bottom string anchored at -4
       (- 4 (* 2 (- n 1)))))

%% ---- custom NoteHead properties -----------------------------------------
%% Registering them lets \tweak / \override set arbitrary per-notehead data
%% that our stencil callback and fret engraver read back.
#(set-object-property! 'stk-string 'backend-type? integer?)
#(set-object-property! 'stk-string 'backend-doc "StaffTab: string number for the box marker")
#(set-object-property! 'stk-fret 'backend-type? integer?)
#(set-object-property! 'stk-fret 'backend-doc "StaffTab: fret number for the above/below-staff label")
#(set-object-property! 'stk-count 'backend-type? integer?)
#(set-object-property! 'stk-count 'backend-doc "StaffTab: number of strings on this staff (5 or 6)")
#(set-object-property! 'stk-up 'backend-type? boolean?)
#(set-object-property! 'stk-up 'backend-doc "StaffTab: overflow extra strings upward (melody) vs downward (bass)")
#(set-object-property! 'stk-open 'backend-type? list?)
#(set-object-property! 'stk-open 'backend-doc "StaffTab: open-string semitones (from middle C), top string first")

%% ---- sides ----------------------------------------------------------------
%% `stickSide` and `stickFretDirection` take the same values: 'up, 'melody, UP
%% or CENTER mean up; 'down, 'bass or DOWN mean down.  As with other directions,
%% a number means up if it is not negative.
#(define (stk-side? x)
   (or (and (memq x '(up melody down bass)) #t) (real? x)))

%% -> UP or DOWN, or #f if X is not a side.
#(define (stk-side->dir x)
   (cond ((memq x '(up melody)) UP)
         ((memq x '(down bass)) DOWN)
         ((real? x) (if (< x 0) DOWN UP))
         (else #f)))

%% ---- custom CONTEXT properties -------------------------------------------
%% Register these so \with { stickTuning = ... } / { stickSide = ... } are
%% accepted (an unregistered context property is rejected with a warning).
%% `stickTuning` is inherited from a ChapmanStickStaff down to its ChapmanStaff
%% children; `stickSide` is set per staff.  We add them to LilyPond's internal
%% property lists directly (the public helper isn't exposed in every build).
#(let ((lily-mod (resolve-module '(lily))))
   (for-each
    (lambda (spec)
      (let ((sym (car spec)))
        (set-object-property! sym 'translation-type? (cadr spec))
        (set-object-property! sym 'translation-doc (caddr spec))
        (for-each
         (lambda (lname)
           (let ((v (module-variable lily-mod lname)))
             (if v (variable-set! v (cons sym (variable-ref v))))))
         '(all-translation-properties all-user-translation-properties))))
    (list (list 'stickTuning scheme?
                "StaffTab: this staff/group's tuning (a \\stick... struct, SPN pitch pair, or side list)")
          (list 'stickSide stk-side?
                "StaffTab: which half this staff is: 'melody (or 'up, UP) or 'bass (or 'down, DOWN)")
          (list 'stickFretDirection stk-side?
                "StaffTab: whether to place fret numbers above (UP) or below (DOWN) the staff (default: from stickSide); in a staff group, also CENTER (the default)")
          (list 'stickLabelStyle symbol?
                "StaffTab: how Stk_tuning_labels_engraver names the open strings: 'letter (the letter and accidental, F#) or 'spn (scientific pitch notation, F#3, with a small octave number) (default 'letter)")
          (list 'stickLabelAlign ly:dir?
                "StaffTab: how the open-string names line up within their column: LEFT, CENTER or RIGHT (default RIGHT)")
          (list 'stickLabelColumnAlign ly:dir?
                "StaffTab: line up the label column with the other instrument names of the system by its LEFT or RIGHT edge or its CENTER (default: unset, each column beside its own staff)")
          (list 'stickLabelPositions procedure?
                "StaffTab: a procedure (N COUNT UP) giving the staff position of the label of string N of COUNT on the side UP (#t for melody); default: the lines of a Chapman staff")
          (list 'stickAutoFret boolean?
                "StaffTab: derive a missing FRET from string + pitch (default #f)")
          (list 'stickAutoString boolean?
                "StaffTab: derive a missing STRING from fret + pitch (default #f)"))))

%% ---- open-string pitch helpers -------------------------------------------
%% A tuning names each open string in scientific pitch notation ("F#3", "Bb0",
%% "C4"; C4 = middle C).  From that one spelling we get BOTH the staff-line
%% label (letter+accidental, octave dropped) and the absolute semitone used to
%% derive frets:  fret = semitones(played note) - semitones(open string).
#(define (stk-spn-split spn)                 ; -> (values name-without-octave octave)
   (let loop ((k (string-length spn)))
     (if (and (> k 0) (char-numeric? (string-ref spn (- k 1))))
         (loop (- k 1))
         (values (substring spn 0 k)
                 (or (string->number (substring spn k (string-length spn))) 4)))))
#(define (stk-spn->label spn)
   (call-with-values (lambda () (stk-spn-split spn)) (lambda (name oct) name)))
#(define (stk-spn->semitone spn)             ; semitones from middle C (C4 = 0)
   (call-with-values (lambda () (stk-spn-split spn))
     (lambda (name oct)
       (let ((pc  (case (char-upcase (string-ref name 0))
                    ((#\C) 0) ((#\D) 2) ((#\E) 4) ((#\F) 5)
                    ((#\G) 7) ((#\A) 9) ((#\B) 11) (else 0)))
             (acc (let loop ((k 1) (a 0))
                    (if (< k (string-length name))
                        (loop (+ k 1) (case (string-ref name k)
                                        ((#\#) (+ a 1)) ((#\b) (- a 1)) (else a)))
                        a))))
         (+ pc acc (* 12 (- oct 4)))))))

%% A custom tuning is given as CHORDS of LilyPond pitches (see \makeStickTuning);
%% these turn a chord's pitches -- in written order, top string first -- into the
%% SPN strings the rest of the code uses.  stk-pitch->spn is the inverse of the
%% split/semitone helpers above:  ly:pitch -> "C4" / "F#3" / "Bb0".  No validation
%% is needed -- LilyPond has already parsed the pitches.
#(define (stk-pitch->spn p)
   (let* ((letter (list-ref '("C" "D" "E" "F" "G" "A" "B") (ly:pitch-notename p)))
          (steps  (inexact->exact (* 2 (ly:pitch-alteration p))))   ; # = +1, b = -1 each
          (acc    (cond ((> steps 0) (make-string steps #\#))
                        ((< steps 0) (make-string (- steps) #\b))
                        (else "")))
          (oct    (+ (ly:pitch-octave p) 4)))                       ; c' (octave 0) = C4
     (string-append letter acc (number->string oct))))
#(define (stk-chord->spn chord)
   (map (lambda (e) (stk-pitch->spn (ly:music-property e 'pitch)))
        (filter (lambda (e) (music-is-of-type? e 'note-event))
                (ly:music-property chord 'elements))))

%% Centre (X) of a standard notehead glyph.  Our custom circle/diamond heads
%% are drawn centred on the origin and then shifted to THIS point, so they line
%% up with the built-in triangle/square heads and sit centred over the note --
%% not shifted left (which happened when we only aligned the left edge).
#(define (stk-head-center grob)
   (let ((ext (ly:stencil-extent
                (ly:font-get-glyph (ly:grob-default-font grob) "noteheads.s2") X)))
     (/ (+ (car ext) (cdr ext)) 2.0)))

%% Ink half-widths of the custom finger-shape heads -- the single source of truth
%% for their size, used both to DRAW them and to ATTACH the stem at their edge.
#(define stk-circle-r-filled 0.48)   % filled circle (short notes)
#(define stk-circle-r-open   0.5)    % open ring (half/whole notes)
#(define stk-diamond-r       0.56)   % diamond half-diagonal; >0.5 clears the lines
#(define stk-thumb-r         0.6)    % thumb triangle half-width (the top edge)
#(define stk-head-stroke     0.13)   % outline thickness of the open shapes

%% The sizes above are for a normal-size staff.  This scale (fontSize included)
%% resizes the drawn heads and string boxes along with the font-glyph heads
%% (triangle, square) on a resized staff (\magnifyStaff, fontSize).
#(define (stk-font-mag grob)
   (magstep (ly:grob-property grob 'font-size 0)))

%% A true CIRCLE notehead (LilyPond's default head is an oval).  Filled for
%% short notes, an open ring for half/whole notes -- keeping fill = duration.
#(define (stk-circle-head grob)
   (let* ((mag    (stk-font-mag grob))
          (filled (>= (ly:grob-property grob 'duration-log 2) 2))
          (circ   (grob-interpret-markup grob
                    (if filled
                        #{ \markup \draw-circle #stk-circle-r-filled #0.0  ##t #}
                        #{ \markup \draw-circle #stk-circle-r-open   #stk-head-stroke ##f #}))))
     (ly:stencil-translate-axis (ly:stencil-scale circ mag mag)
                                (stk-head-center grob) X)))

%% A DIAMOND notehead (middle finger): a square stood on its corner -- equal
%% diagonals give 90-degree corners (not the vertically squished miThin glyph),
%% sized so its top/bottom points just clear the staff lines.  Filled for short
%% notes, an outline for half/whole; centred on the standard head like the circle.
#(define (stk-diamond-head grob)
   (let* ((mag    (stk-font-mag grob))
          (filled (>= (ly:grob-property grob 'duration-log 2) 2))
          (r      stk-diamond-r)
          (dia    (grob-interpret-markup grob
                    (if filled
                        #{ \markup \polygon #(list (cons 0 r) (cons r 0)
                                                   (cons 0 (- r)) (cons (- r) 0)) #}
                        #{ \markup \path #stk-head-stroke #(list (list 'moveto 0 r) (list 'lineto r 0)
                                                      (list 'lineto 0 (- r)) (list 'lineto (- r) 0)
                                                      (list 'closepath)) #}))))
     (ly:stencil-translate-axis (ly:stencil-scale dia mag mag)
                                (stk-head-center grob) X)))

%% A downward TRIANGLE notehead (thumb): the ring finger's triangle upside
%% down, its flat top edge on the top of the space and its point on the bottom.
%% Filled for short notes, an outline for half/whole; centred like the circle.
#(define (stk-thumb-head grob)
   (let* ((mag    (stk-font-mag grob))
          (filled (>= (ly:grob-property grob 'duration-log 2) 2))
          (r      stk-thumb-r)
          (h      0.5)
          (tri    (grob-interpret-markup grob
                    (if filled
                        #{ \markup \polygon #(list (cons (- r) h) (cons r h) (cons 0 (- h))) #}
                        #{ \markup \path #stk-head-stroke #(list (list 'moveto (- r) h) (list 'lineto r h)
                                                      (list 'lineto 0 (- h)) (list 'closepath)) #}))))
     (ly:stencil-translate-axis (ly:stencil-scale tri mag mag)
                                (stk-head-center grob) X)))

%% Where the stem meets our circle / diamond.  The head REPORTS a standard
%% notehead's width (for spacing), but our ink is narrower -- so attaching at the
%% extreme edge (+/-1) leaves a gap between stem and shape.  Attach at the INK
%% edge instead: (shape ink half-width) / (standard head half-width).  Right edge
%% for an up-stem, left edge for a down-stem.  The stem's outer edge goes there,
%% so on an open shape it goes at the outer edge of the outline: the stem then
%% covers the outline and leaves the inside of the shape clear.
#(define (stk-circle-stem-attachment grob)
   (let* ((stem   (ly:grob-object grob 'stem))
          (dir    (if (ly:grob? stem) (ly:grob-property stem 'direction) UP))
          (style  (ly:grob-property grob 'style 'default))
          (filled (>= (ly:grob-property grob 'duration-log 2) 2))
          (r      (* (stk-font-mag grob)
                     (+ (cond ((eq? style 'stk-diamond) stk-diamond-r)
                              ((eq? style 'stk-thumb) stk-thumb-r)
                              (filled stk-circle-r-filled)
                              (else stk-circle-r-open))
                        (if filled 0 (/ stk-head-stroke 2)))))
          (ext    (ly:stencil-extent
                    (ly:font-get-glyph (ly:grob-default-font grob) "noteheads.s2") X))
          (frac   (/ r (/ (- (cdr ext) (car ext)) 2.0)))
          ;; the thumb triangle is widest at its top, so its stems meet the corners
          (y      (if (eq? style 'stk-thumb) 0.9 0.0)))
     (if (< dir 0) (cons (- frac) y) (cons frac y))))

%% A hollow (outlined, transparent inside) string-marker box that sits ON TOP
%% of string line <n>.  Drawn from four thin filled edges so the inside stays
%% empty; given empty extent so it never disturbs spacing/stems.  Its height and
%% offset follow the staff (staff-space); its width and outline follow the
%% notehead (font size).
#(define (stk-string-box-stencil grob n)
   (let* ((mag   (stk-font-mag grob))
          (ss    (ly:staff-symbol-staff-space grob))
          (count (ly:grob-property grob 'stk-count 5))
          (up    (ly:grob-property grob 'stk-up #t))
          (line  (stk-string-pos n count up))
          (pos  (ly:grob-property grob 'staff-position 0))
          (dy   (* ss (/ (- line pos) 2.0))) ; staff-pos units -> spaces (line)
          (w    (* mag 1.2))                ; half width of the box
          (h    (* ss 0.25))                ; box height (~20% of a staff space)
          (t    (* mag 0.08))               ; outline thickness
          (y0   (- dy (* ss 0.02)))         ; bottom edge ~on the line
          (y1   (+ y0 h))                   ; top edge (box sits above line)
          (edge (lambda (x1 x2 ya yb)
                  (ly:round-filled-box (cons x1 x2) (cons ya yb) 0.0)))
          (box  (ly:stencil-add
                  (edge (- w) w y0 (+ y0 t))          ; bottom
                  (edge (- w) w (- y1 t) y1)          ; top
                  (edge (- w) (+ (- w) t) y0 y1)      ; left
                  (edge (- w t) w y0 y1))))           ; right
     (ly:make-stencil (ly:stencil-expr box) empty-interval empty-interval)))

%% Horizontal fan-out for a chord's string boxes: shift each box left (lowest
%% fret) -> right (highest), spaced evenly across the DISTINCT frets present in
%% the note column.  Equal frets (and single notes) -> 0, i.e. box centred on
%% the notehead.  Range is +/- (stk-string-spread * half-width) staff-spaces.
%% stk-string-spread = max box offset as a fraction of its half-width.
#(define stk-string-spread 0.5)
#(define (stk-box-xoffset grob)
   (let ((f (ly:grob-property grob 'stk-fret #f)))
     (if (not f) 0.0
         (let* ((nc    (ly:grob-parent grob X))
                (heads (if (ly:grob? nc)
                           (ly:grob-array->list (ly:grob-object nc 'note-heads))
                           (list grob)))
                (frets (sort (delete-duplicates
                               (filter-map (lambda (h) (ly:grob-property h 'stk-fret #f)) heads)) <))
                (nd    (length frets))
                (idx   (list-index (lambda (x) (= x f)) frets)))
           (if (or (<= nd 1) (not idx)) 0.0
               (* (stk-font-mag grob) stk-string-spread 0.8
                  (- (* 2.0 (/ idx (- nd 1))) 1.0)))))))

%% Global notehead stencil: pick the head shape from 'style ('circle -> our
%% circle, otherwise the built-in glyph, which handles fill-by-duration itself)
%% and, when this note carries a string number, add the box on top -- centred on
%% the notehead and fanned out by fret within a chord (see stk-box-xoffset).
%% Plain notes (no string/finger) have style unset and no stk-string, so render
%% normally.
%% The string number (\1..\6 -> stk-string) and finger (-0..-4 -> style) that a
%% note may carry are folded into these grob properties EARLY by
%% Stk_input_engraver, so here we just read the properties back.
#(define (stk-note-stencil grob)
   (let* ((style (ly:grob-property grob 'style 'default))
          (n     (ly:grob-property grob 'stk-string #f))
          (raw   (cond ((eq? style 'circle)      (stk-circle-head grob))
                       ((eq? style 'stk-diamond) (stk-diamond-head grob))
                       ((eq? style 'stk-thumb)   (stk-thumb-head grob))
                       (else                     (ly:note-head::print grob)))))
     (if (or n (memq style '(circle stk-diamond doThin laThin stk-thumb)))
         ;; Normalise every StaffTab head to a standard notehead's footprint:
         ;; center the ink on the standard glyph's centre AND report the standard
         ;; glyph's X-extent, so the note column / stem position all four shapes
         ;; identically (otherwise a narrower shape like the circle drifts).
         (let* ((std   (ly:stencil-extent
                         (ly:font-get-glyph (ly:grob-default-font grob) "noteheads.s2") X))
                (mid   (/ (+ (car std) (cdr std)) 2.0))
                (inked (ly:stencil-translate-axis
                         (ly:stencil-aligned-to raw X CENTER) mid X))
                (head  (ly:make-stencil (ly:stencil-expr inked)
                                        std (ly:stencil-extent inked Y))))
           (if n
               (ly:stencil-add head
                 (ly:stencil-translate-axis (stk-string-box-stencil grob n)
                                            (+ mid (stk-box-xoffset grob)) X))
               head))
         raw)))

%% ---- \1..\6 / -0..-4 reader ---------------------------------------------
%% LilyPond's own string-number (\1..\6) and fingering (-0..-4) post-events ride
%% along in each note's `articulations`.  This Staff-level engraver reads them
%% off every note head as it is acknowledged -- the same point (and the same way)
%% LilyPond's New_fingering_engraver does, which is more reliable than reading
%% them back at stencil time -- and folds them into our grob properties:
%%   string-number -> NoteHead.stk-string  (drives the string bar)
%%   fingering digit -> NoteHead.style      (0 down triangle, 1 circle,
%%                                           2 diamond, 3 triangle, 4 square)
%% We only fill in a property still at its default, so an explicit override on a
%% note would win.
%% Apply a fingering digit (0..4) to a note head as a StaffTab shape, unless the
%% head already carries an explicit style.
#(define (stk-shape-head! head digit)
   ;; a fingering digit/letter (0..4, or t/i/m/a/c with p and x as in LilyPond's
   ;; StrokeFinger p i m a x) -> the notehead style the stencil draws (letters
   ;; kept as aliases in case a caller uses them).
   (define (finger-style ch)
     (case ch ((#\t #\p #\0) 'stk-thumb)       ; thumb  0  (downward triangle)
              ((#\i #\1) 'circle)          ; index  1
              ((#\m #\2) 'stk-diamond)     ; middle 2  (square-on-corner diamond)
              ((#\a #\3) 'doThin)          ; ring   3
              ((#\c #\x #\4) 'laThin)          ; little 4
              (else 'default)))
   (when (and (integer? digit) (ly:grob? head)
              (eq? 'default (ly:grob-property head 'style 'default)))
     (let ((sty (finger-style (integer->char (+ 48 digit)))))
       (unless (eq? sty 'default)
         (ly:grob-set-property! head 'style sty)
         (when (memq sty '(circle stk-diamond stk-thumb))
           (ly:grob-set-property! head 'stem-attachment stk-circle-stem-attachment))))))

%% Apply a "fingering" grob to a note head.  A \fr postfix rides in as a hidden
%% fingering carrying an stk-fret property -> set the head's fret; a real -0..-4
%% fingering has only a digit -> set the head's shape.  (An explicit value on the
%% head wins in either case.)
#(define (stk-finger-apply! fg head)
   (let ((fret (ly:grob-property fg 'stk-fret #f)))
     (if (integer? fret)
         (when (and (ly:grob? head)
                    (not (integer? (ly:grob-property head 'stk-fret #f))))
           (ly:grob-set-property! head 'stk-fret fret))
         (stk-shape-head! head (ly:event-property (ly:grob-property fg 'cause) 'digit)))))

%% Resolve this staff's StaffTab config from context properties `stickTuning`
%% (inherited from the enclosing ChapmanStickStaff, or set on the staff) and
%% `stickSide` (melody or bass, see stk-side?).  -> (count up? opens labels), #f if
%% not a configured Stick staff.
#(define (stk-context-config context)
   (let ((tuning (ly:context-property context 'stickTuning #f))
         (side   (stk-side->dir (ly:context-property context 'stickSide #f))))
     (and tuning side
          (let* ((up    (= side UP))
                 (names (stk-side-pitches tuning up)))
            (list (length names) up
                  (map stk-spn->semitone names)
                  (map stk-spn->label names))))))

%% After strings (\1..\6) and explicit frets (\fr) are in place, optionally fill
%% in the OTHER of {fret, string} from the note's pitch.  Two independent toggles,
%% both OFF by default:
%%   stickAutoFret   (##t): string but no fret -> fret = note - open[string]
%%   stickAutoString (##t): fret but no string -> the string whose open pitch is
%%                          exactly (note - fret)
%% With a toggle off (or nothing derivable) the note keeps whatever it has.
#(define (stk-derive-head! context head)
   (let ((auto-fret   (ly:context-property context 'stickAutoFret   #f))
         (auto-string (ly:context-property context 'stickAutoString #f)))
     (when (or auto-fret auto-string)
       (let ((str   (ly:grob-property head 'stk-string #f))
             (fret  (ly:grob-property head 'stk-fret #f))
             (opens (ly:grob-property head 'stk-open '()))
             (ev    (ly:grob-property head 'cause)))
         (when (and (pair? opens) (ly:stream-event? ev)
                    (ly:pitch? (ly:event-property ev 'pitch)))
           (let ((sem (ly:pitch-semitones (ly:event-property ev 'pitch))))
             (cond
              ;; string given, fret missing -> derive the FRET
              ((and auto-fret (integer? str) (not (integer? fret)) (<= 1 str (length opens)))
               (let ((f (- sem (list-ref opens (- str 1)))))
                 (if (< f 0)
                     (ly:warning "stafftab: note is below open string ~a (fret ~a)" str f)
                     (ly:grob-set-property! head 'stk-fret f))))
              ;; fret given, string missing -> derive the string whose open pitch
              ;; equals (note - fret); if none matches, leave it (no box)
              ((and auto-string (integer? fret) (not (integer? str)))
               (let loop ((i 1) (os opens))
                 (cond ((null? os) #f)
                       ((= (car os) (- sem fret)) (ly:grob-set-property! head 'stk-string i))
                       (else (loop (+ i 1) (cdr os)))))))))))))

#(define (Stk_input_engraver context)
   (let ((cfg #f) (fingers '()) (heads '()))   ; cfg = (count up? opens labels)
     (make-engraver
      ((initialize engraver)
       (set! cfg (stk-context-config context)))
      (acknowledgers
       ((note-head-interface engraver grob source-engraver)
        (set! heads (cons grob heads))
        (when cfg    ; stamp this staff's tuning data onto the head for the stencils
          (ly:grob-set-property! grob 'stk-count (list-ref cfg 0))
          (ly:grob-set-property! grob 'stk-up    (list-ref cfg 1))
          (ly:grob-set-property! grob 'stk-open  (list-ref cfg 2)))
        ;; string number (\1..\6) rides in the note's articulations -> stk-string
        (let ((ev (ly:grob-property grob 'cause)))
          (when (ly:stream-event? ev)
            (for-each
             (lambda (art)
               (let ((sn (ly:event-property art 'string-number)))
                 (when (and (number? sn)
                            (not (number? (ly:grob-property grob 'stk-string #f))))
                   (ly:grob-set-property! grob 'stk-string sn))))
             (ly:event-property ev 'articulations)))))
       ;; A fingering (-0..-4) -- and a \fr postfix, which rides in as a hidden
       ;; fingering -- is NOT in the note's articulations, but LilyPond still
       ;; makes a Fingering grob.  Collect them; at end of timestep resolve each
       ;; to its note head(s) (X-parent is the head in a chord, the whole
       ;; NoteColumn on a lone note) and apply the shape or fret.
       ((finger-interface engraver grob source-engraver)
        (set! fingers (cons grob fingers))))
      ((stop-translation-timestep engraver)
       ;; 1. apply fingerings (notehead shapes) and \fr frets to their heads
       (for-each
        (lambda (fg)
          (let ((par (ly:grob-parent fg X)))
            (cond
             ((and (ly:grob? par) (grob::has-interface par 'note-head-interface))
              (stk-finger-apply! fg par))
             ((and (ly:grob? par) (grob::has-interface par 'note-column-interface))
              (let ((hs (ly:grob-object par 'note-heads)))
                (when (ly:grob-array? hs)
                  (for-each (lambda (h) (stk-finger-apply! fg h))
                            (ly:grob-array->list hs))))))))
        fingers)
       ;; 2. now that strings + explicit frets are set, auto-derive the missing one
       (for-each (lambda (h) (stk-derive-head! context h)) heads)
       (set! fingers '())
       (set! heads '())))))

%% ---- fret label engraver -------------------------------------------------
%% Each timestep, collect the noteheads carrying a fret, order them by STRING --
%% top string (1) first, matching the tuning's top->bottom definition -- and emit
%% ONE TextScript ("5.5.7") anchored to their note column.  Direction is the
%% `stickFretDirection` context property if set, otherwise from `stickSide`
%% (above the melody staff, below the bass staff).
#(define (stk-fret-direction context)
   (or (stk-side->dir (ly:context-property context 'stickFretDirection #f))
       (stk-side->dir (ly:context-property context 'stickSide #f))
       UP))

%% 0 is the Stick's open position, shown "X" (frets read X, 1, 2, 3, ...);
%% every other fret prints as its number.
#(define (stk-fret->string f) (if (= f 0) "X" (number->string f)))

%% Sorts (NoteHead . side) pairs into reading order: melody strings before bass
%% strings, each from the top string down.  A head whose string is unresolved
%% goes last on its side.
#(define (stk-fret-sort entries)
   (define (key e)
     (let ((s (ly:grob-property (car e) 'stk-string #f)))
       (+ (if (eqv? (cdr e) DOWN) 1000 0) (if (integer? s) s 999))))
   (sort entries (lambda (a b) (< (key a) (key b)))))

%% The fret numbers of a list of fretted (NoteHead . side) pairs, joined with dots.
#(define (stk-fret-text sorted)
   (string-join
    (map (lambda (e) (stk-fret->string (ly:grob-property (car e) 'stk-fret)))
         sorted)
    "."))

%% Makes a row of fret numbers in ENGRAVER's staff, hung on the staff's
%% VerticalAxisGroup VAG.  SORTED is a promise of the fretted (NoteHead . side)
%% pairs in reading order; it is forced at layout time, so a group's row can
%% include frets that other staves set after this staff made the row.  The
%% row is centered on the first of them.  CAUSE is any of the noteheads.
#(define (stk-make-fret-row engraver cause vag sorted)
   (let ((label (ly:engraver-make-grob engraver 'TextScript cause))
         (col   (ly:grob-parent cause X)))     ; its NoteColumn
     (ly:grob-set-property! label 'text
       (lambda (g) (make-simple-markup (stk-fret-text (force sorted)))))
     ;; A touch smaller than melody text: fret numbers read as annotations,
     ;; and the narrower glyphs reduce collisions between adjacent labels.
     (ly:grob-set-property! label 'font-size -2.5)
     ;; Centre the label's INK on the notehead's centre, both measured in
     ;; the NoteColumn frame.  We compute the offset ourselves (target
     ;; minus half the label's own width) because setting X-offset to a
     ;; custom callback bypasses the self-alignment-X machinery.  In a
     ;; group, the head can be in another staff's NoteColumn, so measure
     ;; through their common refpoint (the PaperColumn).
     (ly:grob-set-parent! label X col)
     (ly:grob-set-parent! label Y vag)
     (ly:grob-set-property! label 'X-offset
       (lambda (lbl)
         (let* ((head (car (car (force sorted))))
                (ref  (ly:grob-common-refpoint head col X)))
           (- (interval-center (ly:grob-extent head ref X))
              (ly:grob-relative-coordinate col ref X)
              (interval-center (ly:grob-extent lbl lbl X))))))
     ;; Let the label FLOAT just past the notes (outside-staff): this
     ;; auto-clears the staff and any ledger notes, reserves vertical
     ;; space so consecutive systems get a small gap only where a fret
     ;; row exists, and needs no fragile staff-position math (which isn't
     ;; available this early anyway).  staff-padding sets the baseline
     ;; distance from the staff: it must clear the tallest STEM under the
     ;; row, otherwise stems poke above it and the numbers stagger note by
     ;; note instead of reading as one straight row.  (Raise it if a
     ;; high-stem passage still staggers; lower it to sit closer.)
     (ly:grob-set-property! label 'outside-staff-priority 350)
     (ly:grob-set-property! label 'staff-padding 3.5)
     label))

%% ---- fret rows of a staff group -------------------------------------------
%% Stk_fret_engraver also works in a staff group (GrandStaff, StaffGroup, ...)
%% around Chapman staves.  There it prints the fret numbers of all the group's
%% staves in ONE row, as if all the notes were on one staff: melody strings
%% first, then bass strings, each from the top string down, joined with dots.
%% The group's `stickFretDirection` places the row among the staves shown in a
%% system (\RemoveEmptyStaves may remove some): UP above the first, DOWN below
%% the last, CENTER (the default) between the first two.  If only one staff is
%% shown, CENTER reads as UP, as on a single staff.
%%
%% Each staff's engraver makes a candidate row every timestep, and once the
%% systems are known, one candidate per timestep is kept.  The rows are made by
%% the staves, not the group, so that each row belongs to its staff's
%% VerticalAxisGroup like any other script: a grob made in the group and added
%% to a staff's VerticalAxisGroup sends the vertical spacing into endless
%% recursion.  Fret numbers are only known once every staff has finished the
%% timestep, so the text is computed at layout time.

%% A group's fret column: its fret numbers at one moment.  HEADS are the
%% noteheads of its staves as (NoteHead . side) pairs; CANDIDATES are the
%% candidate rows as (index . TextScript) pairs; SORTED is a promise of the
%% fretted heads in reading order; PICKED? is set once a row is kept.
#(define-record-type <stk-fret-column>
   (stk-make-fret-column* heads candidates sorted picked?)
   stk-fret-column?
   (heads      stk-fret-column-heads      stk-fret-column-heads-set!)
   (candidates stk-fret-column-candidates stk-fret-column-candidates-set!)
   (sorted     stk-fret-column-sorted)
   (picked?    stk-fret-column-picked?    stk-fret-column-picked?-set!))

#(define (stk-make-fret-column)
   (letrec ((fc (stk-make-fret-column*
                 '() '()
                 (delay (stk-fret-sort
                         (filter (lambda (e)
                                   (integer? (ly:grob-property (car e) 'stk-fret #f)))
                                 (stk-fret-column-heads fc))))
                 #f)))
     fc))

%% A group's state: STAVES counts the staves that joined it; COLUMN is the
%% fret column of the current timestep.
#(define-record-type <stk-group>
   (stk-make-group staves column)
   stk-group?
   (staves stk-group-staves stk-group-staves-set!)
   (column stk-group-column stk-group-column-set!))

%% group context -> its <stk-group>.
#(define stk-fret-groups (make-weak-key-hash-table))

%% The nearest enclosing context with a group Stk_fret_engraver, or #f.
#(define (stk-fret-group context)
   (let ((c (ly:context-parent context)))
     (and (ly:context? c)
          (if (hashq-ref stk-fret-groups c) c (stk-fret-group c)))))

%% Adds a staff to GROUP; returns its index, which orders the staves from the
%% top down (in order of creation).
#(define (stk-fret-group-join! group)
   (let* ((g (hashq-ref stk-fret-groups group))
          (i (stk-group-staves g)))
     (stk-group-staves-set! g (+ i 1))
     i))

%% A group's direction keeps CENTER, which a staff reads as UP.
#(define (stk-group-fret-direction group)
   (let ((d (ly:context-property group 'stickFretDirection #f)))
     (if (or (not d) (eqv? d CENTER))
         CENTER
         (stk-side->dir d))))

%% Whether ROW's staff is shown in ROW's system.  This settles
%% \RemoveEmptyStaves for the staff first; a removed staff takes its rows with it.
#(define (stk-row-shown? row)
   (ly:hara-kiri-group-spanner::force-hara-kiri-callback (ly:grob-parent row Y))
   (grob::is-live? row))

%% Keeps the candidate row that DIR picks among the staves shown in the system,
%% points it in the right direction, and removes the other candidates.  Called
%% after line breaking; the first call does the work for the whole column.
#(define (stk-pick-group-row! fc dir)
   (unless (stk-fret-column-picked? fc)
     (stk-fret-column-picked?-set! fc #t)
     (let* ((rows  (sort (stk-fret-column-candidates fc)
                         (lambda (a b) (< (car a) (car b)))))
            (shown (filter (lambda (r) (stk-row-shown? (cdr r))) rows))
            (keep  (cond ((null? (force (stk-fret-column-sorted fc))) #f)
                         ((null? shown) #f)
                         ((= dir DOWN) (last shown))
                         (else (car shown)))))
       (for-each (lambda (r) (unless (eq? r keep) (ly:grob-suicide! (cdr r))))
                 rows)
       (when keep
         (ly:grob-set-property! (cdr keep) 'direction
           (cond ((not (= dir CENTER)) dir)
                 ((pair? (cdr shown)) DOWN)    ; between the first two staves
                 (else UP)))
         ;; Between two staves, the row floats below the first like any other
         ;; script, which reserves its space; at output it moves to the middle
         ;; of the gap, so that every row of the system is on one line.
         (when (and (= dir CENTER) (pair? (cdr shown)))
           (ly:grob-set-property! (cdr keep) 'extra-offset
             (lambda (row)
               (stk-row-midway-offset row (ly:grob-parent (cdr (cadr shown)) Y)))))))))

%% The StaffSymbol of a staff's VerticalAxisGroup VAG, or #f.
#(define (stk-vag-staff-symbol vag)
   (find (lambda (g) (grob::has-interface g 'staff-symbol-interface))
         (ly:grob-array->list (ly:grob-object vag 'elements))))

%% The extra-offset that centres ROW, below its staff, between that staff and
%% the staff of the VerticalAxisGroup BELOW.  extra-offset is in the row's own
%% staff spaces.
#(define (stk-row-midway-offset row below)
   (let ((sys   (ly:grob-system row))
         (upper (stk-vag-staff-symbol (ly:grob-parent row Y)))
         (lower (stk-vag-staff-symbol below)))
     (if (and sys upper lower)
         (cons 0
               (/ (- (* 0.5 (+ (car (ly:grob-extent upper sys Y))
                               (cdr (ly:grob-extent lower sys Y))))
                     (interval-center (ly:grob-extent row sys Y)))
                  (ly:staff-symbol-staff-space row)))
         '(0 . 0))))

%% Makes the candidate row of STAFF, the INDEXth staff of GROUP, at the end of
%% a timestep.
#(define (stk-make-group-row engraver staff vag index group)
   (let ((fc (stk-group-column (hashq-ref stk-fret-groups group))))
     (when (pair? (stk-fret-column-heads fc))
       (let ((label (stk-make-fret-row engraver (car (car (stk-fret-column-heads fc)))
                                       vag (stk-fret-column-sorted fc)))
             (dir   (stk-group-fret-direction group)))
         ;; full size even on a smaller staff: cancel the staff's fontSize,
         ;; which Font_size_engraver adds on
         (ly:grob-set-property! label 'font-size
           (- -2.5 (ly:context-property staff 'fontSize 0)))
         (stk-fret-column-candidates-set!
          fc (cons (cons index label) (stk-fret-column-candidates fc)))
         (ly:grob-set-property! label 'after-line-breaking
           (lambda (g) (stk-pick-group-row! fc dir)))))))

%% The group's half of Stk_fret_engraver: collects the noteheads of the timestep.
#(define (stk-group-fret-engraver context)
   (let ((g (stk-make-group 0 (stk-make-fret-column))))
     (hashq-set! stk-fret-groups context g)
     (make-engraver
      ((start-translation-timestep engraver)
       ;; Start a new fret column for this timestep's row.
       (stk-group-column-set! g (stk-make-fret-column)))
      (acknowledgers
       ((note-head-interface engraver grob source-engraver)
        ;; Collect the noteheads of the group's Chapman staves, with their side.
        (let* ((staff (ly:context-find (ly:translator-context source-engraver) 'Staff))
               (side  (and staff (stk-side->dir (ly:context-property staff 'stickSide #f))))
               (fc    (stk-group-column g)))
          (when side
            (stk-fret-column-heads-set!
             fc (cons (cons grob side) (stk-fret-column-heads fc))))))))))

%% The staff's half of Stk_fret_engraver: makes the rows.
#(define (stk-staff-fret-engraver context)
   (let ((group #f) (index #f) (vag #f) (heads '()))
     (make-engraver
      ((initialize engraver)
       ;; Join the enclosing group's row, if any, as a staff with a side.
       (set! group (stk-fret-group context))
       (when (and group (stk-side? (ly:context-property context 'stickSide #f)))
         (set! index (stk-fret-group-join! group))))
      (acknowledgers
       ((axis-group-interface engraver grob source-engraver)
        ;; Remember the staff's VerticalAxisGroup, to hang the rows on.
        (when (eq? (grob::name grob) 'VerticalAxisGroup)
          (set! vag grob)))
       ((note-head-interface engraver grob source-engraver)
        ;; Collect the staff's noteheads in this timestep.
        (set! heads (cons grob heads))))
      ((stop-translation-timestep engraver)
       ;; Make this timestep's row: a candidate for the group's row in a
       ;; group, otherwise the staff's own row of its fretted heads.
       (cond
        (index
         (stk-make-group-row engraver context vag index group))
        ((not group)
         (let ((fretted (filter (lambda (h) (integer? (ly:grob-property h 'stk-fret #f)))
                                heads)))
           (when (pair? fretted)
             (let ((label (stk-make-fret-row
                           engraver (car fretted) vag
                           (delay (stk-fret-sort (map (lambda (h) (cons h UP)) fretted))))))
               (ly:grob-set-property! label 'direction (stk-fret-direction context)))))))
       (set! heads '())))))

%% In a staff, print the fret numbers of the staff; in a staff group, those of
%% all its staves (see above).
#(define (Stk_fret_engraver context)
   (if (eq? (ly:context-find context 'Staff) context)
       (stk-staff-fret-engraver context)
       (stk-group-fret-engraver context)))

#(ly:register-translator
  Stk_fret_engraver 'Stk_fret_engraver
  '((grobs-created . (TextScript))
    (events-accepted . ())
    (properties-read . (stickFretDirection stickSide fontSize))
    (properties-written . ())
    (description . "StaffTab: print fret numbers above or below a Chapman
staff, or in one row for the Chapman staves of a staff group.")))

%% ---- per-line string labels (printed to the left of each clef) ----------
%% The open strings in scientific pitch notation, as F♯ followed by a small
%% octave number.  The rows are as tall as a letter, so nothing may leave the
%% letter's height: the accidentals hang from the letter's top (scaled down if
%% taller) and the octave number stands on its baseline.
#(define-markup-command (stk-spn layout props spn) (string?)
   (call-with-values (lambda () (stk-spn-split spn))
     (lambda (name oct)
       (let* ((stil   (lambda (m) (interpret-markup layout props m)))
              (letter (stil (substring name 0 1)))
              (top    (cdr (ly:stencil-extent letter Y)))
              (fit    (lambda (s)
                        ;; S scaled to the letter's height and hung from its top
                        (let* ((ext (ly:stencil-extent s Y))
                               (k   (min 1 (/ top (interval-length ext))))
                               (s   (ly:stencil-scale s k k)))
                          (ly:stencil-translate-axis
                           s (- top (cdr (ly:stencil-extent s Y))) Y))))
              (accs   (map (lambda (c)
                             (fit (stil (make-fontsize-markup
                                         -1 (if (eqv? c #\#)
                                                (make-text-sharp-markup)
                                                (make-text-flat-markup))))))
                           (string->list (substring name 1))))
              (digit  (stil (make-fontsize-markup -4 (number->string oct))))
              (digit  (ly:stencil-translate-axis
                       digit (- (car (ly:stencil-extent digit Y))) Y))
              (row    (fold (lambda (s acc) (ly:stencil-combine-at-edge acc X RIGHT s 0.05))
                            letter (append accs (list digit)))))
         ;; the letter alone sets the height, so the row centres on it
         (ly:make-stencil (ly:stencil-expr row)
                          (ly:stencil-extent row X)
                          (ly:stencil-extent letter Y))))))

%% A label column of LABELS (markups, top string first) at the staff
%% POSITIONS (+4 = top line of a Chapman staff, 0 = middle, -4 = bottom),
%% each name centred on its line and aligned by ALIGN (LEFT, CENTER, RIGHT).
%% The offsets are in staff spaces, so the font size changes only the
%% letters, never their lines.  A transparent strut makes the column's
%% vertical extent symmetric about the middle line; otherwise InstrumentName
%% centres a lopsided column (6 strings) on the staff and it slides off the
%% lines.
#(define (stk-labels-markup labels positions align)
   (let* ((ys    (map (lambda (p) (/ p 2.0)) positions))
          (m     (+ (apply max (map abs ys)) 0.4))
          (rows  (map (lambda (y txt)
                        (make-translate-markup
                         (cons 0.0 y)
                         (make-general-align-markup
                          Y CENTER (make-general-align-markup X align txt))))
                      ys labels))
          (strut (make-with-dimensions-markup (cons 0.0 0.0) (cons (- m) m) (make-null-markup))))
     (make-fontsize-markup -6 (make-overlay-markup (cons strut rows)))))

%% An X-offset for an instrument name that lines it up with the other
%% instrument names of its system: their leftmost left edge (DIR = LEFT),
%% rightmost right edge (RIGHT), or the centre of the widest (CENTER).
#(define (stk-aligned-instrument-name dir)
   (lambda (grob)
     (let* ((base  system-start-text::calc-x-offset)
            (ext   (lambda (g)
                     (let ((s (ly:grob-property g 'stencil)))
                       (and (ly:stencil? s)
                            (let ((e (ly:stencil-extent s X)))
                              (and (not (interval-empty? e))
                                   (coord-translate e (base g))))))))
            (exts  (filter-map
                    (lambda (g) (and (grob::has-interface g 'system-start-text-interface)
                                     (ext g)))
                    (ly:grob-array->list
                     (ly:grob-object (ly:grob-system grob) 'elements))))
            (edge  (lambda (e) (cond ((eqv? dir LEFT) (car e))
                                     ((eqv? dir RIGHT) (cdr e))
                                     (else (interval-center e)))))
            (own   (ext grob)))
       (if (and own (pair? exts))
           (+ (base grob)
              (- (cond ((eqv? dir LEFT) (apply min (map car exts)))
                       ((eqv? dir RIGHT) (apply max (map cdr exts)))
                       (else (edge (car (sort exts (lambda (a b)
                                                     (> (interval-length a)
                                                        (interval-length b))))))))
                 (edge own)))
           (base grob)))))

%% Stk_tuning_labels_engraver labels each line of a Chapman staff with the
%% open string it stands for, as the staff's instrumentName, by
%% stickLabelStyle, stickLabelAlign, stickLabelColumnAlign and
%% stickLabelPositions.  The Chapman staves consist it; \remove it (or
%% \omit InstrumentName) for a staff without labels, or consist it in
%% another staff that has stickTuning and stickSide.
#(define (Stk_tuning_labels_engraver context)
   (make-engraver
    ((initialize engraver)
     ;; before InstrumentName is made
     (let ((tuning (ly:context-property context 'stickTuning #f))
           (side   (stk-side->dir (ly:context-property context 'stickSide #f))))
       (when (and tuning side)
         (let* ((up    (= side UP))
                (spns  (stk-side-pitches tuning up))
                (count (length spns))
                (pos   (ly:context-property context 'stickLabelPositions stk-string-pos))
                (spn?  (eq? (ly:context-property context 'stickLabelStyle 'letter) 'spn)))
           (ly:context-set-property!
            context 'instrumentName
            (stk-labels-markup
             (map (lambda (spn) (if spn? (make-stk-spn-markup spn) (stk-spn->label spn))) spns)
             (map (lambda (n) (pos n count up)) (iota count 1))
             (ly:context-property context 'stickLabelAlign RIGHT)))))))
    (acknowledgers
     ((system-start-text-interface engraver grob source-engraver)
      (let ((dir (ly:context-property context 'stickLabelColumnAlign #f)))
        (when (ly:dir? dir)
          (ly:grob-set-property! grob 'X-offset (stk-aligned-instrument-name dir))))))))

%% ---- the Chapman Stick contexts ------------------------------------------
%% Shared, tuning-INDEPENDENT staff behaviour (the two engravers plus the
%% notehead / label cosmetics), spliced into each staff context below so there is
%% a single copy.
stickStaffBehaviour = \with {
  %% read \1..\6 / -0..-4 / \fr into stk-string / notehead style / stk-fret;
  %% consist the input reader BEFORE the fret engraver so a \fr fret (resolved at
  %% end of timestep) is in place when the fret label is emitted.
  \consists #Stk_input_engraver
  \consists #Stk_fret_engraver
  \consists #Stk_tuning_labels_engraver
  \override InstrumentName.self-alignment-X = #RIGHT   % hug the clef
  \override InstrumentName.padding = #0.3
  %% Route EVERY notehead through our stencil (harmless for plain notes -- it
  %% falls back to the default head) so a bare \1..\6 / -0..-4 still shapes it.
  \override NoteHead.stencil = #stk-note-stencil
  %% ...and hide LilyPond's built-in string-number circle and fingering digit:
  %% \1..\6 and -0..-4 are repurposed as StaffTab string bars / head shapes.
  \override StringNumber.stencil = ##f
  \override Fingering.stencil = ##f
}

%% Three single staves, all \alias Staff, and accepted wherever a Staff is (so
%% they nest in StaffGroup / PianoStaff / GrandStaff / your own layout and take
%% any \with overrides):
%%   ChapmanStickMelodyStaff / ChapmanStickBassStaff -- the melody / bass half with
%%     the side baked in; just hand it music, no \stickMelody / \stickBass needed.
%%   ChapmanStaff -- generic; YOU pick the side with \stickMelody / \stickBass (for
%%     full manual control, or a staff you configure yourself).
%% ChapmanStickStaff braces a melody+bass pair (the whole instrument, one shared
%% tuning) with a plain system-start bar -- no piano brace:
%%   \new ChapmanStickStaff \with { stickTuning = \stickTwelveStringClassic } <<
%%     \new ChapmanStickMelodyStaff \melodyMusic
%%     \new ChapmanStickBassStaff   \bassMusic
%%   >>
%% A tuning is a built-in variable (\stickTwelveStringClassic), a \makeStickTuning
%% struct, an inline '((mel)(bass)) pair, or one side's list; set it on the group
%% or on a lone staff.  A top-level \layout registers these for every \score, so
%% users need not touch their own \layout.
\layout {
  \context {
    \Staff \name ChapmanStaff \alias Staff
    \stickStaffBehaviour
  }
  \context {
    \Staff \name ChapmanStickMelodyStaff \alias Staff
    \stickStaffBehaviour
    stickSide = #'up                       %% melody half -- strings/frets go UP
  }
  \context {
    \Staff \name ChapmanStickBassStaff \alias Staff
    \stickStaffBehaviour
    stickSide = #'down                     %% bass half -- strings/frets go DOWN
  }
  \context {
    \PianoStaff
    \name ChapmanStickStaff
    \accepts ChapmanStickMelodyStaff
    \accepts ChapmanStickBassStaff
    \accepts ChapmanStaff
    \defaultchild ChapmanStickMelodyStaff
    %% no piano brace -- just the plain system-start bar (as ungrouped staves get)
    \override SystemStartBrace.stencil = ##f
    systemStartDelimiter = #'SystemStartBar
  }
  %% \alias does not make a parent accept a context: without these, LilyPond
  %% cannot create the staff inside a GrandStaff or StaffGroup.
  \inherit-acceptability ChapmanStaff Staff
  \inherit-acceptability ChapmanStickMelodyStaff Staff
  \inherit-acceptability ChapmanStickBassStaff Staff
  \inherit-acceptability ChapmanStickStaff PianoStaff
}

%% Fret numbers hang BELOW the bass staff and ABOVE the melody staff, so between
%% two systems a bass fret row can bump into the next system's melody fret row.
%% Give systems a little extra default breathing room.  This is a top-level
%% \paper default, so a user's own \paper (which follows the \include) overrides
%% it -- bump the padding there if a very dense fret passage still overlaps.
\paper {
  system-system-spacing.padding = #4
}

%% ---- standard Chapman Stick tunings --------------------------------------
%% Each entry:  (name  (melody strings top->bottom)  (bass strings top->bottom)).
%% Each string is an open pitch in SCIENTIFIC PITCH NOTATION (C4 = middle C), so
%% the fret can be derived automatically (fret = played-note - open-string) and
%% the staff-line label is just the letter name with the octave dropped.  Set a
%% tuning via the `stickTuning` context property (on a ChapmanStickStaff or a
%% ChapmanStaff).  Octaves were
%% resolved from tunings.yaml (melody descends top->bottom, bass ascends; the
%% 12-string melodies that carry no anchor follow their 10-string sibling).
%% A TUNING is a small record (struct): its display NAME stored with the melody
%% and bass open-string lists, so each \stick... variable (and any you build with
%% \makeStickTuning) carries its own name.  Field access is via the generated
%% accessors -- stk-tuning-name / -melody / -bass -- Scheme has no dot syntax.
#(define-record-type <stk-tuning>
   (make-stk-tuning name melody bass)
   stk-tuning?
   (name   stk-tuning-name)
   (melody stk-tuning-melody)
   (bass   stk-tuning-bass))

#(define stk-tuning-data
  '(;; --- 10-string (5 melody + 5 bass) ---
    ("10-String Matched Reciprocal"          ("C4" "G3" "D3" "A2" "E2")           ("C1" "G1" "D2" "A2" "E3"))
    ("10-String Classic"                    ("D4" "A3" "E3" "B2" "F#2")          ("C1" "G1" "D2" "A2" "E3"))
    ("10-String Baritone Melody"             ("A3" "E3" "B2" "F#2" "C#2")         ("C1" "G1" "D2" "A2" "E3"))
    ("10-String Deep Matched Reciprocal"      ("Bb3" "F3" "C3" "G2" "D2")          ("Bb0" "F1" "C2" "G2" "D3"))
    ("10-String Raised Matched Reciprocal"    ("D4" "A3" "E3" "B2" "F#2")          ("D1" "A1" "E2" "B2" "F#3"))
    ("10-String Full Baritone"               ("A3" "E3" "B2" "F#2" "C#2")         ("D1" "A1" "E2" "B2" "F#3"))
    ("10-String Dual Bass Reciprocal"         ("C4" "G3" "D3" "A2" "E2")           ("B0" "F#1" "C#2" "G#2" "D#3"))
    ("10-String Alto"                       ("G4" "D4" "A3" "E3" "B2")           ("C2" "G2" "D3" "A3" "E4"))
    ("10-String Greg Howard Extended Alto"     ("A4" "E4" "B3" "F#3" "C#3")         ("C2" "G2" "D3" "A3" "E4"))
    ("10-String Bob Culbertson Expanded Alto"  ("A4" "E4" "B3" "F#3" "C#3")         ("A2" "E3" "B3" "F#4" "C#5"))
    ;; --- 12-string (6 melody + 6 bass) ---
    ("12-String Matched Reciprocal"          ("C4" "G3" "D3" "A2" "E2" "B1")      ("C1" "G1" "D2" "A2" "E3" "B3"))
    ("12-String Classic"                    ("D4" "A3" "E3" "B2" "F#2" "C#2")    ("C1" "G1" "D2" "A2" "E3" "B3"))
    ("12-String Matched Reciprocal High Bass 4th" ("C4" "G3" "D3" "A2" "E2" "B1")    ("C1" "G1" "D2" "A2" "E3" "A3"))
    ("12-String Classic High Bass 4th"         ("C4" "G3" "D3" "A2" "E2" "A1")      ("C1" "G1" "D2" "A2" "E3" "A3"))
    ("12-String Deep Matched Reciprocal"      ("Bb3" "F3" "C3" "G2" "D2" "A1")     ("Bb0" "F1" "C2" "G2" "D3" "A3"))
    ("12-String Dual Bass Reciprocal"         ("F4" "C4" "G3" "D3" "A2" "E2")      ("B0" "F#1" "C#2" "G#2" "D#3" "A#3"))
    ("12-String Mirrored 4ths"               ("C4" "G3" "D3" "A2" "E2" "B1")      ("E1" "A1" "D2" "G2" "C3" "F3"))))

%% Build the tuning structs from the source data, used to define the \stick...
%% variables below.
#(define stk-tunings
   (map (lambda (e) (apply make-stk-tuning e)) stk-tuning-data))

%% Expose every standard tuning as a LilyPond VARIABLE, so it can be used without
%% quotes:  \stickTwelveStringClassic -> its tuning struct.  A \-identifier is
%% LETTERS ONLY, so the variable name is the tuning name with digit runs spelled
%% out (12 -> Twelve, 10 -> Ten, 4 -> Four), spaces/hyphens dropped, "stick"
%% prefixed:  "12-String Classic" -> \stickTwelveStringClassic.
#(define (stk-alpha-name s)                  ; -> legal \-id: spell digit runs,
   (define (num->word n)                     ; keep letters, drop spaces/hyphens
     (case n ((4) "Four") ((10) "Ten") ((12) "Twelve") (else (number->string n))))
   (let ((len (string-length s)) (out '()))
     (let loop ((i 0))
       (if (>= i len)
           (apply string-append (reverse out))
           (let ((c (string-ref s i)))
             (cond ((char-numeric? c)
                    (let dl ((j i) (acc 0))
                      (if (and (< j len) (char-numeric? (string-ref s j)))
                          (dl (+ j 1) (+ (* acc 10) (- (char->integer (string-ref s j)) 48)))
                          (begin (set! out (cons (num->word acc) out)) (loop j)))))
                   ((char-alphabetic? c)
                    (set! out (cons (string c) out)) (loop (+ i 1)))
                   (else (loop (+ i 1)))))))))
#(for-each
  (lambda (t)
    (ly:parser-define! (string->symbol (string-append "stick" (stk-alpha-name (stk-tuning-name t))))
                       t))
  stk-tunings)

%% Build your OWN tuning struct and use it exactly like the built-in \stick...
%% variables.  Give it a NAME and two CHORDS of open-string pitches -- melody then
%% bass, each written top line -> bottom (the first pitch is the top staff line):
%%   myStick = \makeStickTuning "My Stick" <d' a e b, fis, cis,> <c,, g,, d, a, e b>
%%   \with { stickTuning = \myStick }                      %% on a staff or group
%%   \header { instrument = \stickTuningName #myStick }    %% pull its name
%%   #(stk-tuning-melody myStick)                          %% or any field, in Scheme
makeStickTuning =
#(define-scheme-function (name melody bass) (string? ly:music? ly:music?)
   (make-stk-tuning name (stk-chord->spn melody) (stk-chord->spn bass)))

%% One side's open-string pitch list (top -> bottom) from a tuning:
%%   a \stick... / \makeStickTuning struct -> that side of the struct
%%   an inline '((mel)(bass)) pair         -> that side
%%   a flat list of SPN strings            -> used as-is (a lone staff's own side)
#(define (stk-side-pitches tuning up)
   (cond ((stk-tuning? tuning)
          (if up (stk-tuning-melody tuning) (stk-tuning-bass tuning)))
         ((and (pair? tuning) (list? (car tuning)))     ; inline ((mel) (bass)) pair
          (if up (car tuning) (cadr tuning)))
         ((list? tuning) tuning)                        ; a lone staff's own side list
         (else (ly:error "stafftab: bad tuning ~s" tuning))))

%% NAME of a tuning as a plain string, for titles / headers / etc.  A \stick... or
%% \makeStickTuning struct yields its stored name; a bare string passes through;
%% anything else -> "custom".
#(define (stk-name-of t)
   (cond ((stk-tuning? t) (stk-tuning-name t))
         ((string? t) t)
         (else "custom")))

%% \stickTuningName <tuning> -> that tuning's name as markup, so it drops straight
%% into a \header / instrumentName field.  Pass the scheme value WITH # (not \) --
%% a \stick... variable or \makeStickTuning struct:
%%   instrumentName = \markup { "Chapman Stick in " \stickTuningName #myStick }
#(define-markup-command (stickTuningName layout props tuning) (scheme?)
   (interpret-markup layout props (stk-name-of tuning)))

%% \with side markers for a GENERIC ChapmanStaff -- they set stickSide, which the
%% staff reads (with its `stickTuning`) to configure the lines / labels / fret
%% side at run time.  Prefer ChapmanStickMelodyStaff / ChapmanStickBassStaff,
%% which bake the side in; reach for these only on a plain ChapmanStaff:
%%   \new ChapmanStaff \with { stickTuning = \stickTwelveStringClassic \stickMelody }
%%     \melodyMusic
stickMelody = \with { stickSide = #'up }
stickBass   = \with { stickSide = #'down }

%% Spell a fret out EXPLICITLY as a lightweight POST-EVENT, alongside \1..\6 and
%% -0..-4:  c'8\fr 7   (this wins over the derived value; needs no string).
%% Accepts a fret NUMBER or the open-position marker X (\fr X, any case; \fr 0
%% works too) -- X is stored as fret 0, so both the derivation and the "X" label
%% follow automatically.  It rides in as a hidden fingering carrying stk-fret,
%% which Stk_input_engraver routes onto the notehead.  Works in chords per note
%% too:  <c\fr 5 e\fr 7>.
#(define (stk-fret-arg? x)              ; a fret number, or X / "X" / 'X (any case)
   (or (index? x)
       (and (or (string? x) (symbol? x))
            (string-ci=? (if (symbol? x) (symbol->string x) x) "X"))))
fr =
#(define-event-function (n) (stk-fret-arg?)
   (let ((fret (if (index? n) n 0)))    ; X -> fret 0
     #{ -\tweak stk-fret #fret #(make-music 'FingeringEvent 'digit fret) #}))

%% Apply a STRING to a whole passage instead of note-by-note:
%%   \onString 6 { a b c d }      -- all four on string 6
%% Adds \<n> to every note that doesn't already carry a string, so notes with
%% their own \1..\6 keep it.  Works on chords too (each bare note gets it).
onString =
#(define-music-function (n music) (index? ly:music?)
   (music-map
    (lambda (m)
      (when (and (music-is-of-type? m 'note-event)
                 (not (any (lambda (a) (number? (ly:music-property a 'string-number)))
                           (ly:music-property m 'articulations '()))))
        (ly:music-set-property! m 'articulations
          (cons (make-music 'StringNumberEvent 'string-number n)
                (ly:music-property m 'articulations '()))))
      m)
    (ly:music-deep-copy music)))
