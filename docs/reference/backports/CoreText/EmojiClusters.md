# CoreText: emoji clusters typeset whole on iOS 6

CoreText of iOS 6.1.3 cuts a text into runs by the coverage of the primary font, so an emoji sequence is split at its joiner and
its variation selectors and the ligatures of the emoji font never see it. The backports put AppleColorEmoji over each emoji
cluster before CoreText lays the text out, as CoreText of iOS 9 and later and WebKit do by segmenting into extended grapheme
clusters.

## The fault

AppleColorEmoji's `morx` table ligates a ZWJ sequence, a base with a skin tone, a flag and a keycap into one glyph, but only when
the whole cluster is typeset by that font. The run cutter of iOS 6.1.3 gives U+200D to HelveticaNeue and U+2642 to
HiraKakuProN-W3, so the cluster is several runs of several fonts. On iOS 6.1.3, with the system's CoreText the test clusters come out as:

- man U+200D woman U+200D girl: five runs, alternating AppleColorEmoji and HelveticaNeue; with the backports, one AppleColorEmoji run.
- man, light skin tone, U+200D, laptop: three runs; with the backports, one AppleColorEmoji run.
- blond man, skin tone, U+200D, U+2642, U+FE0F: three runs, the last in HiraKakuProN-W3; with the backports, one AppleColorEmoji run that holds the deleted-glyph marker.
- white flag, U+FE0F, U+200D, rainbow: four runs, one of them the deleted-glyph marker; with the backports, one AppleColorEmoji run that holds the marker.
- England's flag (a tag sequence): the system draws the LastResort "no glyph" box; with the backports, one AppleColorEmoji run.

The deleted-glyph marker is the one `CTRunDraw` leaves out (see [DeletedGlyphs](DeletedGlyphs.md)). A cluster that the system already typeset whole
(a flag of two regional indicators, a thumb with a tone, a keycap) is unchanged.

## The segmentation

`frameworks/Backports/src/CoreText/revenant_emoji_clusters.h` (static inline, tested on the host without the library) reads UTF-16 and reports the clusters the
emoji font must typeset whole, by the rules of UAX #29 (GB9, GB9a, GB11, GB12, GB13) and no list of sequences:

    cluster = pictographic Extend* (ZWJ pictographic Extend*)*  |  regional regional  |  keycap-base VS16? U+20E3
    Extend  = VS15, VS16, an emoji modifier (U+1F3FB..1F3FF), U+20E3, a tag (U+E0020..E007F)

- **Pictographic** is a code point that AppleColorEmoji's own cmap covers (`CTFontGetGlyphsForCharacters`) and that is not a
  letter or a mark of any script (`kCFCharacterSetLetter`; the Unicode tables of iOS 6 do not know the emoji of later versions,
  so a property test would miss them, and the font's cmap knows exactly what the installed font can draw). It is looked up next
  to a joiner, a mark or a regional indicator only. The joiner, the marks and the regional indicators are covered by the font too
  and are not taken for pictographics.
- A cluster is reported when the emoji font has something to do with it: a ZWJ that joins a pictographic, VS16, a modifier, a tag,
  the keycap mark or a pair of regional indicators (three regional indicators are a flag and a lone indicator). A lone pictographic, or one with VS15
  (text style), is left to the cascade. A joiner in Arabic or Indic text, a joiner followed by a letter, a dangling joiner,
  a digit without the keycap mark and a lone `©` are not clusters.

## What the backports do

`frameworks/Backports/src/CoreText/CTEmojiClusters6.m` defines `CTTypesetterCreateWithAttributedString`, `…AndOptions`, `CTLineCreateWithAttributedString` and
`CTFramesetterCreateWithAttributedString` in front of the system's. Each one:

1. takes the UTF-16 of the string (the string's own buffer, else a copy), and hands the attributed string to the system as it is
   when no code unit could belong to a cluster (U+200D, U+FE0F, U+20E3 or the surrogates D83C and DB40: every Latin, Cyrillic,
   Arabic and CJK text without emoji marks, and every eight-bit ASCII string, stops here);
2. else finds the clusters and, for each, sets `kCTFontAttributeName` over its range to AppleColorEmoji at the size of the font that
   was there (a `CTFont`; a UIKit font of iOS 6 through `pointSize`, which the device runs above did not exercise, since the tool has only `CTFont`s; 12 when there is none) in a mutable copy of the attributed
   string. The caller's string, the characters and their indices are not changed: only the font attribute of the cluster's range;
3. gives the copy to the system.

The emoji font is made once per size, when the first code point needs it. Making it maps the font file, which a text of Arabic letters with a
joiner must not pay for. Every release from iOS 7 on is untouched.

## Tests

The device comparison tool that links the library's CoreText sources is not in the repository. It runs the same lines through the system's
functions and through the linked ones, as Telegram's `TextNode` draws (a text position per line, `CTRunDraw` per run), and compares FNV hashes of the
bitmaps on iOS 6.1.3. No test in the tree covers cluster bitmaps on a device.

- For the cluster cases (family, tone and profession, rainbow flag, blond man, keycap with and without VS16, tag flag, two regional indicators,
  thumb with a tone, a family inside Latin text, a family inside Cyrillic text), the bitmap of the backports equals, to the byte, the bitmap
  that the system's functions draw when AppleColorEmoji is set by hand on the cluster. The system's own bitmap differs from it in several of them.
- For the controls (Latin, Cyrillic, an Arabic joiner, a lone emoji, `(©)`, digits), the bitmap of the backports equals the system's, and the runs are the same.
- Making a line of Arabic letters with a joiner maps the same address space with the backports as with the system's function. Latin and Cyrillic
  map much less. A lone emoji or a family maps the emoji font.
- Plain text pays a small cost per line made: the UTF-16 scan for a cluster, and the attribute scan for a baseline offset (see
  [DeletedGlyphs](DeletedGlyphs.md)). Drawing a line with a cluster is faster than the system's, because the marker is drawn and no log is written.

## Not covered

- Text that UIKit lays out itself (`UILabel`, `UITextView`, `drawInRect:`) is laid out inside the system.
- A lone pictographic of the default text style (U+2764 without VS16) and a sequence of two emoji with no joiner are left to the
  cascade, which already chooses AppleColorEmoji for them.
- A string that a caller changes after making the typesetter is of course not re-clustered.

Tests: `frameworks/Backports/tests/CoreText/emoji_clusters_test.m` (host). A coverage predicate stands in for the font's
cmap and, like the font, covers the joiner, the selectors, the modifiers, the tags, the regional indicators and the keycap bases;
`--negative` is the unfixed answer, which finds nothing.
