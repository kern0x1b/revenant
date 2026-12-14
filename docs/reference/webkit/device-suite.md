# Device checks

The checks run on the phone and report numbers and verdicts.

```sh
xmake l -P . frameworks/WebKit/tests/device/run.lua                # every page, verdict per check
xmake l -P . frameworks/WebKit/tests/device/run.lua --port 8898    # another port, if 8899 is busy
```

The runner serves these pages over plain HTTP and reads the verdicts from that server's request
log. A page that reports nothing is a failure. Safari is restarted once before the first page. Before each
page, a warm-up page checks that the tweak is in this Safari; if it is not, Safari is restarted, up to three times.

| Page | What it checks |
| --- | --- |
| `text-and-emoji.html` | joined emoji compose into one glyph, skin tones compose, ICU's grapheme rules agree, the system font and `sans-serif` both answer `font-weight` |
| `gradients-and-blends.html` | a gradient fading to transparent keeps its hue; every blend mode, including the four non-separable ones, is drawn through a canvas |
| `image-draw-cost.html` | the time of several hundred cropped draws of one decoded image |
| `web-platform.html` | the APIs a page reaches for, including WebAssembly running a module and WebGL drawing a triangle |
| `websocket.html` | a `ws://` and a `wss://` connection to the runner's own server fail cleanly instead of ending the browser |

Composition needs a font with the sequences. The font shipped on the device predates skin tone
modifiers and ZWJ sequences. `emoji-font-covers-these-sequences` states that dependency once: on a
device without a newer emoji font it fails, together with the three composition checks, and the page
says why. Grapheme rules and `font-weight` do not depend on the font.

Memory is not checked by a page. It is a property of a whole process, and no page reports it.

## Known limitation: blend modes on elements

`mix-blend-mode: hue | saturation | color | luminosity` on an element is drawn unblended. The
multiply mode on an element blends. The destination of the page is not a bitmap context, and this
CoreGraphics does not apply the non-separable modes to it. A fix would composite the group in
software: render it into an offscreen bitmap, read the backdrop back, blend, and write the result.
That costs a read-back for each blended element.

## SVG filters that read pixels

Filters that read and write pixels (`feColorMatrix` and the like) run in linear light. The engine
converts the source buffer itself, because on this port `linearRGB` and `sRGB` are the same
`CGColorSpace`, and CoreGraphics does not convert between them.

## web-platform.html

The checks cover the APIs that a modern page uses. A missing global, such as `window.WebAssembly`,
is a failing check, so a page that fails to start cannot pass.

- `wasm-runs-a-module` instantiates a two-parameter module and adds 40 and 2.
- `backdrop-filter-bar-is-opaque` checks the rule the port applies in place of a backdrop filter.
- `crypto-subtle` passes when the page is not a secure context. The specification exposes
  `crypto.subtle` only to secure contexts, and the runner serves the page over plain HTTP.

## gl-present.lua

Every WebGL check in `web-platform.html` reads the pixels back from the context. `gl-present.lua`
checks the canvas on the screen: it loads a canvas cleared to red and measures the share of the page
that is red. It exits non-zero when the answer is `absent`.

```sh
xmake l -P . frameworks/WebKit/tests/device/gl-present.lua
```

The screenshot goes to `build/scratch/webkit-shots/gl-present.png`.

## conformance.lua

The Khronos WebGL conformance suite is not in the repository. Clone it:

```sh
git clone --depth 1 --filter=blob:none --sparse \
    https://github.com/KhronosGroup/WebGL.git webgl-conformance
cd webgl-conformance && git sparse-checkout set sdk/tests
```

Name the tests to run, and give the checkout's `sdk/tests` with `--suite` or `WEBGL_TESTS`:

```sh
xmake l -P . frameworks/WebKit/tests/device/conformance.lua --suite <checkout>/sdk/tests \
    conformance/rendering/culling.html
```

Each test writes its own PASS and FAIL lines into its page. `conformance-runner.html` loads the tests
one at a time in an iframe and reads those lines. A FAIL line states the expectation. The values that
were read are on the line after it, and the runner includes that line. The open conformance failures
are listed in [WebGL](../../explanation/webkit/webgl.md).

## share-sheet.lua

`navigator.share` needs a secure context and a user gesture. The page is served through a reverse SSH
tunnel, so it loads from `http://localhost`, which is a secure context. `revtouch` taps the button, and
then taps Cancel on the sheet.

```sh
xmake l -P . frameworks/WebKit/tests/device/share-sheet.lua
```

The script prints what the page saw on load and after cancelling. It exits non-zero unless the promise
rejects with `AbortError`, which the specification requires when the sheet is dismissed. The screenshot
of the open sheet goes to `build/scratch/webkit-shots/share-sheet.png`.
