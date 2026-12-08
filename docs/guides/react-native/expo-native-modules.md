# Expo native modules built for iOS 6

Each Expo module is a recipe in `packages/e/<name>/`, with its iOS 6 patches in `packages/e/<name>/patches/`. The host
compiles the modules into the one Swift module `ExpoAppModules`. The status of each module is its row in
[the coverage table](../../reference/react-native/coverage.md).

## Modules of the Paseo application

| Module | Removed or replaced | Why | What JS gets |
| --- | --- | --- | --- |
| expo-file-system | iOS 13/14 gates; `FileHandle(forReadingFrom:)`; `volumeAvailableCapacityForImportantUsage` | not in iOS 6 | handles are opened by path; `FileHandleBackports.swift` maps `read(upToCount:)`, `write(contentsOf:)`, `offset()`, `seekToEnd()` onto the refined Backports members; free space uses `volumeAvailableCapacityKey` |
| expo-document-picker | nothing; type names renamed (collision inside `ExpoAppModules`) | name collision | the module as published |
| expo-image-manipulator | nothing; `ImageFormat` renamed `ManipulatorImageFormat` | name collision | the module as published |
| expo-image | AVIF and SVG coders, HEIC coder, Apple WebP codec, SF Symbol effects and transitions, Live Text | the frameworks (CoreSVG, Symbols, VisionKit) or codecs do not exist on iOS 6 | `enableLiveTextInteraction` and SF Symbol effects log "needs iOS 16/17; this iOS has none" and do nothing visible; AVIF and SVG sources fail to decode and raise the image `onError` event; WebP decodes through SDWebImageWebPCoder (libwebp 1.6.0) |
| expo-camera | VisionKit scanner, `import Vision` symbology conversion, video codec enumeration, `NotificationCenter.notifications` | VisionKit and Vision are iOS 11/13; the async notification stream is iOS 15 | `isModernBarcodeScannerAvailable` is `false`; `launchScanner` throws `CameraScannerUnavailableException`; `getAvailableVideoCodecs` returns `[]`; a requested codec rejects with `CameraRecordingException`; `CameraView` barcodes scan through ZXingObjC (QR, 1D, PDF417) |

## Modules with no or light changes

| Module | Removed or replaced | Why | What JS gets |
| --- | --- | --- | --- |
| expo-secure-store | LocalAuthentication, `SecAccessControl`, the passcode-bound keychain class | iOS 8 | `canUseBiometricAuthentication` is `false`; `requireAuthentication: true` and `WHEN_PASSCODE_SET_THIS_DEVICE_ONLY` reject with an exception that names iOS 8; the rest is SecItem as upstream |
| expo-network | `NWPathMonitor` (Network.framework) | iOS 12 | the state comes from `SCNetworkReachability`: `WIFI`, `CELLULAR` or `NONE`; `ETHERNET` and `UNKNOWN` never appear; `isInternetReachable` equals `isConnected`, as upstream |
| expo-device | Mac Catalyst and iOS-app-on-Mac checks | iOS 13, 14 | the module as published, with the model names of the devices iOS 6 runs on added |
| expo-store-review | `SKStoreReviewController`, window scenes | iOS 10.3, 13 | `isAvailableAsync` is `false` and there is no native `requestReview`, so the JavaScript opens the store page by URL |
| expo-brightness, expo-linear-gradient | nothing | `UIScreen` brightness and `CAGradientLayer` exist on iOS 6 | the modules as published |
| expo-web-browser | `SFSafariViewController`, `ASWebAuthenticationSession`; `PresentationStyle` renamed `WebBrowserPresentationStyle` | iOS 9, iOS 12; name collision inside `ExpoAppModules` | `openBrowserAsync` opens the URL in Safari and resolves `{type: "opened"}`; the style options are accepted and ignored; `dismissBrowser` raises "no web browser to dismiss"; `openAuthSessionAsync` rejects naming iOS 12 |
| expo-blur | `UIVisualEffectView` | iOS 8 | a Core Image Gaussian blur of a snapshot of the window behind the view, with a white or black tint; in the background the view releases its OpenGL context and draws nothing |
| expo-screen-orientation | trait collections, window scenes, `requestGeometryUpdate`, the safe-area notch test; the `RNSScreenWindowTraits` protocol is declared in Swift | iOS 8, 13, 16, 11 | the status-bar orientation and the size classes of the device idiom (iPhone: portrait regular/compact, landscape compact/compact); the host's orientation mask is the intersection of every subscriber's answer and, with no subscriber answering, the Info.plist orientations, as `ExpoAppDelegateSubscriberManager.swift` in expo-modules-core does |

## Messaging, sensors and location

| Module | Removed or replaced | Why | What JS gets |
| --- | --- | --- | --- |
| expo-mail-composer | `UIAdaptivePresentationControllerDelegate`, the `presentationController` hook; the iOS 7 attachments are guarded; four names that collide inside `ExpoAppModules` are renamed | iOS 8, 13; attachments are an iOS 7 MessageUI API; the shared Swift module has one namespace | `isAvailableAsync` and `composeAsync` use `MFMailComposeViewController.canSendMail` and the compose sheet, both present on iOS 6; a request with attachments rejects with an exception that names iOS 7; interactive sheet dismissal is absent |
| expo-sms | the unused `UniformTypeIdentifiers` import; the iOS 7 MMS attachments are guarded | the framework is iOS 14; attachments are an iOS 7 MessageUI API | `isAvailableAsync` and `sendSMSAsync` use `MFMessageComposeViewController.canSendText` and the compose sheet, both present on iOS 6; a request with attachments rejects with an exception that names iOS 7 |
| expo-print | `WKWebView` and `WebKit`; `URLSession`; the iOS 7 and 8 printer options; the iOS 7 `NSData` base64 method; one colliding exception name | WKWebView and URLSession are iOS 8 and 7 and WebKit is not linked in the Hermes host; specific-printer printing and printer selection are iOS 8 | HTML is rendered to PDF by `UIMarkupTextPrintFormatter` and drawn through `UIPrintPageRenderer` (iOS 4.2); http URIs are fetched with `NSURLConnection` and, as upstream, a response that is not HTTP 200 gives no data; `print` shows `UIPrintInteractionController` on iOS 6; `selectPrinter` and a `printerUrl` reject with an exception that names iOS 8; `base64` uses a small encoder on iOS 6 |
| expo-sensors | nothing; `CMPedometer` and `CMAltimeter` come from the CoreMotion backport (`CoreMotionBackports`, linked by the host) | both classes are iOS 8 | the module as published: accelerometer, gyroscope, magnetometer and device motion use `CMMotionManager` (iOS 4); Pedometer and Barometer call the backport classes |
| expo-cellular | nothing; the `CTRadioAccessTechnology*` constants and the per-service radio lookup come from the CoreTelephony backport (`CoreTelephonyBackports`, linked by the host) | the constants are iOS 7, the per-service property iOS 12 | the module as published: `getCellularGenerationAsync` maps the radio technology to 2G, 3G or 4G as upstream |
| expo-location | `CLLocation.ellipsoidalAltitude` replaced by `altitude` (EXLocation.m, Geocoder.swift) | `ellipsoidalAltitude` is iOS 15 | the services as published on `CLLocationManager` and `CLGeocoder`, with the later CoreLocation calls from the CoreLocation backport; the altitude is the iOS 6 `altitude`; background location and geofencing run through expo-task-manager |
| expo-task-manager | nothing; the package's `Tests/` folder is left out of the host build, and the `UMAppLoader` pod it imports comes from the `unimodules-app-loader` recipe | the tests import `ExpoModulesTestCore`, which the host does not carry | the module as published; background fetch (iOS 7) and BGTask are absent on iOS 6, so a fetch task is never woken by the system and tasks run in the foreground or the `beginBackgroundTaskWithExpirationHandler` window |
| expo-video-thumbnails | three exception classes renamed (`VideoThumbnails…`) | their names collide with expo-image-manipulator's inside the shared Swift module | `getThumbnail` grabs a frame with `AVAssetImageGenerator` and saves a JPEG, all iOS 4 APIs |

## Speech, symbols and video

| Module | Removed or replaced | Why | What JS gets |
| --- | --- | --- | --- |
| expo-speech | nothing; the speech classes and the voice-by-identifier initializer come from the AVFoundation backport | AVSpeechSynthesizer and its voice API are iOS 7, absent from the iOS 6 cache; the backport speaks through VoiceServices' VSSpeechSynthesizer | the module as published; voice identifiers come from a hard-coded 22-entry table |
| expo-symbols | nothing; `UIImage(systemName:)` and the four configuration factories come from the Backports' UIKit glyph renderer | SF Symbols are iOS 13; the backport's `RevenantSymbolGlyphs.h` holds the glyph set and implements the factories over it | monochrome renders as a tinted template; multicolor stays monochrome for a glyph set with no colour layers; hierarchical uses the label-opacity steps of `UIColorDynamic.m` as an approximation; palette cycles the given colours per painted path |
| expo-video | `ContentType` and `MediaInfo` renamed with the module's prefix; iOS 15 async `load` calls replaced by the iOS 4 properties; the iOS 26 variant path falls back to the legacy HLS parser; fullscreen and picture-in-picture callbacks carry their real availability | the two type names collide inside ExpoAppModules; the async load API is iOS 15; no fullscreen or PiP presentation triggers those callbacks on iOS 6 | player, playlist and thumbnails use the backed AVFoundation and AVKit APIs; loading requests complete through the iOS 6 request and track selection uses the iOS 5 selectors. Six properties are stored without effect: configuredTimeOffsetFromLive, audiovisualBackgroundPlaybackPolicy, showsTimecodes, AVRoutePickerView.prioritizesVideoDevices, canStartPictureInPictureAutomaticallyFromInline and preferredForwardBufferDuration (playback buffering is unchanged). With no contentInformationRequest on iOS 6 the upstream onResponseReceived and onError side effects are not delivered, and the route picker's end event is not delivered on iPhone |

## Calendar, contacts and media library

| Module | Removed or replaced | Why | What JS gets |
| --- | --- | --- | --- |
| expo-calendar | nothing; `MissingCurrentViewControllerException` renamed `CalendarMissingCurrentViewControllerException` | the name collides with expo-sharing's inside the shared Swift module `ExpoAppModules` | the module as published: EventKit (`EKEventStore`, `EKEvent`, `EKCalendar`) and the EventKitUI event and edit view controllers are present on iOS 6; the iOS 17 write-only permission branches are behind `#available` and are not taken |
| expo-contacts | `Image` renamed `ContactImageRecord`; three exceptions colliding with expo-file-system renamed; the ContactsUI form and picker sources are not built | the first two are name collisions inside `ExpoAppModules`; `CNContactViewController` and `CNContactPickerViewController` are iOS 9 and have no backport yet | contact data operations through the Contacts backport; `presentFormAsync`, `presentContactPickerAsync` and the other form functions are absent until a ContactsUI backport over `ABPersonViewController`, `ABNewPersonViewController` and `ABPeoplePickerNavigationController` exists |
| expo-media-library | nothing removed; `AssetInfo`, `MediaType`, `PermissionsModuleNotFoundException` and the three permission requester classes renamed with an `ExpoML` prefix | their names collide with expo-image-picker's inside the shared Swift module `ExpoAppModules` | the module as published against the Photos backport over AssetsLibrary: moments are not available on iOS 6; `getMomentsAsync` returns the synced event albums. The Photos change-details extensions resolve through the backported `swiftPhotos` runtime |

## Modules that carry a MessageUI or Photos limit

The rows above list what each module needs from iOS 7 and later. The limits that remain on iOS 6:

- expo-secure-store: the keychain answers `errSecInteractionNotAllowed` for every write on the devices checked;
  see [Security on iOS 6](../../reference/backports/Security/README.md).
- expo-contacts: the ContactsUI functions are absent until their backport exists.
- expo-media-library: audio assets and the phone behaviour are not verified.

## SVG and AVIF

- SVG: not supported. SDWebImageSVGCoder renders through CoreSVG, which iOS 6 does not have. A different renderer
  would be a new port, not a patch of expo-image.
- AVIF: not supported. libavif with dav1d and libyuv would be needed, and none of the three is packaged. Until then
  AVIF is removed and fails loudly as above.

## Pods

`sdwebimage 5.21.7`, `sdwebimage-webp 0.14.6` and `zxingobjc 3.6.4` are packages under `packages/s` and `packages/z`.
`isolate.lua` adds the `add_requires` lines only for the modules in `RN_EXPO_REAL` that use them (`POD_REQUIRES`);
`isolate.lua build` fails with "make the copy again" when a copy predates that. `src/expo/xmake.lua` writes each pod's
module map and flags into `build/expo-core/implicit.rsp`.

## The application's own modules

An application that has an Expo module of its own, outside the SDK, names its package in the `modules` list of its
`host.json` (`frameworks/ReactNative/examples/paseo/host.json` for Paseo). The host compiles it as published, from the
application's `node_modules`. The module's `expo-module.config.json` may name its Swift classes under `apple` or under
`ios`; the provider reads both.

What the module needs from iOS 7 and later comes from the Backports, not from a patch of the application.
`@getpaseo/expo-two-way-audio` needs `AVAudioEngine`, which `AVFoundationBackports` supplies, so the application's
Backports library list holds `AVFoundationBackports`, `CoreMediaBackports` and `AccelerateBackports`. Without
`AVFoundationBackports` in the list the module's `AVAudioFormat` is nil on iOS 6 and `initialize` answers `false`.
Only a name that collides inside the shared Swift module is renamed (`MicrophonePermissionRequester.swift`, in
`frameworks/ReactNative/src/expo/xmake.lua`).

The microphone path is verified only with the microphone permission granted: a denied permission gives chunks of
zeros with zero level events. Whether the speaker plays the tone is not checked.

## How to check

`./xmakew l -P . frameworks/ReactNative/tools/coverage.lua` regenerates `docs/reference/react-native/coverage.md`.
`frameworks/ReactNative/tests/coverage_test.lua` and `frameworks/ReactNative/tests/isolate_test.lua` check the rules.
On the phone, the probe of `host_install.lua window` reports each module's registration and exports.
