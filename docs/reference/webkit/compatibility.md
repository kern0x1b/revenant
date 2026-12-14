# The compatibility layer

The engine calls API that iOS 6.1.3 does not have. The shims that stand in for it are in
`frameworks/WebKit/src/compat/`, and the rule below governs all of them.

> **No stub may answer success while doing nothing.** Where the behaviour exists on this system,
> the real implementation is used instead of a bridge. Where it does not exist, the shim says so,
> in the log or by failing.

A shim that returns zero, `nil` or `noErr` hides the missing behaviour: the failure appears later,
somewhere else, with no log line.

## Files in `src/compat/`

| File | Stands in for |
| --- | --- |
| `ios6_compat.c` | libSystem, Security and CommonCrypto entry points added after iOS 6: the POSIX 2008 `*at` family, `mkostemp`, `CCRandomGenerateBytes`, newer mach clocks, `SecTrust*`, `_CFHostIsDomainTopLevel` |
| `ios6_coretext.c` | CoreText the engine lays text out through: CSS generic families, font fallback coverage, the shaping entry point |
| `ios6_coregraphics.c` | CoreGraphics drawing calls: per-corner radii, the squircle corner, conic gradients, an IOSurface image reference |
| `ios6_missing.c` | Functions with no equivalent. Each reports itself once and returns zero |
| `ios6_missing_classes.m` | Classes dyld binds at load time. They carry no behaviour; reaching one means a code path needs a guard |
| `ios6_missing_constants.c` | Constants: the system's value where it is known, and a distinctly named `CFString` where it is not |
| `ios6_palswift.m` | Objective-C replacements for PAL's Swift sources, because `swiftc` has no armv7 target |
| `ios6_media_stubs.cpp` | The AVFoundation media engine, which is not built for this port. `registerMediaEngine` does nothing, because there is no engine to register |
| `ios6_uicolor.m`, `ios6_uttype.m`, `ios6_avaudio.m` | Single methods added after this release |

`src/compat/stubs/` holds headers that close the gap between the iPhoneOS SDK the build compiles against and what WebKit expects:
declarations for constants and enum values from later releases, and SPI headers. A constant that the
SDK declares but iOS 6 does not export is defined in `ios6_missing_constants.c`, so that the image
binds it to itself and not weakly to NULL.

Rules of the layer:

- Definitions are static, not dynamic lookups, so that the linker resolves them locally instead of
  recording an import that dyld cannot satisfy.
- The archive is built from a named list of objects, not from a glob of `ios6_*.o`.
- `thread_local` is not used. A pthread-key stand-in serves values that fit in a pointer slot, and the
  key is created on first use.
- `VM_FLAGS_PERMANENT` is zero. Passing it makes `mach_vm_map` fail on this kernel.
- A constant is defined with the data type the header declares. A function stub for a data constant
  links, and then the address of the stub is read as the value.
- The CoreText fill-ins whose names exist in the system CoreText, such as `CTFontDescriptorCreateForUIType`
  and `CTFontShapeGlyphs`, are not exported from WebCore. Exported under a flat namespace, they replace
  the system functions for the whole process, and UIKit labels stop drawing.

## Answers that are deliberately empty

| Shim | Answer | Reason |
| --- | --- | --- |
| `CTFontCopyGlyphCoverageForFeature` | null | Small caps are synthesized |
| `CTFontDescriptorCreateWithTextStyle` | Helvetica, one size | This system has no text style scale |
| `CTFontGetSbixImageSizeForGlyphAndContentsScale` | 0 | Its only consumer needs a GPU process, which WebKit1 does not have |
| `CTFontShapeGlyphs` | horizontal metrics only | Complex text goes through `CTTypesetter`. The call site is kept, and bulk advances would overwrite the zero advances that the engine sets for zero-width glyphs |
| `+[LSAppLink openWithURL:...]` | "no app link" | No app-link resolver exists. The caller then opens the link in the browser |
| `+[WebView _allowCookies]`, `currentCFHTTPCookieStorage()` | `YES`, `0` | The real backing exists, and the cookie-accept policy is kept as it is |
| `-_touchEventRegions` | `nil` | UIKit does not deliver mouse or touch events when a region is reported |
| `RenderLayerCompositor::allowBackingStoreDetachingForFixedPosition` | `false` | Fixed layers move on every scroll frame, and the engine's estimate of their position comes from the last layout |
| `+drainLayerPool` | `{}` | `LayerPool::drain()` causes fixed-bar jitter, so the drain is not called |
| `_addVisitedLinksToPageGroup:` | `{}` | The bulk seed only. Visit recording and `:visited` styling use `_visitedURL:withTitle:` |
| DumpRenderTree, NPAPI, AppCache, remote inspector, `WebHTMLView`'s AppKit category, `finalize` | `{}` | The feature is absent from this WebKit, is Mac-only, or is GC-only |

## WebKitLegacy's compatibility API

`WebLegacyCompatibilityAPI.mm` implements the methods that the system's UIKit and Safari call on
`WebView` and `WebFrame`. Upstream left them as empty bodies, because the API is no longer used on the
Mac. They are routed through the exported `Page`, `Editor` and `PrintContext` calls:

- memory pressure: `discardAllCompiledCode`, `releaseFastMallocMemory`, `_clearBackForwardCache`, `_setMinimumTimerInterval:`
- copy and serialize: `_markupStringFromRange:nodes:`, `_stringWithDocumentTypeStringAndMarkupString:`
- the AirPrint page-geometry group: `isPageBoxVisible:`, `pageNumberForElement::`, `pageProperty::`, `pageSizeAndMarginsInPixels:`
- animation: `_suspendAnimations`, `_resumeAnimations`, `cssAnimationsSuspended`

`MemoryMeasure::taskMemory()` and `systemTotalMemory()` in `frameworks/WebKit/src/platform/safari/safari-compat.mm`
read the device's values through `task_info` and `sysctlbyname("hw.memsize")`.

`-[WebFrame imageForNode:...]` returns `nullptr` (see [known gaps](#known-gaps)).

## Soft-linked constants

PAL soft-links constants and asserts when `dlsym` returns nothing. On this system an absent
constant is normal, because the feature it names was added after iOS 6. Most absent constants are
capture-device, DRM or HLS names that a page does not reach.

The two that a page did reach have guards:

- `AVSystemController_ServerConnectionDiedNotification` and `AVSystemController_PIDToInheritApplicationStateFrom`
  (MediaExperience) are guarded by turning off `HAVE_MEDIAEXPERIENCE_AVSYSTEMCONTROLLER`.
- `AVAudioSessionPortCarAudio` (iOS 7) is guarded by `HAVE_AVAUDIOSESSION_CARAUDIO_PORT`.

The camera source for `getUserMedia`, `RevCameraSource::deliverSampleBuffer` in
`WebCore/platform/mediastream/rev/RevCameraCaptureSource.mm`, passes an explicit empty colour space to
`VideoFrameCV::create`. The overload without one reads CoreMedia constants (DCI-P3, P3-D65, BT.2020)
that iOS 6 does not export.

## Cookie API

Every private cookie entry point that the engine uses is absent on this Foundation, and each has a public
equivalent:

| absent | the public equivalent |
|---|---|
| `-_setCookies:forURL:mainDocumentURL:policyProperties:` | `-setCookies:forURL:mainDocumentURL:` |
| `-_getCookiesForURL:...partition:policyProperties:...` | `-cookiesForURL:` |
| `+_cookieForSetCookieString:forURL:partition:` | `+cookiesWithResponseHeaderFields:forURL:` |
| `-_initWithCFHTTPCookieStorage:` | the one shared storage |
| `-_getCookiesForDomain:`, `-_getCookiesForPartition:` | `-cookiesForURL:`; partitions do not exist |
| `-_saveCookies:` | CFNetwork writes the cookie store itself |
| `-_setCookiesChangedHandler:onQueue:` and kin | `NSHTTPCookieManagerCookiesChangedNotification` |
| `-_storagePartition`, `-sameSitePolicy` | neither concept exists on this CFNetwork |
| `-removeCookiesSinceDate:` | none; an iOS 8 API, which the caller probes for |

Present, and needing no shim: `-_cookieStorage`, `+_cf2nsCookies:`, `-_GetInternalCFHTTPCookie`,
`CFHTTPCookieStorageCopyCookies`, `CFHTTPCookieStorageDeleteAllCookies`.

- `+cookieWithProperties:` accepts the non-public keys `Created`, `HttpOnly` and `SameSite`, so
  `createNSHTTPCookie()` works.
- `NSHTTPCookieManagerCookiesChangedNotification` is posted on this release, so `CookieStorageObserver`
  has a signal.

WebKit wraps these calls in exception guards. A missing selector therefore fails silently, and nothing in
the log names it.

## AVAudioSession

`AudioSessionIOS.mm` is reached as soon as a page has a media element.

| absent | what this release has instead |
|---|---|
| `-maximumOutputNumberOfChannels` (iOS 7) | `-outputNumberOfChannels` |
| `-setCategory:mode:routeSharingPolicy:options:error:` (iOS 11) | `-setCategory:withOptions:error:`, then `-setMode:error:` |
| `-routeSharingPolicy` (iOS 11) | none |
| `-routingContextUID` | none |
| `-setHostProcessAttribution:` | behind `ENABLE(APP_PRIVACY_REPORT)` |
| `-setPreferredOutputNumberOfChannels:error:` | not used on the reached paths |
| `-secondaryAudioShouldBeSilencedHint` | not used on the reached paths |

Present: `-category`, `-mode`, `-categoryOptions`, `-setCategory:withOptions:error:`, `-setCategory:error:`,
`-setMode:error:`, `-setActive:error:`, `-sampleRate`, `-outputNumberOfChannels`, `-outputLatency`,
`-IOBufferDuration`, `-preferredIOBufferDuration`, `-setPreferredIOBufferDuration:error:`,
`-setPreferredSampleRate:error:`, `-currentRoute`, `-outputVolume`, `-isOtherAudioPlaying`,
`-currentHardwareOutputNumberOfChannels`, `-currentHardwareSampleRate`.

## Known gaps

These are open. They are listed here so that a reader knows the current behaviour.

- `-[WebFrame imageForNode:...]` returns `nullptr`. Node-image drag and share do not get an image.
- `WebFixedPositionContent`'s `lockLayers` and `addOrUpdateLayer:` are superseded by
  `WebChromeClientIOS::updateViewportConstrainedLayers`.
- `_smartDeleteRangeForProposedRange:` returns its input, so there is no smart delete.
- Subnormal doubles are flushed to zero, because the VFP unit runs with FZ set.
- `new WebAssembly.Instance(module)` throws `sync Instance unsupported`. The synchronous `Instance`
  constructor is a stub in `frameworks/WebKit/src/platform/safari/RevWasm.m`.
- `mix-blend-mode` with the non-separable modes on an element is not blended. See
  [device checks](device-suite.md#known-limitation-blend-modes-on-elements).

## Related

- [architecture.md](../../explanation/webkit/architecture.md): how the engine is loaded in place of the system one
- [network.md](../../explanation/webkit/network.md): the TLS and HTTP layers, and why trust is never a stub
- [tools.md](tools.md): the probes
