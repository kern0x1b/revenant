# Open members of the Backports

This page lists the large framework members that the backports do not close, and the limits that stay in place for
them. Each entry says what exists, what is missing, and which decision is open. Subjects that have their own page are
linked, not repeated. The demand scan that produces the list is described in
[the demand guide](../guides/backports/demand.md).

## Metal

Routes and the device stack are in [Metal on iOS 6](backports/metal-on-ios6.md). Kernel lowering is in
[air2es kernels](backports/air2es-kernels.md).

What exists, from `frameworks/Backports/src/Metal`:

- `RevenantMetalDevice.m` creates an `EAGLContext` with `kEAGLRenderingAPIOpenGLES2`. Buffers, textures, pipelines,
  encoders, the queue and drawables are GL objects (`RevenantMetal*.m`).
- `MTLCreateSystemDefaultDevice` is in `MTLCreateSystemDefaultDevice8.m`. Its declaration is lowered to iOS 6.0 by the
  derived lowering, and `frameworks/Backports/tests/lowering_test.lua` checks the lowered declaration.
- Compute: `MTLComputePipeline8.m` links a kernel that air2es translated as the fragment stage of a render pipeline.
  A kernel that air2es did not translate is looked up in the `air2cpu_kernels` table of the process. A library with
  no such kernel refuses the pipeline with error 20.
- `MTLComputeCommandEncoder8.m` refuses a dispatch, and logs the reason, when it has no pipeline state, when a
  threadgroup block has no length set, when a grid dimension is empty, when an index is past the encoder's buffer,
  texture or sampler slots, when a translated kernel has threadgroup memory or a grid of depth other than 1, and when
  a translated kernel writes an output texture that is not bound.
- `MTLBinaryArchive` (`RevenantMetalBinaryArchive.m`, `MTLBinaryArchive14.m`) stores the descriptors of the render and
  compute pipelines added to it in a property list, and reads them back. Its errors are in `MTLBinaryArchiveDomain`.
  The host oracle `frameworks/Backports/tests/Metal/binary_archive_test.m` checks the file and the errors against
  real Metal.

What is missing:

- Protocol objects. `src` holds no `@protocol` definition for `MTLDevice`, `MTLTexture`, `MTLLibrary`,
  `MTLRenderPipelineState`, `MTLCommandBuffer`, `MTLBuffer`, `MTLComputePipelineState`, `MTLCommandQueue`,
  `MTLRenderCommandEncoder`, `MTLDrawable` or `MTKViewDelegate`. The sources only forward-declare them. A class that
  adopts one of them, or a `@protocol(...)` reference, needs a protocol object that the backport does not provide.
- Render shaders written in Metal Shading Language. `RevenantMetalLibrary` keeps the source text, and
  `RevenantMetalPipeline.m` passes it to `glShaderSource` unchanged. So a pipeline built from MSL fails at the GL
  compile, with the GL info log as the error. No MSL-to-GLSL translator is in the tree.
- Compute kernels from MSL source. They need an `air2cpu` table, which the app does not produce from its own MSL.
- `waitUntilCompleted` waits for the whole GL queue, because `RevenantMetalQueue.m` calls `glFinish` where a command
  buffer completes.
- Speed-up from `MTLBinaryArchive`. The archive stores pipeline descriptors, not compiled programs, because
  `glGetProgramBinary` and `glProgramBinary` are stubs (`frameworks/Backports/src/OpenGLES/ES3Functions.m`). A
  pipeline made from an archive compiles again when it is created.
- Tile and mesh pipelines. `addTileRenderPipelineFunctionsWithDescriptor:error:` and
  `addMeshRenderPipelineFunctionsWithDescriptor:error:` are not implemented.

Open decisions:

- Render shaders: an offline MSL-to-GLSL ES translator (a new tool), or a refusal of MSL libraries at
  `newLibraryWithSource:` that does not wait for the GL compile.
- Protocol objects: hand-written, or generated from the SDK header with the same lowering as the methods. The generated
  form needs the protocol list from the classes that conform to them, which no tool derives yet.

### air2es refusals in the Telegram corpus

The corpus is the 27 `.metal` files of the Telegram 13.0.0 reference sources (18 directories), run through
`frameworks/Backports/tools/metal_corpus.lua`. It has 89 entry points: 66 translate and 23 are refused by name.
Eleven of the 19 kernels translate. The table lists the refused entry points and the first reason air2es gives. The
table is the last corpus run; it is not re-run by this page.

| Entry point | Library (folder) | First refusal |
| --- | --- | --- |
| `dctKernel`, `idctKernel` | AnimationCompression | argument of a kind air2es does not read (threadgroup memory and barriers) |
| `vertexShader` | AnimationCompression | load from a constant table air2es does not map |
| `samplingYuvaShader` | AnimationCompression | integer division with no known bound |
| `matrixFragment` | PremiumUI | linear mipmap sample; translated textures have no mipmaps |
| `callBackgroundFragment` | CallScreen | address air2es does not read |
| `dustEffectInitializeParticle` | DustEffect | shift left of an integer with no known bound; the kernel stores to a device buffer |
| `dustEffectUpdateParticle` | DustEffect | integer division with no known bound; the kernel stores to a device buffer |
| `dustEffectVertex` | DustEffect | integer division by a product with no bound; the instance id has no bound |
| `liquidGlassCrestKernel`, `liquidGlassRadialKernel` | LiquidGlassShapes | struct member in parameters |
| `liquidGlassShapesContentFragment`, `liquidGlassShapesMultiplyFragment` | LiquidGlassShapes | local of a type air2es does not hold |
| `liquidGlassShapesMaskFragment`, `liquidGlassShapesDisplacementFragment` | LiquidGlassShapes | load from an address air2es does not read |
| `adjustmentsFragmentShader` | MediaEditor | address air2es does not read (curve tables indexed by data) |
| `enhanceGenerateLUT` | MediaEditor | address air2es does not read (histogram buffer read and written in place) |
| `backgroundStarVertex` | PremiumDiamondComponent | logical shift right of an integer with no known bound (32-bit hash) |
| `diamondFragment`, `diamondLensFragment` | PremiumDiamondComponent | control flow that reaches one block twice (runtime-bounded loops) |
| `walletCardBackgroundVertex` | WalletCardComponent | struct member in uniforms |
| `walletCardBackgroundFragment`, `walletAmountBlur` | WalletCardComponent, WalletSendScreen | address air2es does not read |

Current limits behind these refusals:

- Integer division by a value that comes from a buffer is refused, because the divisor is not assumed to be positive and
  below 2^24. A division is translated only where both operands are bounded (below 2^16) or constant.
- Hashes that need all 32 bits of an integer are refused. GLSL ES 1.00 has no bit operators, and float arithmetic does not
  wrap exactly. A wide-integer emulation is not built.
- The translator writes textures only. A kernel that stores to a device buffer is refused.
- A counted loop with a runtime bound is lowered only when its index selects a host-capped buffer. A loop with no capped
  buffer behind its index is refused. The rotated loops of the diamond shaders are not lowered; a recogniser for a
  do-while shape with a constant start and step is not built.
- Threadgroup kernels (`dctKernel`, `idctKernel`) need barriers, which a fragment pass does not have. Two shapes
  are possible: one fragment per output pixel that recomputes its 8 by 8 block, or one draw per barrier interval. Neither
  is built, and the choice is open.
- `enhanceGenerateLUT` has no ES 2 form. A replacement is a hand-written render pass onto the LUT target, one fragment
  per texel, with each fragment recomputing its tile's clipped histogram from a texture. It is not built. A hand-written
  shader is not a translation, so it needs its own verdict word. The lookup that reads the LUT,
  `enhanceColorLookupFragmentShader`, translates, so a correct LUT changes the output once the LUT pass exists.

Other air2es facts that are not verified on a device:

- A translated shader compiles and links on a jailbroken iOS 6 device, but its sampled values are compared with Metal only for the
  checks named in [air2es kernels](backports/air2es-kernels.md). The round-video kernels `convertNV12`,
  `downsampleNV12` and `compositeRoundVideo` are not value-checked on the device, and no round-video run has been done
  end to end.
- `CVMetalTextureCacheCreate` is implemented on `CVOpenGLESTextureCache` (`frameworks/Backports/src/CoreVideo/CVMetalTexture80.m`).
- A macOS `sample_texture_2d` with a `min_lod_clamp` other than zero, and with an access other than sample, is refused
  by name. Neither form is run against Metal.

## CoreImage: `CIRenderDestination`

What exists, from `frameworks/Backports/src/Graphics/CIRenderDestination11.m` and `CIContextRenderDestination11.m`:

- Every destination initialiser: bitmap data, pixel buffer (32BGRA and RGBA), IOSurface (8-bit BGRA and RGBA), OpenGL
  texture, Metal texture and texture provider. The IOSurface initialiser calls the functions in
  `frameworks/Backports/src/IOSurface/IOSurfaceCPU.m`, a CPU buffer on iOS 6 (C49 in `reference/backports/crutches.md`).
- `startTaskToRender:toDestination:`, `startTaskToRender:fromRect:toDestination:atPoint:error:` and
  `prepareRender:fromRect:toDestination:atPoint:error:`. The host oracle `frameworks/Backports/tests/CoreImage/render_destination_test.m`
  checks them against the macOS framework over the destination kinds and region cases.

What is open:

- The `CIContext` category in `CIContextRenderDestination11.m` is not compiled on the host, because macOS `CIContext`
  already has these methods. Only the destination methods run in the oracle.
- OpenGL destinations: only `GL_TEXTURE_2D`. Any other target fails with error 5. The device path is not run.
- The IOSurface initialiser is not run on a device.
- `atPoint` and `fromRect` are floored to whole pixels. The fractional mapping is not measured.
- The destination colour space defaults to sRGB. The pixel-buffer and IOSurface initialisers do not read the colour space
  from the buffer's attributes.
- Unpremultiplied and alpha-none rendering need an 8-bit BGRA or RGBA destination. Premultiplied rendering with RGBAh and
  RGBAf bitmaps is not covered by the oracle.
- `prepareRender` checks the destination's format and backing only. It reserves and compiles nothing.

## VideoToolbox: `VTCreateCGImageFromCVPixelBuffer` and `VTIsHardwareDecodeSupported`

What exists, from `frameworks/Backports/src/VideoToolbox/VTCreateCGImage9_0.m` and `VTIsHardwareDecodeSupported11_0.m`:

- `VTCreateCGImageFromCVPixelBuffer` converts 8-bit bi-planar 4:2:0 NV12 (video and full range), 32BGRA and 32ARGB to a
  `CGImage` in sRGB. The matrix (BT.601 or BT.709) is read from `kCVImageBufferYCbCrMatrixKey`. The NV12 path is Q10
  fixed point with nearest chroma, in `src/VideoToolbox/VTConvertBiPlanar.c`, with a scalar form and a NEON form (used
  where `__ARM_NEON` is defined). The host oracle `frameworks/Backports/tests/VideoToolbox/conversion_test.m` checks NV12
  within 1 per channel, 32BGRA and 32ARGB exactly, and NEON against scalar at widths that exercise the tail.
- `VTIsHardwareDecodeSupported` answers for H.264 only. The host oracle `frameworks/Backports/tests/VideoToolbox/hardware_test.m`
  checks H.264 against macOS, and HEVC and AV1 as no.
- The `kVTProfileLevel_H264_*` constants are all defined.

What is open:

- 10-bit bi-planar input returns `kVTPixelTransferNotSupportedErr`. Telegram's calls take 8-bit formats.
- Speed on the A5 is not measured. The NEON path is the only fast path, because `vImage` has no YUV-to-ARGB conversion in the
  6.1.3 export table.
- Every image is tagged sRGB. The buffer's own colour attachments (primaries, transfer function) are not read; only the
  matrix is.
- The H.264 hardware session has not run on an A5 device, so the device answer is unknown until it does.
- HEVC decodes in software through the FFmpeg `hevc` decoder, so a session with an `hvcC` format description is created
  where no hardware exists. AV1 has no software path here. Telegram asks `VTIsHardwareDecodeSupported` about AV1 alone
  and decodes AV1 with its own decoder when the answer is no.

## WebKit (`WK*`)

What exists, from `frameworks/Backports/src/WebKit`:

- `WKWebView` is a `UIView` that owns the WebKit1 `WebView` of the `webkit-engine` package through `RevenantEngineHost` (`_web` is `_host.webView`). Navigation is
  bridged through `WKNavigation`, and `revenant_beginNavigation` starts a load.
- Delegate callbacks are sent by selector: `WKWebView.m` checks `respondsToSelector:` before each call. The delegate
  protocols are the SDK's; `src` holds no copy of them.
- The engine under the view is described in [WebKit architecture](webkit/architecture.md).
- Document start: `webView:didClearWindowObject:forFrame:` in `WKWebView.m` runs the `WKUserScript` document-start
  scripts in the main frame of the current navigation.
- Messages from the page: `RevenantScriptCodec.m` installs the shim. `window.webkit.messageHandlers.<name>.postMessage(body)`
  encodes the body as tagged JSON (`RevenantEncoder`), and navigates a hidden iframe to `revenant-wkbridge://m/`. The
  body is decoded at most 64 levels deep. A body that is not a string, or not JSON, is refused.
- Synchronous calls from the page go to `revenant-wkbridge://sync/<nonce>` on a page with a null origin, or to
  `/__revenant_sync/<nonce>` on an http(s) page. `RevenantSyncBridge.m` answers through `revenant_answerSynchronously:`,
  on the main thread, through `WebThreadCallDelegate`. A missing symbol refuses the request rather than hanging.
- `WKWindowFeatures` (`revenant_featuresWithString:`) parses the features string of `window.open`. `WKWebView` sends
  `webView:createWebViewWithConfiguration:forNavigationAction:windowFeatures:`; the page receives `null` when the
  delegate creates no view.
- `window.open` returns a WindowProxy at once. Its `closed`, `location`, `close()` and `postMessage(message, targetOrigin)`
  are bridged through the shim. A message is delivered as a `message` event whose data is revived in script. The
  `targetOrigin` must be `*`, the popup's exact origin, or `/` for the sender's own origin; anything else is dropped.
  Nothing opens unless `javaScriptCanOpenWindowsAutomatically` is YES, which is also the WebKit default (NO).
- `WKDownload` runs over `NSURLConnection` and writes to the path that
  `download:decideDestinationUsingResponse:suggestedFilename:completionHandler:` returns. A nil destination ends the download
  with no callback, as macOS does. A destination that cannot be written fails with `NSURLErrorCannotCreateFile`.
  Resume data is given only when the server sent `Accept-Ranges: bytes` and some bytes arrived; a resume sends
  `Range: bytes=N-` and appends only when the destination is the same path and its size is N.
- `WKNavigationResponse` is in `WKNavigation.m`. `WKWebView` asks `webView:decidePolicyForNavigationResponse:decisionHandler:`
  from `revenant_decideResponse:completion:`. Which loads reach that call is not traced.
- `WKUserContentController` and `WKContentRuleList11.m`, `WKContentWorld14.m`, `WKWebpagePreferences13.m`,
  `WKWebsiteDataStore.m`, `WKBackForwardList.m`, `WKSecurityOrigin.m` and the `WKWebExtension*` family are present.
- `WKURLSchemeHandler` and `WKURLSchemeTask` loads run through `RevenantWebURLProtocol`, an `NSURLProtocol` scoped to
  the web view that owns the configuration.

What the engine cannot give, reported as such:

- `WKOpenPanelParameters` answers NO for both properties. The engine shows no file picker and no context menu, so
  `runOpenPanel` is never sent and `WKContextMenuElementInfo.linkURL` is always nil.
- `WKContentWorld`: named worlds are distinct objects, but the engine has one JavaScript world, so they share it.
- `WKWebpagePreferences.allowsContentJavaScript` is stored, with default YES. Setting NO logs once and the page runs with
  JavaScript, because the engine cannot switch it off for one page.
- `WKWebpagePreferences.preferredContentMode` is stored and logs once when set. The engine renders every page one way.
- `WKSnapshotConfiguration`: `rect` and `snapshotWidth` change the image; `afterScreenUpdates` is stored with no effect.
- `WKDownload` reports `isUserInitiated` NO and a nil `originatingFrame`.
- `WKPermissionDecision` and `WKMediaCaptureType` are lowered to iOS 6. The engine has no permission prompt.
- `WKWebsiteDataTypeFetchCache` and `WKWebsiteDataTypeServiceWorkerRegistrations` are constants. The engine keeps neither
  kind of data.

Open for WebKit:

- A `WKWebView` document start on a device runs through the `didClearWindowObject` hook. That hook is not measured on a device.
- `window.opener` in a popup is a proxy, and `e.source === window.opener` is not true on iOS 6, because `initMessageEvent` takes
  a real Window as source. The shim defines `source` on the event instance. The JSContext harness checks this; the device
  check is not done.
- The host tests are `frameworks/Backports/tests/webkit_window_test.lua` (popup and opener checks against macOS, through
  `tests/webkit_window/oracle.m`), `tests/webkit_values_test.lua` (defaults and values of the classes above),
  `tests/webkit_script_message_test.lua` (the shim in JavaScriptCore) and `tests/webkit_download_test.lua`. Authentication
  challenges and cookies are not exercised by any host test.
- `WKWebpagePreferences` and `WKContentWorld` have no host oracle. The Swift typecheck of the call shapes covers them, but
  the link needs the WebKit backport library, which the typecheck target does not link.

## Telegram 13.0 members: the limits that remain

The members of the Telegram 13.0 series are implemented and lowered, and each has a test. These entries are the places where
a member stands on something weaker than a host oracle, or on an assumption that a device would have to confirm.

- AVFAudio data sources (`src/AVFAudio/AVAudioSessionPortDescription7.m`): the member is `API_UNAVAILABLE(macos)`, so no host
  test runs it. The iOS 6 behaviour is not run on a device. It rests on the SDK's
  `ios(6.0)` annotation of `AVAudioSession.inputDataSource`, and on the port answering for the current input only.
- Secondary-audio hint (`src/AVFAudio/AVAudioSession+SecondaryAudioHint8.m`): Apple's `secondaryAudioShouldBeSilencedHint` is
  true while another application plays audio whose session does not mix. iOS 6 reports only `otherAudioPlaying`, so the
  backport returns that. It is wider than Apple's: it is also true for another application's mixable audio. Tests:
  `tests/avfoundation_test.lua` (contract) and the emulator case `avfoundation_audio_session_hint`. Not run with another
  application playing on a device.
- Channel counts (`src/AVFAudio/AVAudioSession+Channels7.m`): `maximumInputNumberOfChannels` and
  `maximumOutputNumberOfChannels` answer the route's current counts, the only counts iOS 6 offers. The preferred-count
  setters answer YES for that count and NO with `AVAudioSessionErrorCodeBadParam` for any other. Not run on a multichannel route.
- Accessibility path and navigation style (`src/UIKit/NSObject+AccessibilityPath7.m`): the two values are stored on the
  object. Nothing in iOS 6 reads them, so they change nothing on screen.
- Postal address (`src/CoreLocation/CLGeocoder+PostalAddress11.m`): a contract test only, because geocoding needs the
  network. The mapping reuses `RevenantContacts`. The locale is ignored, as in `CLGeocoder+PreferredLocale.m`.
- Attachment bounds (`src/UIKit/NSTextAttachment+Text7.m`): the host test `tests/attachment_bounds_test.lua` compiles the
  backport against AppKit. The empty attachment is not compared, because AppKit returns a 32 by 32 placeholder there.
- `NWPath usesInterfaceType:` (`src/Network/NWPathMonitor.swift`): the interface comes from the flags and the interface names.
  `NWConnection`'s path is the default route, not the connection's own route, so a loopback connection reports wifi where
  Apple reports loopback. The Swift code is not built for armv7 here; the swift job builds it.
- `protocol_status` in `toolchain/modules/revenant/apple/lowered.lua` counts a property member of a protocol as implemented only when
  a class that adopts the protocol implements it. Method members keep their name-based rule.
- CKContainer in Swift is not reproduced by the typecheck of `CloudData.swift`'s `fetchRawData`, which passes at
  `armv7-apple-ios6.1.3` with the lowered overlay. The `CKRecord` blocker is in `reference/backports/CloudKit/CKRecord.md`.

## Keychain, Photos, VideoToolbox, PassKit and IOSurface

- `kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly` is `CFSTR("aku")` (`src/Security/SecAccessControl8.m`), the closest
  native class. Items stored with it are not refused when the device has no passcode, and they are not removed when a
  passcode is removed later. The SDK promises both, and the backport does neither. The refusal is not built, because the
  passcode predicate is not settled. On a jailbroken iOS 6.1.3 device with no passcode, `MKBGetDeviceLockState(NULL)` returns 3 and
  `MKBDeviceUnlockedSinceBoot()` returns 1 on the device. The value for a set passcode is not measured.
  `MKBUnlockDevice` is exported on 6.1.3; its signature and entitlement are not known. Until the predicate is settled,
  this class is weaker than its name, and that is the decision to make before Telegram's passcode storage ships on iOS 6.
- `kSecAttrAccessControl` and `SecAccessControlCreateWithFlags` build the object with macOS's rules. On iOS 6 the SecItem
  calls gate the items that carry one. That gate is checked against a literal contract and is not confirmed on a device.
- Secure Enclave keys: on the device the emulated key is a `SecKeyRef` made by the system's `SecKeyCreate` from a backport
  descriptor. On the host it is a backport object. The private scalar and the public point of a permanent key are two
  keychain items.
- `kSecAttrAccess` is not backported. Telegram's production code uses `kSecAttrAccessGroup`, which iOS 6 has.
- `kVTCouldNotFindVideoEncoderErr` is a plain enum constant in the SDK. Nothing to backport.
- `PHImageManagerMaximumSize` is a typed SDK constant, lowered and checked against the macOS value.
- IOSurface: the SDK functions are forwarded to the system's private `IOSurface` library. `IOSurfaceGetSubsampling`,
  `IOSurfaceAllowsPixelSizeCasting`, `IOSurfaceSetOwnershipIdentity` and six component functions are not wrapped, because
  iOS 6.1.3 does not export them. A wrapper that cannot find its symbol aborts with the name.
- `PKPaymentButton` (`src/PassKit/PKPaymentButton8.m`) is a `UIButton` subclass. Its title is the Apple logo followed by
  `Pay`, with the type's phrase before it for Buy, SetUp, InStore, Donate, Contribute, Book and Support. The types
  Checkout, Subscribe, Reload, AddMoney, TopUp, Order, Rent, Tip, Continue and Plain show `Pay` alone, because no confirmed
  phrase exists for them. `canMakePaymentsUsingNetworks:` answers NO in both backport classes, so Telegram's button stays hidden.

## Work queue: unimplemented Telegram SDK items

The demand scan (`frameworks/Backports/tools/demand.lua`, run as in the [demand guide](../guides/backports/demand.md))
reads the sources of the Telegram 13.0 modules against the iOS 6.1.3 cache. It reads the lowered member list, the framework
folders and the Swift declarations of `frameworks/Backports/src`, and the objects of the build when there are some. The
scan reports these SDK items as missing:

| SDK item | Kind | Introduced (iOS) |
| --- | --- | --- |
| `NSTextAttachmentViewProvider` | class | 15.0 |
| `kVTCouldNotFindVideoEncoderErr` | enum constant | 26.0 |
| `IOSurface` | framework | - |
| `SCNSceneRenderer` | protocol | 8.0 |
| `AVCaptureEventInteraction` | class | 17.0 |
| `AVPictureInPictureVideoCallViewController` | class | 15.0 |
| `CIRenderDestination` | class | 11.0 |
| `MPSImageBilinearScale` | class | 11.0 |
| `NSTextLayoutFragment`, `NSTextLayoutManager` | class | 15.0 |
| `PKPaymentButton` | class | 8.0 |
| `VNGenerateForegroundInstanceMaskRequest`, `VNInstanceMaskObservation` | class | 17.0 |
| `VNGeneratePersonSegmentationRequest` | class | 15.0 |
| `Combine` | framework | - |
| `Translation` | framework | - |
| `PHImageManagerMaximumSize` | global variable | 8.0 |
| `kSecAttrAccess` | global variable | 2.0 |
| `kSecAttrAccessControl` | global variable | 8.0 |
| `kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly` | global variable | 8.0 |
| `kSecUseAuthenticationContext` | global variable | 9.0 |
| `kSecUseDataProtectionKeychain` | global variable | 13.0 |
| `ASAuthorizationControllerPresentationContextProviding` | protocol | 13.0 |
| `MTLBinaryArchive` | protocol | 14.0 |
| `NSTextLayoutManagerDelegate` | protocol | 15.0 |
| `ObservableObject`, `Published` | Swift type | 13.0 |
| `TranslationSession` | Swift type | 18.0 |

The introduced version is the SDK's annotation in the major version; a framework row has none. Rows match by name in the
text of the sources, except `IOSurface`, `Combine` and `Translation`, which match by syntax.

Caveats:

- `kSecAttrAccess` is annotated from iOS 2.0, and the iOS 6.1.3 cache does not export it. It is not checked on a device.
- `Combine` comes from the upstream package `packages/c/combine`, which xmake fetches, and no `--component` library is built here.
- `MPSImageBilinearScale` has an implementation in `frameworks/Backports/src/MetalPerformanceShaders/MPSImageBilinearScale11.m`,
  and the scan lists it. The cause is not checked.

Member gaps: the scan reports none on a receiver of known class. A Swift member access is a candidate only. Of 1,277
candidate names, 289 are missing. The SDK declares them only on classes annotated after iOS 6.1.3, and no lowered member
has the name. The top names by file count (`max`, `toInt64`, `after`, `min`) are Swift standard library or app names.

## Alias proxies and the system-class path

`REVENANT_ALIAS_OF` and `REVENANT_ALIAS_STATE` in `frameworks/Backports/src/revenant_alias.h` declare 18 alias classes.
Each one registers its public name from the proxy's `+load` where the system has no class. `attach.c` reparents the proxy
to the system class where one exists.

Open:

- No alias case has run on a jailbroken iOS 9.3.6 device. That release is where NSURLComponents, NSURLQueryItem and
  NSPersonNameComponents collide.
- No iOS 7 to 9 image is used. `alias_system_class` uses a stand-in `NSPersonNameComponents`
  (`frameworks/Backports/tests/runtime/probe/system_stand_in.m`), not the system's class. The first real check is
  NSURLComponents on iOS 7. The first reparent onto a real system class has not run.
- The reparent path (`revenant_reparent`) keeps the proxy as a subclass of NSObject and logs when the layouts differ. That
  fallback has not been seen on a real system class.
- `revenant_adopt_methods` adds backport methods to a system class that lacks them. Whether an adopted method's ivar offsets
  match the system class's layout is not checked on a real system class.
- The path monitor and the async path sequence are compared with the host by `frameworks/Backports/tests/network_path_test.lua`,
  from the programs `frameworks/Backports/tests/Network/paths/main.swift` and `frameworks/Backports/tests/Network/asyncpath/main.swift`.

## Selectors that Display calls through the delegates

Display's errors on these selectors are on AsyncDisplayKit's protocols, `ASGestureRecognizerDelegate` and
`ASScrollViewDelegate` in `ASDisplayNode.h`, which Display's `GestureRecognizerDelegate.swift` wraps. Those declarations
are Telegram's, so the SDK lowering does not reach them.

`THIRD_PARTY_MODULES` in `toolchain/modules/revenant/apple/lowered.lua` names each header and the protocols it declares, and the
overlay serves a lowered copy of the header to the compiler the way it serves an SDK header. The app's source is not
changed. A protocol member is lowered only when a backport consults it through `@selector` in `frameworks/Backports/src`.
Three are consulted:

- `shouldRequireFailureOfGestureRecognizer:` and `shouldBeRequiredToFailByGestureRecognizer:` on `ASGestureRecognizerDelegate`,
  consulted by `src/UIKit/UIGestureRecognizer+Failure7.m`.
- `scrollViewDidChangeAdjustedContentInset:` on `ASScrollViewDelegate`, consulted by `src/UIKit/UIViewController+SafeAreaChanges11.m`.

The project places the module with `apple_lowered_modules` (Telegram: `AsyncDisplayKit=<submodule>/Source/PublicHeaders/AsyncDisplayKit`).

Genuine limit: `accessibilityAttributedScrollStatusForScrollView:` on `ASScrollViewDelegate` is not lowered. Nothing consults
it, and iOS 6 has no public hook for the scroll status, only the private `_accessibilityScrollStatus`. Lowering it without a
backport would fake the member. Display's `accessibilityAttributedScrollStatus(for:)` wrapper therefore fails to
compile for armv7 iOS 6.

## SceneKit: two members that raise on 6.1.3

The rest of the `SCNSceneRenderer` members of `SCNView` are native, in `frameworks/Backports/src/SceneKit/SCNView.m` and
`RevenantSCNPicking.m`. C17 in `reference/backports/crutches.md` lists them.

- `overlaySKScene` (get and set) raises. SpriteKit is absent from the 6.1.3 image. The member needs a SpriteKit backport,
  which is outside the SceneKit backport. Decision open: whether SpriteKit is in scope, or the member stays raising.
- `audioEnvironmentNode` (get) raises. `AVAudioEnvironmentNode` and `AVAudioEngine` are absent from the same image. The
  backport's engine is built over AUGraph (`src/SceneKit/RevenantSCNSoundEngine.m`). Source players do not go through this
  node (C19 in `reference/backports/crutches.md`). Decision open: a backport of the node over an AudioUnit mixer, or the
  member stays raising.

## baselineOffset on iOS 6

`NSBaselineOffsetAttributeName` exists in the 6.1.3 image as `_NSBaselineOffsetAttributeName`. The 6.1.3 image exports no
CoreText baseline-offset key, and iOS 6 UIKit string drawing ignores the attribute.

- `drawAtPoint:` honours the attribute in `frameworks/Backports/src/UIKit/NSAttributedString+BaselineOffset7.m`. The host
  test `frameworks/Backports/tests/baseline_offset_oracle_test.lua` compares the drawing with macOS, which honours it.
- The CoreText path, which Telegram's text stack uses, is in `frameworks/Backports/src/CoreText/CTDrawBaselineOffset7.m`.
  The attribute is ignored by `CTLineDraw`, `CTRunDraw`, `CTFrameDraw` and the line metrics. The backport asks the system once,
  on its first draw, whether `CTLineDraw` honours the attribute, and passes every call through to the system where it does.
  The model matches macOS's CoreText for raised, lowered and mixed runs, one and two lines
  (`frameworks/Backports/tests/baseline_offset/coretext_oracle.m`).
- The emulator case `frameworks/Backports/tests/runtime/cases/coretext_baseline_offset.m` checks lines, runs and the ascent
  against the system. The case does not separate the model's drawing from the pass-through, so it does not show that the model
  ran for the frame.
- `CTLineGetBoundsWithOptions` is covered for `kCTLineBoundsUseGlyphPathBounds` (the glyph ink) and
  `kCTLineBoundsUseOpticalBounds` (passed through, because the offset does not move it on macOS). Other options are not covered.
  `CTLineGetTrailingWhitespaceWidth` is not wrapped.
- `frameworks/Backports/tests/emulate/baseline` links the replacement into its own probe and prints the values next to the system's. The
  numbers are not recorded in this page; the emulate case is run by hand, and its output is the measurement.

Unverified against iOS 13 and later:

- The flipped direction. The backport follows the documented direction, "above the text baseline", in a flipped context with a
  flipped text matrix. macOS does not agree in that configuration: its raised line moves down. Telegram's `TextNode` draws in
  that configuration. To verify, draw the same raised `CTLine` on iOS 13 or later and compare, or compare a screenshot of
  `TextNode` with raised text. Neither has been done.

Not covered: vertical text, `drawInRect:` for several lines, and the other `CTLineGetBoundsWithOptions` options.

## UISlider track configuration: stored, not drawn or snapped

`UISlider.trackConfiguration` (with `UISliderTrackConfiguration` and `UISliderTick`, in `src/UIKit/UISliderTrackConfiguration.m`)
is a model. The configuration, its ticks, the factories, the copy and the coding follow the system. The counts of
`configurationWithNumberOfTicks:` are 0 for 0 or fewer, 0.5 for one, and `k / (n - 1)` for `n` of two or more. Ticks are copied
and sorted by position, not clamped. Setting a maximum below the minimum (or the reverse) is refused.

The part that is not there: iOS 6's `UISlider` draws no tick marks and shows no tick titles or images, does not snap a value to
a tick while `allowsTickValuesOnly` is YES, and does not keep the value inside the enabled range while the thumb is dragged. So
the configuration has no effect on the slider on iOS 6. Telegram sets it for the discrete settings slider
(`submodules/TelegramUI/Components/SliderComponent/Sources/SliderComponent.swift`), so those sliders show no ticks on iOS 6.
The fix would be a layer over the track: tick marks at `trackRectForBounds:` offsets, the titles and images as subviews, and a
value snap in the value-changed action. Not started.

## Emulate cases are not `xmake test` cases

The emulate cases are not xmake tests. They are the directories `frameworks/Backports/tests/emulate/baseline`, `networktls` and
`tlsprobe`, and `toolchain/tests/emulate/classpair`, `fontapp`, `install`, `launchd`, `nsdata`, `output`, `pin-leak` and `shims`. Each one boots a firmware image for minutes, so each run is by hand, as [the tests reference](../reference/toolchain/tests.md)
describes. Registering them in `xmake test -P .` needs a device and release for each case and a CI slot for it.

## dyld `__interpose` from a launch-linked dylib

On the 6.1.3 emulator, a tuple in the `__DATA,__interpose` section of a launch-linked dylib does not redirect the calls of
the main executable. The probe replaces `getppid`, and the executable's `getppid()` still returns the real value. The cause
is not determined: it could be the executable's binding or the emulator's loader. The case `interpose_launch`
(`frameworks/Backports/tests/runtime/cases/interpose_launch.m`) is registered with `should_fail`, so it is reported as an
expected failure and becomes a failure if the redirect starts to work. A library that needs the redirect therefore cannot
depend on a launch-linked tuple.

## Emulator limits

These are emulator items, not backport members. They are listed so that an open item is not read as fixed.

- Under `--test-concurrent-threads` (`src/app/main.cpp` of the emulator repository, `revenant-ios/emulator`), each thread is bound
  with `scheduler.bind_thread` to its slot modulo the core count at registration (`src/runtime/emulator_session.cpp` of the same
  repository). Placement is not logged, so the pinned
  result rests on that code path, not on a logged placement.
- Only one and two cores have been run.
- The store probe's `strex` fails in every concurrent round by design, because the writer stores each round. A negative
  control, with the store removed, is what shows that the failures come from the store.
