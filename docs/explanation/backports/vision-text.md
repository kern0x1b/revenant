# Vision text recognition

`VNRecognizeTextRequest` is implemented in the Vision backport (`frameworks/Backports/src/Vision/VNTextRecognizer.mm`)
with Tesseract and Leptonica. The models are the `tessdata_fast` and `tessdata_best` models. Each difference from Apple's
Vision is a stand-in listed in `docs/reference/backports/crutches.md` (C26 to C36).

## Answers

The request reads the languages from `recognitionLanguages`, at the level from `recognitionLevel`, and the revision from
`revision`. The backport answers the identifiers of macOS Vision: revisions 1, 2 and 3 for the accurate level, and the six
fast-level languages for revision 3.

`supportedRecognitionLanguagesForTextRecognitionLevel:revision:error:` lists only the languages whose model is installed in
`/var/lib/revenant/tessdata/{fast,best}`. With no model installed the list is empty. A language that is not installed at
the requested level fails with an error. It does not fall back to another language.

Tesseract model for each identifier:

| Vision identifiers | Tesseract model | Note |
| --- | --- | --- |
| `en-US`, `fr-FR`, `it-IT`, `de-DE`, `es-ES`, `pt-BR` | `eng`, `fra`, `ita`, `deu`, `spa`, `por` | the six fast-level languages |
| `zh-Hans`, `yue-Hans` | `chi_sim` | `yue-Hans` is the closest model, not Cantonese |
| `zh-Hant`, `yue-Hant` | `chi_tra` | `yue-Hant` is the closest model, not Cantonese |
| `ar-SA`, `ars-SA` | `ara` | `ars-SA` is the closest model, not Najdi Arabic |
| `no-NO`, `nn-NO`, `nb-NO` | `nor` | one model serves the three |
| `vi-VT` | `vie` | `vi-VT` is Apple's identifier for Vietnamese |
| the other identifiers | the ISO 639-2 code | the mapping table in `VNTextRecognizer.mm` |

## Packaging

- The `tessdata` recipe (`packages/t/tessdata/xmake.lua`) takes a `languages` option: a list of Tesseract codes, or `all`.
  Its default is `eng,rus,ukr`. Each code is installed at the fast level where `tessdata_fast` has a model, and at the
  accurate level where `tessdata_best` has one. The Backports package requests `all` (`frameworks/Backports/xmake.lua`).
- The models are carried by the Backports package `org.revenant.backports`. `toolchain/modules/revenant/apple/vision_text.lua`
  lists them, and `backports_package` writes each one under `/var/lib/revenant/tessdata/{fast,best}`. The folder is under
  `/var`, not `/usr`. The package has no `Depends` or `Recommends` for the models.
- The FFmpeg decoder is a package of its own, `org.revenant.ffmpeg-hevc-<build>`, under
  `/private/var/revenant/lib/org.revenant.ffmpeg-hevc-<build>/`. The Backports package depends on it at its exact version.
- The model licence is `/usr/share/doc/org.revenant.backports/licenses/tessdata/LICENSE`.
- The fast level has no Russian or Ukrainian model. `ru-RU` and `uk-UA` are read at the accurate level.

## Differences from Apple's Vision

Each difference is checked by `frameworks/Backports/tests/Vision/text_test.mm` against macOS Vision, or follows from the
Tesseract output the backport reads.

- **Accuracy.** The accurate-level check requires an exact match. The fast-level check allows an edit distance of at most
  0.2 of the expected length (`FAST_TEXT_ERROR` in the test).
- **Box positions.** Tesseract's line and word boxes are compared with Vision's boxes in normalized coordinates, with a
  tolerance of 0.04 on each of origin and size (`TOLERANCE` in the test).
- **Word boxes.** Tesseract segments words; Vision reports characters. A token such as `10:30` is one word here. The word
  ranges are found in the line text in order, and a word whose text is not found is skipped.
- **Confidence.** The backport reports the mean of Tesseract's word confidences divided by 100. Vision reports 0.5 or 1.0.
- **Candidates.** `topCandidates:` returns one candidate per line.
- **Minimum text height.** `minimumTextHeight` is applied to the line boxes.
- **Correction.** `usesLanguageCorrection = NO` turns off Tesseract's dictionaries. This approximates Vision's behaviour.
- **Custom words.** `customWords` is written to a user-words file in `NSTemporaryDirectory()` and loaded by Tesseract.
- **Spacing in CJK text.** The backport drops the space that Tesseract puts between two Chinese, Japanese or Korean word
  units when both neighbours are ideographs or kana.
- **Line text.** The text of a line is Tesseract's own line text, so the spacing of Latin text is kept.
- **Region of interest.** The region is cropped into a buffer before recognition, and the boxes are shifted back by the
  region's origin.
- **Vertical text.** The `chi_sim_vert` and `jpn_vert` models are not packaged. Horizontal text is read.

## Output and noise

Leptonica is built without its image codecs, and Tesseract's TIFF probe is answered in the build
(`LEPT_TIFF_RESULT`, `LEPT_TIFF_COMPILE_SUCCESS` in `packages/t/tesseract/xmake.lua`). Leptonica and Tesseract print
diagnostics to stderr. They do not change a result.

## Limits

- The accurate level is slow on the A5. The cost is C36 in `docs/reference/backports/crutches.md`.
- Memory per call is released when the call returns: `RevenantVisionTextLines` drains its own autorelease pool.
- The engine is kept for the life of the process (C34). A raw pointer is deleted only when the language or the model
  changes.
