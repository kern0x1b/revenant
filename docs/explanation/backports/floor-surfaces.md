# Surfaces at the iOS 6 floor

Each entry says what the name does on iOS 6.1.3 and what the port does with it. `frameworks/Backports/tests/availability/floor_surfaces.swift`
holds the consumer lines for all of them. `frameworks/Backports/tests/availability_test.lua` typechecks that file at armv7 iOS 6.0
against the lowered SDK and the runtime's overlays, and fails when the file also typechecks without the lowering.

## AVAudioPlayer with a file type hint

`AVAudioPlayer(contentsOf:fileTypeHint:)` and `AVAudioPlayer(data:fileTypeHint:)` are iOS 7 APIs. iOS 6.1.3 has neither selector.
Its `initWithContentsOfURL:error:` takes the type from the file's extension, and `initWithData:error:` reads the content.
`frameworks/Backports/src/AVFoundation/AVAudioPlayer+FileTypeHint7.m` adds both initializers.

- URL form: AudioToolbox is asked (`kAudioFileGlobalInfo_TypesForUTI` for the hint and `kAudioFileGlobalInfo_TypesForExtension`
  for the extension) whether the two name a common file type. If they do, the system initializer by URL runs. If they do not,
  the file's bytes go to `initWithData:error:`, which sniffs the content.
- A URL that is not a file URL, and a hint or an extension that AudioToolbox does not know, take the system initializer by URL.
- Data form: calls `initWithData:error:`, which uses no hint on iOS 6, so the hint has no effect.
- Limits: a player made through the data path has no `url`. A hint that contradicts the content of a file whose extension
  AudioToolbox does not know is not honoured.
- Device probe: `frameworks/Backports/tests/device_probe/audio_player_hint_main.m`. Its `--negative` run must fail every check.

`AVAudioSession.setAllowHapticsAndSystemSoundsDuringRecording(_:)` and its getter are iOS 13. The session stores the flag and
returns it. No behaviour follows, because iOS 6 never silences system sounds while recording
(`frameworks/Backports/src/AVFoundation/AVAudioSession+RecordingSounds.m`; probe `audio_session_sounds_main.m`).

## UIMenu with a subtitle, and the menu initializers

`UIMenu(title:subtitle:image:identifier:options:children:)` is iOS 15, and `subtitle` is a property of `UIMenuElement`. The
backport keeps `subtitle` and `selectedImage` on `UIMenuElement`, copies them with the element, and carries them through
`UIAction`, `UICommand`, `UIKeyCommand` and `UIMenu`. The menu is shown through an action sheet, which draws neither value. The
two values are stored, compared and copied, and not drawn.

The Swift initializer families are in `toolchain/src/swift-runtime/overlay/UIKit/UIKitRevenant.swift`: the three `UIAction`
forms, the three `UICommand` forms, the `UIKeyCommand` form with `propertyList` and `alternates`, and the three `UIMenu` forms.
The older `UIMenu` overloads are `@_disfavoredOverload`. `UIKeyCommand` forwards `propertyList`, `alternates`, `attributes` and
`state` to its superclass. Probe: `frameworks/Backports/tests/device_probe/menu_elements_main.m`.

`UIMenuBuilder` and `buildMenu(with:)` are iOS 13. `frameworks/Backports/src/UIKit/RevenantMenuBuilder.m` implements the whole
protocol over a root `UIMenu` with the identifier `UIMenuRoot`: replace, insert and remove for menus, actions and commands, and
the `withElements:` forms that iOS 26 adds. Probe: `menu_builder_main.m`.

- A menu or action that the builder is asked to change and cannot find is ignored. This is not checked against a real UIKit.
- iOS 6 has no menu-building pass, so `buildMenu(with:)` is never called there. A builder change has no effect on iOS 6.

## Text traits

`smartQuotesType`, `smartDashesType`, `smartInsertDeleteType` and `textContentType` of `UITextInputTraits` are implemented for
`UITextField`, `UITextView` and `UISearchBar` by one macro. They are lowered (see
[lowered-implemented-names.md](lowered-implemented-names.md), "A class that a macro implements"), and the traits protocol is
backed through the classes that conform to it.

## Photos

- `PHImageContentMode.default` is `PHImageContentModeAspectFit` under another name, and is lowered with it (see
  [lowered-implemented-names.md](lowered-implemented-names.md), "Enum types and their cases").
- `PHAsset.mediaSubtypes` is implemented and answers `PHAssetMediaSubtypeNone`. AssetsLibrary reports no panorama, HDR,
  screenshot, Live Photo, depth effect, high frame rate, time-lapse, screen recording or cinematic subtype. So
  `contains(.videoHighFrameRate)`, `.videoTimelapse` and `.photoLive` are false. `None` and the subtypes that the picker filters
  below name are lowered with the property. `photoHDR` and `videoStreamed` are not named by the port and keep their availability.
- `PHFetchOptions.fetchLimit` and `includeAssetSourceTypes` are implemented and named in a `@synthesize` list, and so are
  `PHAssetResourceCreationOptions.uniformTypeIdentifier` and `shouldMoveFile`.
- `PHPickerFilter` (`frameworks/Backports/src/Photos/PHPickerFilter14.m`, `PHPickerFilter15.m`, `PHPickerFilter16.m`): the
  filters `.panoramas`, `.screenshots`, `.slomoVideos`, `.timelapseVideos`, `.screenRecordings`, `.depthEffectPhotos` and
  `.cinematicVideos` each select their own subtype. They match no media type on iOS 6, and each equals only itself. `.bursts`
  stands for the live-photo filter, because a burst is not a media subtype. `all(of:)`, `not(_:)` and `playbackStyle(_:)` reduce
  to the media types the picker can ask the system for, so `not(.images)` is the live-photo filter too.

## Overlays at armv7

The SDK carries the Swift interfaces of its frameworks for arm64e only. A compile for armv7 therefore sees what the Objective-C
headers declare, and nothing that Apple's Swift overlay adds. The runtime builds an overlay for each such gap from the arm64e
interface:

- `CMSampleBuffer` gets `presentationTimeStamp`, `duration`, `decodeTimeStamp`, `outputPresentationTimeStamp` and the other
  accessors of the iOS 13 Swift extension, over `CMSampleBufferGetPresentationTimeStamp` and its relatives, which CoreMedia has
  had since iOS 4 (`toolchain/src/swift-runtime/overlay/CoreMedia/CMSampleBuffer.swift`).
- `CXProviderConfiguration.supportedHandleTypes` is a `Set<CXHandle.HandleType>` over the refined `__supportedHandleTypes` set of
  numbers (`toolchain/src/swift-runtime/overlay/CallKit/CXProviderConfiguration.swift`). CallKit is linked weakly.
- `PHPickerFilter`, `PHPickerConfiguration`, `PHPickerResult`, `PHPickerViewControllerDelegate`, and the `configuration`,
  `delegate` and `init(configuration:)` of `PHPickerViewController`, are Swift types over the Objective-C classes that the
  headers name `__PHPickerFilter`, `__PHPickerConfiguration` and `__PHPickerResult`
  (`toolchain/src/swift-runtime/overlay/PhotosUI/PhotosUI.swift`). The delegate is a Swift protocol that a private adapter of the
  Objective-C protocol forwards to. The controller holds the delegate weakly. The iOS 17 members `mode`,
  `edgesWithoutContentMargins`, `disabledCapabilities` and `updatePicker` are not provided, and neither is `spatialMedia`.
- The UIKit overlay carries the initializer families above.

`INStartCallIntent` is an Objective-C class of Intents that iOS 6 does not have. `frameworks/Backports/src/Intents/RevenantIntents130.m`
implements it: the designated initializer, `contacts`, `callRecordFilter`, `callRecordToCallBack`, `audioRoute`, `destinationType`
and `callCapability`, secure coding, copying, equality and hash, and the `Unknown` constants of its three enums.

## WebKit: async functions, frames, worlds and web archives

`WKWebView` in the port is a `UIView` over the prefixed WebKitLegacy engine. That engine evaluates a script synchronously and has no
promise-aware entry. Four members that the engine does not offer by name are implemented over what it does offer
(`frameworks/Backports/src/WebKit/WKWebView.m`, `RevenantScriptCodec.m`, `WebKit.swift`):

- `callAsyncJavaScript(_:arguments:in:in:completionHandler:)`, in the `Result` form and the `async throws` form (`WebKit.swift`
  over the refined `__callAsyncJavaScript`). The body runs as the body of an async function whose parameters are the keys of
  `arguments`. The page reports the settled promise over the `revenant-wkbridge://` channel that `WKScriptMessageHandler` uses,
  as envelope kind 8 with the call's id, the view's nonce and the result. The completion handler is kept by id and runs once.
  A rejection or exception arrives as `WKErrorJavaScriptExceptionOccurred`. A result that cannot cross the bridge arrives as
  `WKErrorJavaScriptResultTypeIsUnsupported`. A body or argument that is not a string, number, boolean, `NSNull`, date, array or
  dictionary of those arrives as `WKErrorUnknown`, with a description of what is accepted. A call still waiting when the view is
  deallocated fails with `WKErrorWebViewInvalidated`. A call waiting when the page commits a new navigation fails with
  `WKErrorJavaScriptInvalidFrameTarget`.
- `evaluateJavaScript(_:in:in:completionHandler:)`, in both forms, over the same helpers as the plain `evaluateJavaScript`.
- `createWebArchiveData(completionHandler:)`, over `WebDataSource.webArchive.data` of the main frame.
- `UIContextMenuConfiguration(identifier:previewProvider:_:)`, a Swift initializer of the UIKit overlay over the refined
  `__identifier:previewProvider:actionProvider:`.

What the engine cannot do, and the port does not pretend to do:

- The engine has one JavaScript world. A call that asks for another content world runs in the page world, and the first such
  call logs that it did. A script that relies on isolation is not isolated here.
- Only the main frame can be targeted. A `WKFrameInfo` of another frame fails with `WKErrorJavaScriptInvalidFrameTarget`.
- `createPDF`, `WKPDFConfiguration` and `find(_:configuration:)` are not implemented.

A Swift consumer must import the `WebKit` and `ContactsUI` overlay modules. Without the `WebKit` module, `createWebArchiveData`
and the `Result` form of `callAsyncJavaScript` are not visible to Swift. The consumer builds these targets of the `Swift` component
(see [lowered-implemented-names.md](lowered-implemented-names.md), "Swift overlays that are modules the consumer imports").

## ContactsUI: the access picker

`View.contactAccessPicker(isPresented:completionHandler:)` is an iOS 18 SwiftUI API. iOS 6 has no limited contacts access, so
there is no set of contacts to extend and no picker that could do it. The overlay (`frameworks/Backports/src/ContactsUI/ContactsUI.swift`,
a SwiftUI target) declares the modifier with `@available(iOS 18.0, *)`. When `isPresented` becomes true, it writes to standard error
and the log that the access level cannot be extended, sets `isPresented` back to false, and does not call the completion handler.
A call site that guards on the iOS version never reaches it on iOS 6.

## ContactsHelper and the change history visitor

The signature of `CNChangeHistoryEvent acceptEventVisitor:` names a protocol that the SDK marks iOS 13. The lowering takes the
protocol with the implemented method (see [lowered-implemented-names.md](lowered-implemented-names.md), "Protocols").

## PDFKit: PDFView

`PDFView` is a `UIView` (`frameworks/Backports/src/PDFKit/PDFView11.m`, declared in the private header
`frameworks/Backports/src/PDFKit/RevenantPDFView.h`) over the model classes of the backport. Inside it is a `UIScrollView` subclass,
which is found among `subviews` and holds the delegate, so nothing inside depends on the scroll view's delegate. The content is the
`documentView`. The visible pages, and half a screen around them, are page views taken from a pool. A page view draws through a
`CATiledLayer` of 512 point tiles without the fade. It calls `drawPage:toContext:`, which a subclass may replace, and then draws the
highlights and `drawPagePost:toContext:`.

The layout is `RevenantPDFLayout` (`frameworks/Backports/src/PDFKit/RevenantPDFLayout.m`, Foundation and Core Graphics only, with a
host test): single page, single page continuous, two-up and two-up continuous; vertical and horizontal; `displaysAsBook`,
`displaysRTL`, `displaysPageBreaks` and `pageBreakMargins` (default `{4.75, 4, 4.75, 4}`, zero without page breaks);
`scaleFactorForSizeToFit` is fit width in the continuous modes and best fit otherwise. Defaults follow the SDK header: continuous
single page, vertical, a 50 percent grey background, `displayBox` crop box, shadows on, `autoScales` off, minimum scale 0.1 and
maximum 100. The SDK header says that assigning either limit turns `autoScales` off, and the port does the same.

The pinch and the double tap zoom about the touch point. A tap on an annotation runs its action or goes to its destination, and
posts `PDFViewAnnotationWillHitNotification` and `PDFViewAnnotationHitNotification`. A link is handed to
`PDFViewWillClickOnLink:withURL:` or opened. `PDFViewPageChangedNotification`, `PDFViewScaleChangedNotification`,
`PDFViewVisiblePagesChangedNotification` and the others are posted when the value they name changes. `currentPage` is the page at
the middle of the view, the left page of a two-up row. History (`goBack`, `goForward`) records every `goTo` call.
`highlightedSelections` and `currentSelection` draw in the colour of the selection.

`PDFDocument` has `beginFindString:withOptions:` and `cancelFindString` (one page per turn of the main queue, posting the begin,
match and end notifications, and calling the delegate), `delegate`, `isFinding` and `indexForPage:`. Its page cache is keyed by index.
`PDFPage` has `transformForBox:` and `drawWithBox:toContext:`, and serialises the drawing and the text scan of a page, because
tiles draw on several threads. `PDFViewDelegate` is emitted as a protocol, as `PDFDocumentDelegate` is.

Not provided: `usePageViewController:withViewOptions:`, `pageOverlayViewProvider`, `inMarkupMode`, `enableDataDetectors`,
`areaOfInterestForPoint:`, the iOS 16 find interaction (`findInteraction`, `isFindInteractionEnabled`), selecting text by touch, and
`PDFThumbnailView`. Find is done through `beginFindString:withOptions:`.

## PDFKit: building, editing and writing a document

`PDFPage(image:)` and `initWithImage:options:` (`frameworks/Backports/src/PDFKit/RevenantPDFImage.m`) render a one-page PDF with the
`mediaBox`, `rotation`, `upscaleIfSmaller` and `compressionQuality` options of the SDK. A smaller image is not enlarged unless asked.
An enlarged image fills the width and leaves bands above and below.

`PDFDocument` has `insertPage:atIndex:`, `removePageAtIndex:`, `exchangePageAtIndex:withPageAtIndex:`, `dataRepresentation`,
`dataRepresentationWithOptions:`, `writeToURL:` and `writeToFile:` with and without options, `copy`, `documentRef`, `version`, and typed
`documentAttributes`. `PDFPage` has `setBounds:forBox:` and a writable `rotation`. The owner and user password options write an AES-128
encrypted file with the permissions that the option names.

A document that nobody has changed returns the bytes it was opened from. A changed one is assembled by `RevenantPDFAssemble`
(`frameworks/Backports/src/PDFKit/RevenantPDFCopy.m`). It copies each page's content and resources out of the `CGPDF` objects and writes
the pages in order. The writer is `frameworks/Backports/src/PDFKit/RevenantPDFObjects.m`: an object writer with a cross-reference table,
deflated streams and the encryption dictionary. A page that is in two documents is one page object.

Not done: the write options `PDFDocumentBurnInAnnotationsOption`, `PDFDocumentSaveTextFromOCROption`,
`PDFDocumentSaveImagesAsJPEGOption` and `PDFDocumentOptimizeImagesForScreenOption` are ignored. The outline of a document is not
written again after an edit. The writer sets no `Producer` of its own.

Tests: `frameworks/Backports/tests/PDFKit/writer_test.m` reads the output back with Core Graphics and compares it with the host PDFKit.
Its run with every expectation inverted must fail. The device probe is `frameworks/Backports/tests/device_probe/pdfwriter_main.m`.

A global whose type is a typedef of a qualified type (`PDFAnnotationKey` is `NSString *const`) is declared in the generated skeleton
through a typedef and `__typeof_unqual__` of that typedef (`frameworks/Backports/tools/skeleton.lua`). So it is writable at load.
`frameworks/Backports/tests/forwarders_test.lua` covers this.

## VisionKit: the document camera

`VNDocumentCameraViewController` is a camera screen (`frameworks/Backports/src/VisionKit/VNDocumentCameraViewController.m`). An
`AVCaptureSession` with the photo preset feeds a live preview, a video data output of 420f frames and a still image output. A live frame
is reduced to the luminance of at most 320 points on the long side, and turned a quarter turn to portrait. The detector of the Vision
backport, `RevenantVisionDetectRectangles`, searches it every 0.12 s on a queue of its own. `RevenantDocumentTracker`
(`RevenantDocumentLive.c`) follows the candidate nearest the last one and outlines it on the preview. In the automatic mode it takes the
picture when the page has held still for 1.2 s. The `Auto`/`Manual` button turns that off, and the shutter takes the picture in either
mode. The flash button cycles off, auto and on.

A picture is a JPEG from the still output. `RevenantDocumentPageFromJPEG` (`RevenantDocumentScan.m`) decodes it at up to twice the size of the
page it will make, runs the detector again with the live outline as a hint, and maps the quadrilateral onto a rectangle with
`RevenantDocumentWarp.c`. That is a projective transform sampled bilinearly; the coordinates are interpolated in fixed point, to 1/256 of a
pixel, across spans of 8 pixels. The result is encoded as a JPEG of at most 2048 points on the long side. A picture without a page in it
becomes the whole frame. The page just taken shows as a thumbnail beside the shutter. `Save` carries the count, `Retake` drops the last
page, and `Cancel` asks before it discards any pages.

`VNDocumentCameraScan` returns `title` (`Scan yyyy-MM-dd HH.mm`), `pageCount` and `imageOfPageAtIndex:`. The images are decoded on demand,
and a page beyond the count answers nil. When the delegate has no `documentCameraViewControllerDidCancel:` or no
`documentCameraViewController:didFailWithError:`, the controller dismisses itself in those two cases. `Save` does the same when the delegate
has no `documentCameraViewController:didFinishWithScan:`. A device without a camera answers `isSupported` with NO. When presented, it fails
with `NSFeatureUnsupportedError`. Any other start-up failure carries the AVFoundation error.

Not provided: the review screen of the real framework (corner handles, rotate, crop, filters), localised strings, landscape, and the choice
of camera. Device probes: `frameworks/Backports/tests/device_probe/visionkit_main.m` and `visionkit_load_main.m`. Detection is checked only on
rendered pages and injected outlines. Whether it finds a real sheet in a lit room, and how the A5 autofocus works at arm's length,
is not covered by any test in the tree, and neither is the iPad 2.

## Foundation, MapKit and CoreMotion: names the Swift sources call

- `Calendar.dateComponents(in:from:)` and `Calendar.nextDate(after:matching:matchingPolicy:repeatedTimePolicy:direction:)`. The overlay's
  methods call `-componentsInTimeZone:fromDate:` and `-nextDateAfterDate:matchingComponents:options:`, which Backports implement.
  `SWIFT_OVERLAY_NAMES` in `lowered.lua` pairs them. `nextDateAfterDate:matchingComponents:options:` walks to the next period whose value
  matches the coarsest component given. It resolves a missing day of the month, a time inside a spring gap, and a repeated autumn hour by
  the matching policy and by First and Last, counted in the direction of the search. `frameworks/Backports/tests/Foundation/calendar_match_test.m`
  compares it with the host's answer across component shapes, option sets, zones and instants around transitions. Two answers of the host
  are not reproduced, because they are defects of the host and not rules: a backward weekday-ordinal search returns nil, and a backward
  day-of-month search that starts on a day with a repeated hour returns a date 28 years early. Components that the walk does not model
  (era, week year, nanosecond, day of year, a quarter outside the Gregorian calendar) take the simpler path.
- `Date.formatted(date:time:)`. The overlay has `Date.FormatStyle` with its date and time styles. The pattern comes from ICU's
  `udatpg_*` with the locale and its calendar; the exports are in the iOS 6.0 libicucore. `frameworks/Backports/tests/date_format_style_test.lua`
  compares the output with the host's.
- `Locale.Language.maximalIdentifier`, built on `uloc_addLikelySubtags`. `minimalIdentifier`, `isEquivalent(to:)` and the two `Components`
  initializers come with it. `parent`, `hasCommonParent(with:)` and `systemLanguages` are not provided, because they need CLDR parent tables
  and the list of the system's languages, which iOS 6 does not have.
- `NSAttributedString(markdown:options:baseURL:)`. The parser is `frameworks/Backports/src/Foundation/RevenantMarkdownParser.m`, a port of
  cmark-gfm 0.29; the Swift side (`AttributedString`, `MarkdownParsingOptions`) is in the overlay. `frameworks/Backports/tests/attributed_string_markdown_test.lua`
  compares the Swift side with the host's, but on the host that side calls the host's own parser, so it does not test the Backports parser.
  `frameworks/Backports/tests/markdown_parser_oracle_test.lua` checks the parser against the host's. The device probe is
  `frameworks/Backports/tests/device_probe/markdown_dump_main.m`; its output must equal `markdown_dump.expected`.
- `MKDirectionsRequest.transportType`, with `requestsAlternateRoutes`, `departureDate` and `arrivalDate`, is kept per request.
  Probe: `frameworks/Backports/tests/device_probe/map_request_main.m`.
- `CMDeviceMotion.heading`. The geometry is checked on the host against poses built from known headings, tilts and rolls. Probe:
  `frameworks/Backports/tests/device_probe/motion_heading_main.m`.

Enumerations and structures of the overlays that the SDK declares differently:

- `Locale.MeasurementSystem` is a structure in the SDK (`metric`, `us` and `uk` are static values of a string identifier). The overlay
  has the same structure. `frameworks/Backports/tests/locale_language_test.lua` compares it with the host's.
- `OSLogPrivacy` is a frozen structure in the SDK, and the overlay has the same structure: the factories `public`, `private`, `sensitive`
  and `auto`, each with a `mask:` form, and the mask specifiers `hash`, `mailname`, `mailaddr`, `mailsubj`, `mailsumm`, `mailacco`,
  `mailbox`, `mailmbup` and `mailatta`. The mail masks are iOS 15 only, as in the SDK.
  `frameworks/Backports/tests/os_log_privacy_test.lua` checks the shapes and that a mail mask outside an iOS 15 guard is refused.

## Version numbers in availability attributes

An `@available(iOS N, *)` on a Backports shim repeats the SDK's own attribute, so a program is accepted or refused for the same reason as
against the SDK. The numbers stay as numbers. The `-define-availability` names exist only in the runtime's build
(`availability(source)` in `toolchain/modules/apple/swift.lua`), and the Backports Swift modules are compiled without them. The `iOS 26.0`
declarations of `frameworks/Backports/src/Translation/TranslationSession.swift` match `Translation.swiftinterface` of the iOS 26.2 SDK.

`frameworks/ReactNative/src/expo/GlassView.swift` is upstream's `GlassView.swift` of expo-glass-effect 57.0.4, with the two changes of the recipe
patch `packages/e/expo-glass-effect/patches/glassview-ios6.patch`. Its four `#available(iOS 26.0, tvOS 26.0, macOS 26.0, *)` guard `UIGlassEffect`
and the corner configuration. On iOS 6, `isGlassEffectAvailable` is false, which ends every path before the class lookup. The per-corner radii
are the upstream code: the overlay has the `UICornerRadius` initializer (`toolchain/src/swift-runtime/overlay/UIKit/UIKitRevenant.swift`), and
`frameworks/Backports/tests/availability/glass_corner_radii.swift` typechecks the upstream lines at iOS 6.0 against the overlay.

## Limits that no device run covers

- A live heading in a north reference frame. `CMDeviceMotion` provides `xMagneticNorthZVertical` and `xTrueNorthZVertical` only after the
  phone has been moved to calibrate (`CMErrorDomain` 101 otherwise). The tag of the frame and the geometry are checked. The heading of a
  moving phone is not.
- `NSAttributedString(markdown:)` on a device. The device output of `markdown_corpus.txt` must equal the host output in
  `markdown_dump.expected`. The URL object is the exception: iOS 6's `NSURL` rejects what the host keeps, so the `NSLink` of some bare or
  host-bearing inputs differs or is absent. Examples are a no-break space, U+2003, U+3000, U+0085 or U+200B in a bare URL, a non-ASCII or
  combining character in a host, an ASCII character the host refuses in a host (`|`, `[`, `]`, `'`), a scheme that does not start with a
  letter, and a leading U+FEFF in a host. The link destinations come from the `NSURL` backport (`revenant_url_reference`), so the two sides
  read the same destination. The difference is in the `NSURL` of iOS 6. `markdown_url_dump.expected` is the host's output for the URL corpus.
- The UIMenu initializers, the CallKit, CoreMedia and PhotosUI overlays, and `INStartCallIntent` are typechecked together with the consumer
  lines and built in the runtime.
- No menu subtitle or selected image is drawn. No Live Photo, slow-motion or time-lapse asset exists on iOS 6.1.3, so those subtypes stay clear.
- The `AVAudioPlayer` hint is verified on one device and one release only.
- The WebKit members compile and typecheck at armv7 against the lowered SDK, and the codec, the error mapping and the overlay have host tests.
  `callAsyncJavaScript` and `createWebArchiveData` have not run in a page. The engine's `webArchive`
  (`frameworks/Backports/src/WebKit/RevenantWebEngine.h`) is read from its header, not observed.
- `PDFView` has a host test for its layout and compiles for armv7. No device run covers the tiles, scrolling, pinch and tap
  handling; `frameworks/Backports/tests/device_probe/pdfview_main.m` is not built or run on a device.
