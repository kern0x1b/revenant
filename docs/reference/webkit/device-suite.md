# Device checks

The checks run on the phone and report numbers and verdicts.

```sh
./xmakew l -P . frameworks/WebKit/tests/device/run.lua                # every page, verdict per check
./xmakew l -P . frameworks/WebKit/tests/device/run.lua --port 8898    # another port, if 8899 is busy
```

The runner serves these pages over plain HTTP and reads the verdicts from that server's request
log. A page that reports nothing is a failure. Each page gets a fresh browser, because a busy Safari
does not reliably open another URL.

| Page | What it checks |
| --- | --- |
| `text-and-emoji.html` | joined emoji compose into one glyph, skin tones compose, ICU's grapheme rules agree, the system font and `sans-serif` both answer `font-weight` |
| `gradients-and-blends.html` | a gradient fading to transparent keeps its hue; every blend mode, including the four non-separable ones, is drawn through a canvas |
| `image-draw-cost.html` | the time of several hundred cropped draws of one decoded image |
| `svg-image-filters.html` | a filter inside an SVG loaded through `<img>`: saturate in linear light, saturate in sRGB, and exactness checks |
| `web-platform.html` | the APIs a page reaches for, including WebAssembly running a module and WebGL drawing a triangle |
| `websocket.html` | a `ws://` and a `wss://` connection to the runner's own server fail cleanly instead of ending the browser |

Composition needs a font with the sequences. The font shipped on the device predates skin tone
modifiers and ZWJ sequences. `emoji-font-covers-these-sequences` states that dependency once: on a
device without a newer emoji font it fails, together with the three composition checks, and the page
says why. Grapheme rules and `font-weight` do not depend on the font.

Memory is not checked by a page. It is a property of a whole process, and `sweep.lua` reports it
(see [sweep.lua](#sweeplua)).

## Known limitation: blend modes on elements

`mix-blend-mode: hue | saturation | color | luminosity` on an element is drawn unblended. The
multiply mode on an element blends. The destination of the page is not a bitmap context, and this
CoreGraphics does not apply the non-separable modes to it. A fix would composite the group in
software: render it into an offscreen bitmap, read the backdrop back, blend, and write the result.
That costs a read-back for each blended element.

## SVG filters that read pixels

Filters that read and write pixels (`feColorMatrix` and the like) run in linear light. The engine
converts the source buffer itself, because on this port `linearRGB` and `sRGB` are the same
`CGColorSpace`, and CoreGraphics does not convert between them. The result is checked by
`svg-image-filters.html`.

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
./xmakew l -P . frameworks/WebKit/tests/device/gl-present.lua
```

The screenshot goes to `.cache/scratch/<task>/webkit-shots/gl-present.png`.

## conformance.lua

The Khronos WebGL conformance suite is not in the repository. Clone it:

```sh
git clone --depth 1 --filter=blob:none --sparse \
    https://github.com/KhronosGroup/WebGL.git webgl-conformance
cd webgl-conformance && git sparse-checkout set sdk/tests
```

Name the tests to run, and give the checkout's `sdk/tests` with `--suite` or `WEBGL_TESTS`:

```sh
./xmakew l -P . frameworks/WebKit/tests/device/conformance.lua --suite <checkout>/sdk/tests \
    conformance/rendering/culling.html
```

Each test writes its own PASS and FAIL lines into its page. `conformance-runner.html` loads the tests
one at a time in an iframe and reads those lines. A FAIL line states the expectation. The values that
were read are on the line after it, and the runner includes that line. The open conformance failures
are listed in [WebGL](../../explanation/webkit/webgl.md).

## gl-frame-rate.lua

`gl-frame-rate.lua` animates a canvas for four seconds at each of three sizes (64x64, 320x240,
320x480) and prints the frame rate. It exits non-zero if the last size does not report, which is what a
frozen web thread looks like.

```sh
./xmakew l -P . frameworks/WebKit/tests/device/gl-frame-rate.lua
```

## share-sheet.lua

`navigator.share` needs a secure context and a user gesture. The page is served through a reverse SSH
tunnel, so it loads from `http://localhost`, which is a secure context. `revtouch` taps the button, and
then taps Cancel on the sheet.

```sh
./xmakew l -P . frameworks/WebKit/tests/device/share-sheet.lua
```

The script prints what the page saw on load and after cancelling. It exits non-zero unless the promise
rejects with `AbortError`, which the specification requires when the sheet is dismissed. The screenshot
of the open sheet goes to `.cache/scratch/<task>/webkit-shots/share-sheet.png`.

## sweep.lua

`run.lua` checks the engine against values it can verify itself. Some failures show only on real sites,
such as an anti-bot challenge that needs an API the port does not have, which looks like a blank page.
`sweep.lua` loads real sites, one browser per site, and reports four things for each page:

```
./xmakew l -P . frameworks/WebKit/tests/device/sweep.lua https://example.org/   # the sites you name
./xmakew l -P . frameworks/WebKit/tests/device/sweep.lua                        # or a list in sweep-sites.txt, which is yours and gitignored
```

The script ships without a site list. The operator names the sites.

| Column | What it means |
| --- | --- |
| `ALIVE` | the browser survived the load, checked with `killall -0` |
| `CRASH` | how many times the crash handler fired during the load |
| `PAINTED` | how much of the page area the screenshot drew; `blank` under 1% |
| `DIRTY` | the process's dirty memory, which is what jetsam judges by |

Screenshots go to `.cache/scratch/<task>/webkit-shots/`.

**The device has few Unix tools.** It has `sed`, `grep`, `xargs`, `cat`, `ls`, `killall`, and the port's
own tools. It has no `ps`, `head`, `tail`, `wc`, `cut`, `awk` or `sort`. A pipeline through one of those
prints nothing, so trim the output on the host.
