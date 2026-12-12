# CoreText: the deleted glyph, the baseline offset and the underline in the draw and metrics entry points on iOS 6

On iOS 6.1.3 a run whose font deleted a glyph through its `morx` table keeps the glyph 0xFFFF in its glyph array and CoreText
draws it. libCGFreetype cannot load it and logs two `<Error>` lines for every drawing of the run. The backports draw the live
glyphs of the run only, in all three draw entry points, and move a run by its `NSBaselineOffset` in the same three and in the five
metrics entry points, which the system's CoreText of that release ignores. A line that cannot go to the system whole draws its own
underline, by the rules the system's `CTLineDraw` follows on the device (see [Underline](#underline)).

## The fault

AAT's `morx` has a delete action: a glyph a ligature or a substitution consumed is replaced by the deleted-glyph marker 0xFFFF.
The AppleColorEmoji font uses it for a variation selector after a text-default emoji and for the tail of a sequence. CoreText of
iOS 6.1.3 leaves the marker in `CTRunGetGlyphs`, and `CTRunDraw` passes it on to libCGFreetype, which asks FreeType for a glyph
index past the font's glyph count. FreeType answers `FT_Err_Invalid_Argument` (6), and libCGFreetype logs

    AppleColorEmoji: FT_Load_Glyph failed: error 6.

twice per drawing (two `asl` lines, 108 bytes each on stderr). The runs that hit this on iOS 6.1.3:

- `Hi ` followed by U+2764 U+FE0F, in AppleColorEmoji: two lines per drawing.
- `1` followed by U+FE0F U+20E3 (keycap), in AppleColorEmoji: one line per drawing.
- U+1F3F3 U+FE0F U+200D U+1F308 (rainbow flag), in AppleColorEmoji: one line per drawing.

The marker has no ink and no advance: leaving it out of the drawing changes no pixel.

## What the backports do

`frameworks/Backports/src/CoreText/CTDrawBaselineOffset7.m` defines `CTRunDraw`, `CTLineDraw`, `CTFrameDraw`, `CTLineGetTypographicBounds`,
`CTLineGetBoundsWithOptions`, `CTLineGetImageBounds`, `CTFrameGetLineOrigins` and `CTFramesetterSuggestFrameSizeWithConstraints` in
front of the system's. The eight are listed in `toolchain/modules/apple/flat_classes.lua`, so the application's references bind to the
library. Each one asks what it is to draw or measure and calls the system's function unchanged when nothing is to be changed:

- **A baseline offset.** `NSBaselineOffset` is a run attribute that CoreText of iOS 6 does not read. `revenant_needs_model()` probes
  it once: a line with the attribute and a line without it are drawn by the system's `CTLineDraw` and the ink of the two is compared.
  The run is drawn with the text position moved by `(0, offset)` taken through the text matrix, so a flipped context lowers the text
  position and the run still rises on the screen. The position is put back afterwards.
- **The offset seen.** Every line, typesetter and framesetter of an application is made by one of the four creation functions that
  `frameworks/Backports/src/CoreText/CTEmojiClusters6.m` shadows (`CTLineCreateWithAttributedString`,
  `CTTypesetterCreateWithAttributedString`, `CTTypesetterCreateWithAttributedStringAndOptions`,
  `CTFramesetterCreateWithAttributedString`). Each one first calls `revenant_note_baseline_offset` (hidden, in
  `frameworks/Backports/src/CoreText/revenant_baseline_offset_seen.h`), which looks through the attributed string, run by run
  (`CFAttributedStringGetAttributes` and one dictionary lookup per run), for an `NSBaselineOffset` that is not 0. It sets a
  process-wide flag when it finds one. The flag is published with a release store and read with an acquire load
  (`__atomic_store_n`, `__atomic_load_n`; the scan's early-out reads it relaxed), so a line made with an offset on a worker thread is
  drawn by the model on the main thread. `frameworks/Backports/tests/baseline_offset/coretext_publication.m` checks that publication
  across two queues; the ordering is the code's, by the atomics.
  Until the flag is set, no line of the process has an offset: the five metrics entry points are one call of the system's, and the
  three draw entry points skip the lookup of the offset in the attributes of every run (`revenant_may_offset()`). Once it is set, every
  entry point looks at the runs of its line or frame, and a line or a frame without an offset still goes to the system whole. The
  scan cannot be avoided: Telegram sets `.baselineOffset` at many sites (the stars of the service messages, the sub- and superscripts
  of the instant pages, the input panels, alerts, list headers), through `NSMutableAttributedString` methods that the backports do not wrap.
- **A deleted glyph** (`frameworks/Backports/src/CoreText/revenant_deleted_glyphs.h`, only before iOS 7). The glyphs of the range are read,
  and the system's `CTRunDraw` draws each stretch of live glyphs by its own call with the range of the stretch, never an empty one. A range
  without the marker goes to the system as one unchanged call. The glyphs keep their positions, since `CTRunDraw` places glyph *i* at the text
  position plus its position in the run and does not advance the text position, so every stretch falls where the whole run would have drawn
  it. The shift of the offset is made once around all the stretches of a run.
- **An underline.** The system's `CTLineDraw` draws what `CTRunDraw` does not: the underline of `kCTUnderlineStyleAttributeName` and of
  `NSUnderline`. A line that is drawn run by run (it has an offset or the marker) gets its underline drawn by the backports.

The entry points differ in how they reach the runs:

- `CTRunDraw` reads the glyphs of the range it is given (a length of 0 means to the end of the run, as in CoreText) and, once an offset
  was seen, the offset of the run.
- `CTLineDraw` goes to the system's when no run of the line has an offset or the marker. Else it draws every run as above, at the text
  position the caller set, and then the underlines of the line. A line with the marker and an underline is drawn like any other line with
  the marker: every run through the stretches, then the underline by the backports. The system is not called a second time for the underline,
  so a colour emoji is painted once and the log lines stay gone.
- `CTFrameDraw` goes to the system's when no line of the frame has an offset or the marker. Else it sets the text position of every line to
  the line's origin plus the origin of the frame's path box and draws the line as `CTLineDraw` does. The origins are the system's
  (`CTFrameGetLineOrigins`), or, when a line has an offset, the origins of the model that moves the lines to make room for the raised or
  lowered run. The model is checked against native CoreText on macOS by `frameworks/Backports/tests/baseline_offset_oracle_test.lua`
  (line, run, frame, metrics, origins, suggested size).
- The five metrics entry points are the system's own answer unless an offset was seen and the line (or frame) has a run with one.
  `CTLineGetTypographicBounds` then returns the system's width and the ascent and descent of the model (the largest of each run's ascent
  plus its offset, and descent minus its offset). `CTLineGetImageBounds` and `CTLineGetBoundsWithOptions` (with
  `kCTLineBoundsUseGlyphPathBounds`) return the union of the runs' ink moved by their offsets. `CTFrameGetLineOrigins` returns the origins of
  the model. `CTFramesetterSuggestFrameSizeWithConstraints` returns the system's width and the height of a frame it makes of the same
  framesetter, constraints and attributes when the offset was seen (a second layout, so it costs about twice the system's; before that it is
  one system call).

Every release from iOS 7 on is untouched: the marker is looked for only before iOS 7 (`NSFoundationVersionNumber`), and the offset only where
the probe finds that the system ignores it.

The logic of the stretches and of the shift is `frameworks/Backports/src/CoreText/revenant_deleted_glyphs.h`, and the geometry of the underline
is `frameworks/Backports/src/CoreText/revenant_underline.h`. Both are static inline and are tested on the host without the library.

## Underline

On iOS 6.1.3 the system's `CTLineDraw` draws the bar as follows; the backports reproduce it:

- the font's underline position and thickness the API reports are synthetic (`CTFontGetUnderlinePosition` is `-size/8`,
  `CTFontGetUnderlineThickness` is `0.05 * size`). The bar the system draws is their rounding: a single bar is `max(1, ceil(thickness))` thick,
  centred on `round(position)` below the baseline, `ceil(width)` wide, starting at the run's position, and drawn in the underline colour
  (`kCTUnderlineColorAttributeName`, `NSUnderlineColor`, else the foreground colour, else black);
- a double underline (style value 9) is two bars, each `each = round(0.75 * thickness * 64) / 64` thick, `2k` rows apart with
  `k = max(1, ceil(each - 0.5))`. So the bars are 2 rows apart up to a 40 pt font (`each` up to 1.5), 4 from 44 to 66 pt, 6 from 70 to 90 pt
  and 8 at 100 and 120 pt. The pair is centred on `position - each / 2`, snapped to the grid a bar of `k` rows sits on (the nearest whole
  pixel when `k` is even, the nearest half pixel when `k` is odd), the upper bar `k` above the middle and the lower `k` below;
- a dotted, dashed, dash-dot and dash-dot-dot underline (style values `0x0100`, `0x0200`, `0x0300`, `0x0400`, single, thick and double) is the
  same bar cut by a pattern in units `u`: the single bar's thickness (the thick bar's half, the double's `0.75 * thickness`, not the rounded
  `each`), as dot `[3u 3u]`, dash `[10u 3u]`, dash-dot `[10u 3u 3u 3u]` and dash-dot-dot `[10u 3u 3u 3u 3u 3u]` (on, off, on, ...). The lengths
  are in the context's user space, not scaled by the text matrix. The pattern starts at the bar's own start (the underlined stretch of a line,
  not the line) at the coordinate `phase = scale * (floor(ty) + centre)`, where `centre` is the bar's centre below the baseline (`round(position)`;
  for a double underline the middle of the pair), `ty` is the text position's y, and `scale` is the context's scale (1 on a standard screen, 2 on a
  retina screen). The two bars of a double underline carry the same phase. The phase is the same in a flipped context and for a text position
  moved by half a pixel (`floor`), and a text matrix that scales by 1.25 changes neither the lengths nor the phase. The backports draw it with
  `CGContextSetLineDash` on the bar's centre line, with butt caps;
- consecutive runs with the same style, colour and offset are one underline, from the first run's position to the end of the last one. At the
  end of the line the trailing whitespace is not underlined;
- a raised or lowered run takes its underline with it, and a raised run's underline stops at the baseline (the centre is `min(centre + offset, 0)`),
  as the host's native CoreText does;
- the bar is in the text matrix's space: its position moves with the text matrix's translation and, when the text matrix is not the identity, a
  text position whose `ty` is fractional snaps the bar by `floor(ty) - ty` through the matrix. The thickness is not scaled by the text matrix's
  scale (a bar is one pixel across under a matrix that scales by 1.25 and rotates), the centre offset is. The context's own scale (retina) scales both;
- `NSStrikethrough` is drawn by neither CoreText of 6.1.3 nor the backports (UIKit draws it).

## Why they are plain definitions

`BACKPORT_IMPL(name)` marks an implementation that the generated forwarder of the symbol reaches only when the system lacks the function
(`frameworks/Backports/src/revenant_impl.h`). It makes the forwarder a strong definition of its own, so a second definition of the same name is
a duplicate symbol. The three draw functions and the five metrics functions are therefore plain definitions: a strong definition in the library
shadows the weak forwarder. On 6.1.3 the system has these functions, so a `BACKPORT_IMPL` would never run the baseline-offset model. The same
rule holds for `CTFontCascade6.m`'s `CTFontCreateWithName` ([font cascade](FontFallbackCascade.md)). The linked `libCoreTextBackports.dylib`
(armv7) defines each of the eight once.

## Not covered

- The underline of a raised or lowered run has no oracle for a pattern or a double bar: the system draws no offset on 6.1.3. The backports move the
  bars as a whole (a raised run's bar stops with its centre on the baseline) and take the phase from the bar where it is drawn.
- A double underline of a font under 14 pt is drawn as the one of 14 pt. No test covers a double underline below 12 pt, or a double pattern.
- A pattern under a text matrix that rotates is checked only for the cases of the `draw` item, whose geometry equals the system's. The rotated
  pixels differ by one level of alpha in a row of some of them. Under other context scales than 1, 1.5, 2 and 3 the phase follows the same
  formula, and no test covers those scales.
- The system's rasterisation of a bar that covers a pixel partly differs from the backports' by one level of alpha at some fractional text
  positions, by two in the rows of a double underline, and by up to 12 at its edges under a rotated and scaled text matrix. The bars' geometry
  (position, thickness, width, colour) is equal, and the pixels are equal to the byte at whole positions.
- A line whose runs differ in offset is underlined run group by run group. The underline of a raised run that the system would draw lower than the
  baseline stops at the baseline.
- Text that UIKit draws itself (`UILabel`, `drawInRect:`) calls CoreText inside the system and is not reached.
- The attribute scan costs a fixed amount per line made while no offset has been seen, and a cheaper test (the string's length, its class, or
  the first run only) cannot tell a string that holds a raised run, which may be any run. Lowering the cost further needs a hook where
  `NSBaselineOffset` is written, which the backports do not have.

## Tests

`frameworks/Backports/tests/CoreText/` and `frameworks/Backports/tests/device_probe/` hold the probes. The draw probe links `CTFontCascade6.m`,
`CTDrawBaselineOffset7.m` and `CTEmojiClusters6.m` and draws the same lines through the system's functions (taken with `dlsym`) and through the
linked ones, as Telegram's `TextNode` does (a text position per line, `CTRunDraw` per run), through `CTLineDraw` and `CTFrameDraw`, and through a loop
over the live runs. It covers texts with and without underline, colour, double underline, the four patterns, two fonts in one
line, sizes 17 to 60, offsets, the marker, two stretches in one line and wrapped frames, in line, runs, live-run and frame mode, under an identity,
a flipped (CTM and text matrix) and a rotated and scaled text matrix, and at whole and fractional text positions. After every drawing a plain line
is drawn by the system's `CTLineDraw` into the same bitmap, so a fill colour or a text matrix that the drawing leaked changes the hash.

On iOS 6.1.3 the probe gives these results, compared with the system's functions:

- text position and text matrix after the drawing equal the system's in all configurations except wrapped frames with a raised run. stderr is
  empty with the backports; the system writes its log lines for every configuration that holds the marker. The bitmap equals the system's, to the
  byte, in most configurations;
- the underline layer (the drawing minus the same line drawn without underline) equals the system's in most configurations. The rest differ by the
  residue above: one level of alpha at partly covered pixels, two levels in the rows of a double bar, and up to 12 levels at the edges of a double
  bar under the rotated matrix;
- the patterned underlines (dot, dash, dash-dot, dash-dot-dot, thick and red variants, two fonts in a line, a large font, in line and live-run
  mode, under all three matrices): a single pattern's layer is equal to the byte in almost every case. A double pattern's layer differs by one or
  two levels in the same rows as the solid double bar;
- the system's own `CTRunDraw` loop over the runs of an underlined line draws no underline, so a line that is drawn run by run needs the backports'
  own underline. Drawing the runs of a line with the marker and then calling the system's `CTLineDraw` with the text invisible paints the colour
  emoji twice and writes the log lines, so that route is not used;
- with an offset, the system draws the plain text, as `NSBaselineOffset` is not read. The backports draw the run moved, and the bitmap equals the
  system's drawing of the same line without the attribute, with the text position moved by the offset through the text matrix, in most of the
  configurations that compare it. The others are lines with an underline at a fractional position under the rotated matrices;
- the host oracle (`frameworks/Backports/tests/baseline_offset_oracle_test.lua`, native CoreText of macOS): an underline of a run lowered by 8, 4, 2
  and raised by 2 moves exactly as the native one does; for a run raised by 6 the backports' bar differs from the native one by a fraction of a row;
- the metrics. With no offset seen, `CTLineGetBoundsWithOptions`, `CTLineGetImageBounds` and `CTFramesetterSuggestFrameSizeWithConstraints` cost what
  the system's do. `CTLineGetTypographicBounds` and `CTFrameGetLineOrigins` add one call and a flag test. Once an offset has been seen, a line or
  frame with a raised run is answered from the model, which costs more than the system's call. `CTFramesetterSuggestFrameSizeWithConstraints` then
  lays out a second time, and costs about twice the system's. A line without an offset still costs one system call and a lookup in the attributes of
  each of its runs;
- creation: the attribute scan adds a small fixed cost to each line, typesetter and framesetter creation. Once an offset has been seen the scan is
  skipped. The cluster check of [EmojiClusters](EmojiClusters.md) adds its own cost;
- a line with the marker draws faster than the system's, because the drawing no longer writes the log lines.

Tests: `frameworks/Backports/tests/CoreText/deleted_glyphs_test.m` (host) checks the stretches of a glyph array, the shift of the text position
through an identity, a flipped and a scaled text matrix, and the stretches drawn at the shifted position with the position put back. Its
`--negative` mode draws every glyph in one piece and ignores the offset. `frameworks/Backports/tests/CoreText/underline_test.m` (host) checks the bars
of a single, thick, double, coloured, raised and lowered underline against the values listed above, the placement through an identity, a flipped and a
rotated text matrix, a line with the marker whose underline is drawn once, a line of mixed offsets keeping its underline, and the pattern tables of the
device (dotted, dashed, dash-dot and dash-dot-dot under the context scales 1, 1.5, 2 and 3, flipped, under a text matrix of 1.25, and the rows of a
double bar at 17 to 120 pt). Its `--negative` mode fills the unrounded solid bars and fails on them. `frameworks/Backports/tests/baseline_offset_oracle_test.lua`
compares the model with the native CoreText of the host: a line, its runs and a frame with an offset, the layout, the bounds, and the underline of a plain,
a lowered and a raised line.
