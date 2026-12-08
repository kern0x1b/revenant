# Features, and the Settings pane

The engine under Mobile Safari is the WebKit built from `main` by this port, not the system's
WebKit 536. Each gap of the system is answered here. The features are listed below, with the
Settings pane.

## What works

- **Current WebKit**, built from source for armv7 with a 6.0 deployment target.
- **Mobile Safari on the new engine.** A MobileSubstrate tweak starts Safari with the engine
  underneath it. The user agent reports `AppleWebKit/605`. UIKit's gestures, scrolling and text
  selection are used unchanged.
- **JavaScript with a JIT.** The LLInt, the baseline JIT, the DFG and Yarr run on the device. The
  ARMv7 JIT is carried by the port; see [armv7-jit.md](../../explanation/webkit/armv7-jit.md).
- **TLS 1.2 and 1.3.** The system's TLS cannot complete a handshake with current servers. The port
  answers the system's TLS calls with OpenSSL. Certificates are still checked by the system as a real
  `SecTrustRef`; see [network.md](../../explanation/webkit/network.md).
- **Web Crypto** through WebKit's OpenSSL backend; see [How the features are carried](#how-the-features-are-carried).
- **WebAssembly**, through a bundled interpreter, since JSC's WebAssembly is 64-bit only. Also
  **Web Notifications**, **getUserMedia** (camera and microphone), and `<video>` MediaStream preview.
- **WebGL 1.0.** `canvas.getContext("webgl")` returns a context. Shaders compile and the GPU draws.
  WebGL 2.0 needs OpenGL ES 3.0, and the GPU is an ES 2.0 part; see
  [WebGL](../../explanation/webkit/webgl.md).
- **Web fonts and form controls.** `@font-face` loads web fonts, and form controls are painted in
  their own colours.
- **Scrolling inside a page.** Overflow blocks and frames scroll with the finger; see
  [How the features are carried](#how-the-features-are-carried).
- **Image formats.** WebP is decoded by WebKit's own decoder, since this ImageIO cannot decode it.
- **Colour.** Gradients interpolate premultiplied. Every blend mode, including the four non-separable
  ones, is reached through CoreGraphics. SVG filters interpolate in linear light. The graphics library
  matches colour spaces by primaries and ignores transfer functions, so the engine performs those
  conversions itself.
- **Joined emoji** are drawn as one glyph each (an astronaut, a family, a skin tone). Which glyphs the
  device can draw depends on the font installed on it.
- **A native Settings pane** (`RevWebKit`), described below.

The numeric device suite, `frameworks/WebKit/tests/device/run.lua`, checks these on the device by
reading pixels and glyph widths. `frameworks/WebKit/tests/device/sweep.lua` loads real sites and
reports whether each one loaded, painted, and what it cost in memory. Both are described in
[the device suite](device-suite.md).

## How the features are carried

- **`navigator.share`** hands a title, a text and a URL to the system share sheet. The promise
  resolves when an activity runs, and rejects with `AbortError` when the sheet is cancelled. The sheet
  is presented on the main thread, and the answer returns on the web thread.
- **Clipboard.** `navigator.clipboard.writeText` writes an item dictionary through
  `-[UIPasteboard setItems:]`, with the types mapped to uniform type identifiers, so the copy is
  visible to the rest of the phone. Reading rejects with `NotAllowedError`, as the specification asks
  without a paste gesture.
- **`canPlayType()`** answers from AVFoundation's MIME types (`AVAssetMIMETypeCache`).
- **Fonts.** `@font-face` loads through a data provider (`CGFontCreateWithDataProvider`), because the
  private CoreText parser that WebKit uses is not in iOS 6. The system parser does not read WOFF, so
  WebKit's own converter is compiled in for WOFF. WOFF2 uses the library built for armv7. Font features
  are translated to the numeric AAT pairs. A font with only OpenType tables does not get
  `font-variant-caps` small capitals, because this CoreText does not translate an AAT selector into a
  GSUB feature.
- **Favicons** are the page's own declared icons, so a start page does not send the hosts a user
  bookmarks to a third party.
- **Scrolling inside a page.** The embedder wraps each promoted layer in a `UIWebOverflowScrollView`,
  and frames are keyed by the element that owns them.
- **Web Crypto** performs ECDSA, ECDH, RSA-OAEP, RSASSA-PKCS1, PBKDF2, AES-GCM, AES-CBC, AES-CFB,
  AES-CTR, HMAC, HKDF and AES key wrapping, through WebKit's own OpenSSL backend. Upstream routes these
  through CryptoKit, which has no armv7 target.
- **Console.** The Settings pane's Diagnostics switch sends what a page logs, uncaught errors
  included, to `/tmp/rev-safari-stderr.log` with the file and line.
- **`requestIdleCallback`** is enabled.
- **User agent.** The `Version` token is `18.7` (`Version/18.7 Mobile/15E148 Safari/604.1`), beside
  `AppleWebKit/605`. The token is set in `packages/w/webkit/patches/0021-Serve-Mobile-Safari-as-its-embedder-on-iOS-6.patch`.

## The Settings pane

Installed as **`RevWebKit`** in the system Settings app, as a PreferenceBundle. It writes the
`space.kern0x1b.rev` preferences domain that the engine reads:

- **Bookmarks start page.** A blank tab shows your Safari bookmarks as tiles. Turning it off collapses
  the rest.
- **Custom Home URL.** Opens a fixed page on every new tab. A URL with no scheme is opened over `https`.
- **Per-App Injection.** A list of installed apps. The engine is injected only into the ones turned on
  (Safari by default). Injecting the engine into another app is experimental, and turning it off
  takes effect after a respring.
- **Respring.** Restarts SpringBoard from the pane.

<p align="center">
  <img src="screenshots/settings-revwebkit.png" alt="The RevWebKit settings pane" width="45%">
</p>
