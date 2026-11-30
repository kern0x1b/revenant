# Backports: members that do not do what the real API does

Audit of `frameworks/Backports/src` and `toolchain/src/swift-runtime/overlay`, written 2026-10-27 on branch `work/stub-audit`. It is an audit only: no code was changed, nothing was built, and the device-only items below are not verified.

Legend: `B/` is `frameworks/Backports/src/`; `O/` is `toolchain/src/swift-runtime/overlay/`. Telegram paths are from [Telegram-iOS](https://github.com/TelegramMessenger/Telegram-iOS) at tag `release-13.0.0` (read-only grep). Cat is the category and Size is S, M or L (both defined below).

## Scope and method

- Read: the files the scans flagged in `B/` and `O/`, and the body of each member a row cites, except where the row says it was not read.
- Scans, kept in scratch and not committed: a constant-return and empty-body scan of every member (1172 rows: 903 constant, 269 empty, over 686 selectors); the Swift `@available` lines (22 in `B/`, 4 in `O/`); the say-once call sites; and the refusal strings (`ENOTSUP`, `errSecUnimplemented`, `kAudio_UnimplementedError`, `NSFeatureUnsupportedError`, `VNErrorUnsupportedRequest`, `revenant_unsupported`, "not implemented").
- Telegram use: a grep for each selector or class name, then the matching line read. Word matches were noisy, so a row says "yes" only where the call itself was read. Where a guard around the call was read, the row says so.
- Real behaviour: each member's real behaviour is taken from the public Apple reference for that member, as the auditor knows it. It was not fetched in this pass. Check it against the SDK header before a fix.
- Owner rule applied: no iOS 6 gap is acceptable unless hardware absent on the A5 (iPhone 4S, iPad 2) makes the behaviour impossible. Where a behaviour can be reproduced, the Fix column says how.

Categories:

- F: fails or refuses (the error is invented, or refused by design).
- E: no effect (an empty body, or a value stored and never read).
- C: a constant or approximate answer where the real system computes a value.
- S: say-once (accepted, logged once, no effect).
- A: an `@available` gate hides a backported member from an iOS 6 target.
- H: hardware-justified (the honest answer, reproduced only where possible).
- D: a doc claim to correct.

Sizes: S is under a day; M is a few days, including a device test; L is a week or more, or waits on an owner decision.

## Counts

| Category | Telegram-used | Not Telegram | Total |
|---|---:|---:|---:|
| F | 7 | 4 | 11 |
| E | 7 | 5 | 12 |
| C | 8 | 9 | 17 |
| S | 4 | 2 | 6 |
| A | 2 | 1 | 3 |
| H | 3 | 3 | 6 |
| D | 0 | 1 | 1 |
| Total | 31 | 25 | 56 |

| Size | Telegram-used | Not Telegram | Total |
|---|---:|---:|---:|
| S | 9 | 11 | 20 |
| M | 10 | 7 | 17 |
| L | 12 | 7 | 19 |

## Top 15 (Telegram-used, by what a user sees)

1. T20 `UIFindInteraction`: no find bar, no matches, nothing to move between (E, L).
2. T01 `selectionChanged`: no selection haptic (E, S).
3. T19 `setOverrideUserInterfaceStyle`: the dark override is stored and never drawn (S, L).
4. T12 `inheritedAnimationDuration` is always 0 (C, M).
5. T11 `textInputMode` is nil (C, M).
6. T18 `usesInterfaceType` is an approximation, and Telegram's cellular decision reads it (C, M).
7. T13 `PHChange.hasMoves` was NO, and the moves were never enumerated (C, M); fixed, see the T13 row.
8. T02 `addPresentedHandler:` never calls the block (E, S).
9. T21 alternate icon: refused with `NSFeatureUnsupportedError` (F, L).
10. T23 Sign in with Apple: completes with an error (F, L).
11. T27 speech recogniser: `initWithLocale:` is nil and authorisation is refused (F, L).
12. T22 HEVC and AV1: no software decode path (H, L).
13. T24 device passcode: refused with an invented message (F, L).
14. T10 `leadingBarButtonGroups`: stored, never shown (S, M).
15. T30 `PresentationIntent`: gated to iOS 15 in the overlay (A, L).

The top 15 are ranked by how visible the gap is to a Telegram user, not by row order.

## Telegram-used members (30)

Sorted by size: S, then M, then L.

| ID | Where | Member | Now | Real API (Apple reference) | Telegram 13.0.0 | Cat | Size | Fix |
|---|---|---|---|---|---|---|---|---|
| T01 | B/UIKit/UISelectionFeedbackGenerator.m:5-7 | `selectionChanged` | empty; no tick | plays the selection tick (UISelectionFeedbackGenerator) | yes, submodules/Display/Source/HapticFeedback.swift:21-22 | E | S | skipped by the coordinator, no code change. Source: the coordinator's note says UIFeedbackGenerator does nothing on hardware without a Taptic Engine, and calls that Apple's documented behaviour on the A5. The iOS 26.2 SDK headers (UIFeedbackGenerator.h, UISelectionFeedbackGenerator.h) contain no such wording, so the claim is not confirmed from the SDK. NOT measured on device: no device run was possible, so this row does not say measured |
| T02 | B/Metal/RevenantMetalDrawable.m:59-61 | `addPresentedHandler:` | empty; the block is never called | calls the block after the drawable is presented, with the drawable (MTLDrawable) | yes, submodules/TelegramCallsUI/Sources/MetalVideoRenderingView.swift:647 | E | S | fixed: the block is kept (copied into an array, as `addObject:`) and called once with the drawable after `present` has presented the renderbuffer and released the device (B/Metal/RevenantMetalDrawable.m). Verified: the SDK declaration and the body are checked by `backports/ios6members`, and the file compiles for armv7 iOS 6.0. Run on device (iPhone 4S, iOS 6.1.3, probe `frameworks/Backports/tests/device_probe`, 2026-10-27): the handler runs once, with the drawable, during `present`. iOS 6 has no Apple Metal, so the expected behaviour is Metal's documented contract, checked on the backport's GLES path. Whether Telegram waits on it is not verified |
| T03 | B/StoreKit/AppStore.swift:5-9 | `AppStore.showManageSubscriptions(in:)` | `@MainActor`, `async`, `throws`; opens `prefs:root=STORE` and returns, and throws `URLError(.unsupportedURL)` when the system refuses the URL | presents the subscriptions sheet in the scene and returns when it is dismissed (AppStore) | yes, submodules/TelegramUI/Sources/AppDelegate.swift:939 | A | S | fixed: the overlay `swiftStoreKit` is built with `-import-underlying-module`, so `import StoreKit` finds `AppStore` and still re-exports the SDK's StoreKit. The sheet cannot be reproduced; the body opens the Settings pane for iTunes & App Stores, which an iPhone 4S on iOS 6.1.3 shows for `prefs:root=STORE` (the iOS 6.1.3 cache holds no subscriptions URL for the App Store). The page behind the Apple ID is not measured (airplane mode). See reference/backports/StoreKit/README.md |
| T04 | B/UIKit/UIPanGestureRecognizer+ScrollTypes134.m:10-20 | `allowedScrollTypesMask` | stored per recogniser; say-once when non-zero | limits the pan to scroll types: wheel, trackpad, touch (UIPanGestureRecognizer, iOS 13.4) | yes, submodules/ItemListUI/Sources/Items/ItemListEditableItem.swift:17; submodules/Display/Source/Navigation/NavigationModalContainer.swift:103 | S | S | kept: say-once. The backport filters no pan, so a touch pan is not blocked by the mask here; the SDK header gives no default for allowedScrollTypesMask. Not measured on device |
| T05 | B/UIKit/UIHoverGestureRecognizer.m:11-21 | `UIHoverGestureRecognizer` | say-once; `touchesBegan:` sets the state to failed, so it never recognises | recognises a pointer hovering over the view (UIHoverGestureRecognizer) | yes, submodules/TelegramUI/Components/ContextControllerImpl/Sources/ContextControllerImpl.swift:372 | S | S | kept: say-once; the verdict is hardware (see Hardware claims). Not measured on device |
| T06 | B/UIKit/UIPencilInteraction12.m:10-18 | `+preferredTapAction`, `+prefersPencilOnlyDrawing` | constant: ignore, and NO; the delegate is stored and never called | the user's double-tap action, and the delegate callbacks (UIPencilInteraction) | yes, submodules/DrawingUI/Sources/DrawingView.swift:171 | C | S | kept: no Apple Pencil on A5 hardware. Not measured on device |
| T07 | B/AVFoundation/AVCaptureSession+ApplicationAudioSession7.m:27-29 | `-automaticallyConfiguresApplicationAudioSession` | constant NO; setting YES says once (:24, :35) | when YES, the session configures the shared audio session (AVCaptureSession) | yes, sets NO: submodules/Camera/CameraLegacy/Sources/LegacyCamera.swift:740; submodules/Camera/CameraNeo/Sources/CameraNeo.swift:97 | C | S | kept: Telegram sets NO, and no caller in this audit needs the YES path, which would need the audio session configured. Not measured on device |
| T08 | B/CoreMotion/CMMotionActivityManager.m:5-7 | `+isActivityAvailable` | NO | YES only where the motion coprocessor (M7) exists (CMMotionActivityManager) | yes, submodules/LegacyComponents/Sources/TGNavigationBar.m:152; submodules/LegacyComponents/Sources/TGModernGalleryDefaultInterfaceView.m:51 | H | S | kept: NO, since the motion coprocessor is absent on A5. The activity handlers were not read in this pass. Not measured on device |
| T09 | B/AVFoundation/AVCaptureMultiCamSession13.m:5-12 | `+isMultiCamSupported`; `-init` raises `NSInternalInconsistencyException` | NO; init raises | YES only on hardware that runs two cameras at once (AVCaptureMultiCamSession) | yes, submodules/Camera/CameraLegacy/Sources/LegacyCameraImpl.swift:8; submodules/Camera/CameraNeo/Sources/NeoCameraImpl.swift:10 | H | S | kept: NO, and Telegram checks the answer before it creates the session. Not measured on device |
| T10 | B/UIKit/UITextInputAssistantItem.m:7-8, 37-46 | `leadingBarButtonGroups`, `trailingBarButtonGroups` | stored; say-once at :7; the groups are never shown | the groups in the keyboard's shortcut bar; iPad shows that bar above the software keyboard too (verify on iPad) | yes, submodules/AttachmentTextInputPanelNode/Sources/AttachmentTextInputPanelNode.swift:745; submodules/TelegramUI/Components/Wallet/WalletSendScreen/Sources/WalletSendAmountField.swift:373 | S | M | fixed, iPad only: the groups' items are shown in a UIToolbar that becomes the owning text field's or text view's `inputAccessoryView` (above the software keyboard) when that view has no accessory of its own; the owner is kept per assistant item (B/UIKit/UITextInputAssistantItem.m). The say-once is removed. Verified: the file compiles for armv7 iOS 6.0. Not run or measured on an iPad, and the bar's layout is not the iPad shortcuts bar |
| T11 | B/UIKit/UIResponder+TextInput7.m:7-10 | `-textInputMode` | nil | the keyboard's current input mode; Telegram reads its `primaryLanguage` (UIResponder, textInputMode) | yes, submodules/AttachmentTextInputPanelNode/Sources/AttachmentTextInputPanelNode.swift:338 (15 files mention `textInputMode`) | C | M | fixed: `-textInputMode` returns `+[UITextInputMode currentInputMode]`, the mode the iOS 6 keyboard reports (B/UIKit/UIResponder+TextInput7.m). iOS 6.1.3 UIKit has the `UITextInputMode` class with `+currentInputMode` and `-primaryLanguage` (dyld shared cache strings). Verified: the header needles and the body are checked by `backports/ios6members`, and the file compiles for armv7 iOS 6.0. Run on device (same probe): `textInputMode` is the object `+currentInputMode` returns, with the same primary language (`ru-RU` on that phone, the phone's own keyboard, not a fixed value); a per-app override is not kept |
| T12 | B/UIKit/UIView+KeyframeAnimation7.m:91-93 | `+inheritedAnimationDuration` | constant 0 | the duration of the animation block in progress, 0 outside one (UIView, inheritedAnimationDuration) | yes, submodules/Display/Source/NativeWindowHostView.swift:271 | C | M | fixed: `RevenantAnimationDurationInherited` answers from a per-thread stack (B/UIKit/RevenantAnimationDuration.m) that the animate entry points and begin/set/commit swizzles push and pop (B/UIKit/UIView+InheritedAnimationDuration9.m; keyframes push in B/UIKit/UIView+KeyframeAnimation7.m). Verified: host test `UIKitBackports_animation_duration_test` (stack logic, 10 checks plus the negative run); the swizzled UIKit entry points are compile-checked for armv7 iOS 6.0 only. Run on device (same probe, iPhone 4S, iOS 6.1.3): 0.5 in an `animateWithDuration` block, 0.25 in a nested one, 0.5 restored after it, 0.4 in keyframes, 0.3 between begin and commit, and 0 outside any animation. The SDK marks `inheritedAnimationDuration` iOS 9.0 (UIView.h:356); the probe cannot show the iOS 6 absence because the category adds the method, so no native value is compared |
| T13 | B/Photos/PHChange8.m:222-229 | `-hasMoves`, `-enumerateMovesWithBlock:` | NO; empty block | the moves between two fetch results (PHChange, hasMoves) | yes, submodules/LegacyComponents/Sources/TGMediaAssetFetchResultChange.m:42-47; submodules/LegacyComponents/Sources/TGMediaAssetsUtils.m:162 | C | M | fixed: the change details stay incremental when the order changes (the `ordered` test is gone); the moves are the common items outside the longest increasing subsequence of their before indexes (B/Photos/RevenantPhotoMoves.c, used by B/Photos/PHChange8.m), and `hasMoves` and `enumerateMovesWithBlock:` report them as (from = before index, to = after index). Verified: host test `PhotosBackports_photo_moves_test` (2005 checks; the move count equals the definition, the shared items outside the largest subset that keeps their order, for 2000 random changes, plus the rotation and reversal by hand; the expectations do not come from the host's NSOrderedCollectionDifference, whose inferred moves differ between macOS 26 and 27 for array literals); PHChange8.m compiles for armv7 iOS 6.0. The Photos glue is not run against a library on device |
| T14 | B/UIKit/UITextInputTraits11.m:44-46 (inside a macro) | `-passwordRules` | stored; nothing reads it | the rules that drive the strong-password generator (UITextInputTraits, passwordRules) | yes, submodules/PasswordSetupUI/Sources/TwoFactorAuthDataInputScreen.swift:1102 | E | M | kept: a documented no-op. The strong-password generator is system UI, which the backport cannot drive, and the rules are not enforced here; an app that checks them does so in its own validation |
| T15 | B/UIKit/UITextField+ContentType.m:5-13; B/UIKit/UISearchBar+ContentType.m:5-13; B/UIKit/UITextView+ContentType.m:5-13; B/UIKit/RevenantTextContentType.m:6-20 | `-textContentType` | stored on the object; no keyboard or AutoFill effect | the AutoFill suggestion and the keyboard type (UITextContentType) | yes, submodules/CodeInputView/Sources/CodeInputView.swift:148 (`.oneTimeCode`); submodules/PasswordSetupUI/Sources/TwoFactorAuthDataInputScreen.swift:1095 (`.username`); 11 files in all | E | M | fixed: `textContentType` sets the keyboard type when the app left it at the default (`oneTimeCode` gives the number pad, `emailAddress` the email keyboard, `URL` the URL keyboard, `telephoneNumber` the phone pad) (B/UIKit/RevenantTextContentType.m). The AutoFill suggestion itself is system UI. Run on device (iPhone 4S, iOS 6.1.3, probe `frameworks/Backports/tests/device_probe`, 2026-10-27): the number pad for `oneTimeCode`, the value read back, and an explicit keyboard type kept |
| T16 | B/UIKit/UIListContentProperties.m:298-306 | `-allowsDefaultTighteningForTruncation` (on UIListContentProperties) | stored; no layout effect | the NSParagraphStyle property that tightens text before truncation (NSParagraphStyle) | yes, submodules/Pasteboard/Sources/Pasteboard.swift:89 sets the NSParagraphStyle property | E | M | fixed for the NSParagraphStyle property: it reads NO by default, as the SDK header says (it read YES), and a copy keeps the value. The category's `+load` had been skipped, because the category itself defines `lineBreakStrategy`; its guard is now the iOS 9 version. Device probe run 3 checks both (30 PASS, 0 FAIL). Tightening is implemented in the label's text drawing (B/UIKit/UILabel+Tightening9.m swizzles `drawTextInRect:` on iOS 6; the kern is spread over the gaps of a single truncated line, by at most 0.05 em per gap; the arithmetic is in B/UIKit/RevenantTightening.m). It applies when the label's `allowsDefaultTighteningForTruncation` is set or the paragraph style at index 0 allows it. Verified: host test `UIKitBackports_tightening_test` (default and negative); device probe on iPhone4,1 (iOS 6.1.3): the label-property path passes 3 checks (a line that fits is drawn instead of the truncated one, an overflow over the cap truncates as without tightening). Open: the NSParagraphStyle path tightens, but its render differs from the label-property render (2444 of 425x30 pixels, worst channel delta 234), so that device check fails and the cause is not found. The list configuration's own accessor (UIListContentProperties) still lays out no text |
| T17 | B/SceneKit/SCNView.m:420-428 | `-isJitteringEnabled` | stored; the accumulation is approximated (crutch C20) | jittered frames accumulated for antialiasing (SCNView, jitteringEnabled) | yes, submodules/TelegramUI/Components/Premium/PremiumStarComponent/Sources/PremiumStarComponent.swift:144, 772 | C | M | open: the accumulation is approximated (C20). Apple's output for jittered frames does not exist on iOS 6, so the comparison is between the same view with jittering off and on, not against Apple. The comparison is built as `BackportsSceneKitProbe` (tests/device_probe/main.m under REVENANT_PROBE_SCENEKIT): it snapshots a still plane with jittering off and on and compares the edge pixels and the centre, then turns the plane and checks that the first frame is one sample with no blend of the old angle. It is not run yet: it links SceneKitBackports, and the Backports libraries on the phone in /usr/lib/revenant are older builds that the run would replace, which needs the owner's confirmation first. C20 stays until that run is recorded |
| T18 | B/Network/NWPathMonitor.swift:34-36 | `NWPath.usesInterfaceType(_:)` | derived from status, expense and interface names (approximation) | true when the path uses the interface type (NWPath, usesInterfaceType) | yes, submodules/Reachability/Sources/Reachability.swift:105, 123 (the cellular decision) | C | M | fixed on main and merged here (83202ac07): `usesInterfaceType` answers for the default route's interface, read from the routing table (B/Network/NWPathMonitor.swift: `sysctl` NET_RT_DUMP, the route with a gateway and a zero destination). The type is that interface's kernel type (NWInterface.swift). This branch's UDP-probe version was dropped in the merge, so the mapping test and path print it added are gone too. Verified: `backports/networkpath` passes on the merged tree; it compares the backport's path with the real NWPathMonitor on this Mac. On the iPhone 4S (iOS 6.1.3, same probe) the real reachability flags for the default route are reachable and not WWAN, and `en0` (ifi_type 6) and `pdp_ip0` are up, so Wi-Fi is the expected interface. The Swift backport itself was not run on the phone (no Swift app here), and cellular was not measured |
| T19 | B/UIKit/UIView+iOS13.m:15-18 | `-setOverrideUserInterfaceStyle:` | stored; say-once "dark-override"; nothing restyles | forces the view's trait collection to dark (UIView, overrideUserInterfaceStyle, iOS 13) | yes, submodules/LegacyMediaPickerUI/Sources/LegacyICloudFilePicker.swift:16; submodules/WebUI/Sources/WebAppController.swift:306 | S | L | a trait override that every control honours is a large restyle; the say-once is honest until then |
| T20 | B/UIKit/UIFindInteraction.m:80-114 | `presentFindNavigatorShowingReplace:`, `findNext`, `findPrevious`, `updateResultCount` | stores the session and a visible flag; draws no navigator; the three methods are empty | shows the find bar, counts the matches and moves between them (UIFindInteraction) | yes, submodules/BrowserUI/Sources/BrowserWebContent.swift:638, 653 | E | L | a find bar and a search over the page content; where the search runs (WebKit side or the app) is not decided |
| T21 | B/UIKit/UIApplication+AlternateIcon.m:5-84 | `-supportsAlternateIcons`, `-alternateIconName`, `-setAlternateIconName:completionHandler:` | NO; nil; the completion gets `NSFeatureUnsupportedError` (NSCocoaErrorDomain) | changes the Home Screen icon with a system alert, and reports the current one (UIApplication, iOS 10.3) | yes, submodules/TelegramUI/Sources/AppDelegate.swift:1022 (set); submodules/SettingsUI/Sources/Themes/ThemeSettingsController.swift:527-528 and submodules/TelegramUpdateUI/Sources/UpdateInfoController.swift:128 (read) | F | L | SpringBoard owns the icon. The app side stores the choice in `/var/mobile/Library/Caches/org.revenant.alticon` (mode 0700, owned by mobile). `-supportsAlternateIcons` is YES only when the bundle declares alternate icons and `/Library/MobileSubstrate/DynamicLibraries/revenant-alticon.dylib` is installed. The tweak is its own package and nothing makes the app depend on it, so it can be absent; then the setter completes with `NSFeatureUnsupportedError`. The tweak swaps the image from `__loadIconImage:format:scale:` only when the alternate's pixel size equals the original's for that format; other formats keep the original. Limits: (1) the tweak uses private SpringBoard API: SBApplicationController (sharedInstance, applicationsWithBundleIdentifier:, path), SBIconModel (sharedInstance, leafIcons), SBApplicationIcon (applicationBundleID, reloadIconImage, and `__loadIconImage:format:scale:` swizzled with method_setImplementation). No public API changes a SpringBoard icon. (2) Not measured here: whether those names exist on the iOS 6.0 SpringBoard (no 6.0 inventory is cached locally), and which pixel size each icon format draws. Verified here: that the three members are implemented (uikit_test), and that both files compile and link for armv7 (the `revenant-alticon` and `UIKitBackports` builds); nothing was run on an emulator or device. Pending, to be run on the emulator and device: the SpringBoard restart check, the icon picture on the Home Screen, the live refresh and change alert on a running SpringBoard, and the iPhone 4S |
| T22 | B/VideoToolbox/VTIsHardwareDecodeSupported11_0.m:17-20; docs/explanation/backports-open-members.md:114 | `VTIsHardwareDecodeSupported` | false for every codec but H.264, so HEVC and AV1 report NO | true when the hardware decoder exists (VideoToolbox, VTIsHardwareDecodeSupported) | yes, submodules/MediaPlayer/Sources/MediaDataReader.swift:9; submodules/MediaPlayer/Sources/ChunkMediaPlayerV2.swift:10 (AV1) | H, D | L | the NO is true for the A5; the gap is the missing software path, which the doc calls "no by design" (open-members:114). A software decoder reproduces playback |
| T23 | B/AuthenticationServices/ASAuthorizationController.m:41-45 | `-performRequests` | completes with an error through `revenant_complete` (by design: there is no Apple ID service) | runs Sign in with Apple and returns a credential (AuthenticationServices, ASAuthorizationController) | yes, submodules/SettingsUI/Sources/Privacy and Security/LoginEmailSetupController.swift:13; 4 more files | F | L | needs Apple's identity service, which is not hardware; keep the refusal and document it, or decide otherwise |
| T24 | B/LocalAuthentication/LAContext.m:46-66 | `-canEvaluatePolicy:error:` (through `revenant_errorForPolicy:`) | policy 1 (biometrics): `LAErrorBiometryNotAvailable`; policy 2 (device passcode): `LAErrorNotInteractive` with the invented text "Displaying the required authentication user interface is forbidden."; any other policy raises (:56-57) | reports whether the policy can be evaluated (LocalAuthentication, LAContext) | yes, submodules/LocalAuth/Sources/LocalAuth.swift:88 (device-owner policy); submodules/SettingsUI/Sources/Privacy and Security/PasscodeOptionsController.swift:349 and PasscodeOptionsScreen.swift:227 (biometrics) | F, H | L | biometrics: honest on A5 (no Touch ID). Passcode: the refusal and its text are invented; the device-passcode screen is system UI that an iOS 6 app cannot call |
| T25 | B/Vision/Vision130.m:100; B/Vision/VNHandlers.m:170-178 | `VNRecognizeTextRequest` | refused with `VNErrorUnsupportedRequest` ("is not supported on this release") | finds and reads text in an image (Vision, VNRecognizeTextRequest, iOS 13) | yes, submodules/ImageContentAnalysis/Sources/ImageContentAnalysis.swift:307 (Telegram gates it on iOS 13) | F | L | an OCR engine; not hardware (crutch C25 lists the request class as open) |
| T26 | B/Vision/Vision130.m:72; B/Vision/VNHandlers.m:170-178 | `VNClassifyImageRequest` | refused with `VNErrorUnsupportedRequest` | classifies an image with Apple's model (Vision, VNClassifyImageRequest, iOS 13) | yes, submodules/TelegramUI/Components/MediaEditor/Sources/ImageObjectClassification.swift:26 | F | L | a classifier model; a data and engine decision, not hardware |
| T27 | B/Speech/SFSpeechRecognizer.m:21-24, 36-39 | `+requestAuthorization:`; `-initWithLocale:` | the request stores a flag and answers Restricted without a prompt; `initWithLocale:` returns nil | builds a recogniser for a locale and asks the user (Speech, SFSpeechRecognizer) | yes, submodules/Media/LocalAudioTranscription/Sources/LocalAudioTranscription.swift:18-44 (handles nil) | F | L | an offline recogniser; iOS 6 ships no speech engine. Not hardware, and a large item |
| T28 | B/Speech/SFSpeechAudioBufferRecognitionRequest.m:11-21 | `-appendAudioPCMBuffer:`, `-appendAudioSampleBuffer:`, `-endAudio` | empty; the audio is dropped | feeds audio into the recognition task and ends the input (Speech, SFSpeechAudioBufferRecognitionRequest) | not grepped for these selectors; LocalAudioTranscription.swift:18-44 uses the recogniser | E | L | depends on T27 |
| T29 | B/Speech/SFSpeechRecognizer.m:9-19; B/Speech/SFSpeechRecognitionTask.m:7-15 | `+supportedLocales` (empty set); `+authorizationStatus` (Restricted after a request, else NotDetermined); `isFinishing`, `isCancelled` (NO) | constants | the locales the engine supports; the authorisation status; the task's state (Speech) | yes, submodules/Media/LocalAudioTranscription/Sources/LocalAudioTranscription.swift:18-44 | C | L | follows T27; with an engine these become computed |
| T30 | O/Foundation/PresentationIntent.swift:239, 281, 314, 336 | four members gated `@available(iOS 15.0, macOS 12.0, *)` | hidden from an iOS 6 target; the docs list the lowering as an open gap | Markdown presentation intents on attributed strings (Foundation, PresentationIntent, iOS 15) | yes, submodules/BrowserUI/Sources/BrowserMarkdown.swift:8-9 (attribute keys) | A | L | open: the four `@available(iOS 15.0, macOS 12.0, *)` gates stay, as main has them (merged in 83202ac07). The lowered headers keep `API_AVAILABLE(ios(15))` on the class `NSPresentationIntent`. An armv7-apple-ios6.0 typecheck of the overlay against the lowered SDK (a VFS built from the iOS 26.2 SDK, with the built Swift 6.4 compiler) fails with "'__NSPresentationIntent' is only available in iOS 15.0 or newer" when the gates are removed, and passes with them. So the members stay hidden from iOS 6 Swift code, the same as UIMenuElement's iOS 13 gate. The class is already flat-bound (flat_classes.lua) and its guard table names the four lines, so the symbol resolves through the Backports image at runtime; the open step is the Swift visibility, which needs the class's availability lowered in the lowered headers. Not attempted here. Verified: `backports/presentation` passes (macOS round trip of chains up to depth 3). Not run on device. Telegram's own availability check around the read was not read |

## Not Telegram-used members (25)

Sorted by size: S, then M, then L.

| ID | Where | Member | Now | Real API (Apple reference) | Telegram 13.0.0 | Cat | Size | Fix |
|---|---|---|---|---|---|---|---|---|
| N01 | B/CoreSpotlight/CSSearchableIndex.m:275-277 | `+isIndexingAvailable` | YES, always | whether the system indexes searchable items (CSSearchableIndex) | no; the class is used (SpotlightContacts.swift:43, 102, 175), this member is not | C | S | fixed: YES only when the index's own store directory is writable, which is the condition for `indexSearchableItems:` to persist anything (B/CoreSpotlight/CSSearchableIndex.m). The private SPSpotlightManager was not used for this, because the store is the indexing path and the manager is optional. Compile-checked for armv7 iOS 6.0; not run on device |
| N02 | B/Metal/RevenantMetalDrawable.m:32-35 | `-drawableID` | 0 for every drawable | a unique ID per drawable (MTLDrawable, drawableID) | no | C | S | fixed: each drawable takes the next value of a process-wide counter when it is created (B/Metal/RevenantMetalDrawable.m). Verified: `backports/ios6members` checks the source; compiled for armv7 iOS 6.0. Run on device (same probe): `drawableID` is set (> 0) on the drawable; uniqueness across drawables is not checked on the phone |
| N03 | B/Metal/RevenantMetalDrawable.m:63-66 | `-presentedTime` | 0 | the time the drawable was presented (MTLDrawable, presentedTime) | no; submodules/TelegramUI/Components/CoreList/CoreListDemo/PipelineDepthProbe.swift:16 is a comment | C | S | fixed: `present` records `CACurrentMediaTime()` after the renderbuffer is presented, and `presentedTime` returns it (0 until then) (B/Metal/RevenantMetalDrawable.m). Verified: `backports/ios6members` checks the source; compiled for armv7 iOS 6.0. Run on device (same probe): `presentedTime` is set after `present`. The timebase against Apple's presentedTime is not measured |
| N04 | B/Metal/MTLHeap10.m:197; B/Metal/RevenantMetalBuffer.m:92 | `-setPurgeableState:` | NO, in a BOOL return | returns the previous MTLPurgeableState (MTLResource, setPurgeableState:) | no | C | S | fixed: `setPurgeableState:` returns `MTLPurgeableState` (the SDK's type, not BOOL) with the previous state, starting at NonVolatile, and stores the new one unless it is KeepCurrent (B/Metal/MTLHeap10.m, B/Metal/RevenantMetalBuffer.m). The memory side is still ignored. Verified: compiled for armv7 iOS 6.0; the SDK declaration is in MTLResource.h and MTLHeap.h. Run on device (same probe): the first call returns NonVolatile, and KeepCurrent returns the state set before it, on the backport's own Metal (see the note on T02) |
| N05 | B/GameplayKit/GKComponentSystem.m:22-30, 44-46 | `-updateWithDeltaTime:`, `-didAddToEntity`, `-willRemoveFromEntity`, `-encodeWithCoder:` | empty | updates each component with the time step; the entity hooks; archives the components (GKComponentSystem) | no | E | S | not a defect, no code change: the lines the row cites are the GKComponent base hooks, which the SDK header says subclasses override (GKComponent.h:31-44), so an empty base is Apple's behaviour. The loops the row describes are present: GKEntity's update at B/GameplayKit/GKComponentSystem.m:159-164 (matching GKEntity.h's "Updates each component") and GKComponentSystem's at :237-242 |
| N06 | B/AppIntents/Spotlight.swift:150-156 | `NSUserActivity.appEntityIdentifier` | gated `@available(iOS 8.0, *)` at :150, so hidden from iOS 6 | the entity identifier an app attaches to an activity (NSUserActivity, appEntityIdentifier) | no (0 files) | A | S | fixed: the extension is gated `@available(iOS 6.0, *)` at :150 (B/AppIntents/Spotlight.swift), so the property is visible on iOS 6. Verified: the AppIntents argv of CI check 41207675148 replayed for armv7 iOS 6.0 with the lowered VFS compiles with 0 errors; without the VFS the same gate fails with `'NSUserActivity' is only available in iOS 8.0 or newer` at Spotlight.swift:151, so the overlay is what lowers the class. That check's log has no NSUserActivity diagnostic (its only error is the Spatial redeclaration), so the earlier reading of it as a rejection of the iOS 6.0 gate was wrong. Not run on device |
| N07 | docs/explanation/webkit/network.md:39 | doc claim: iOS 6 "has no root store" for OpenSSL, so its verification stays off | the same paragraph says SecTrust checks against the system store | say what SecTrust reads, and why OpenSSL stays off | n/a (WebKit path) | D | S | fixed: the paragraph now says iOS 6 keeps its roots in the system trust store that SecTrust reads (the names TrustStoreContains and TrustStoreForDomain are in the iOS 6.1.3 shared cache), and that OpenSSL is not pointed at it. No code change. Not run on device |
| N08 | B/Metal/RevenantMetalDevice.m:88-95 | `-supportsFeatureSet:`, `-supportsFamily:` | NO | YES for each feature set and GPU family the device has (MTLDevice, supportsFamily:) | vendored ffmpeg only (pass 1), not the app | H | S | kept: the GLES 2 hardware (SGX543) has no Metal family, so NO is the answer. Not measured on device |
| N09 | B/PassKit/PKPaymentAuthorizationController10.m:11-25; B/PassKit/PKPaymentAuthorizationViewController8.m:11-14 | `+canMakePayments`, `+canMakePaymentsUsingNetworks:` (both overloads) | NO | YES when the device can pay with cards (PKPaymentAuthorizationController) | no; submodules/AppLock/Sources/AppLock.swift:265, 290 test the class only; payments in submodules/InAppPurchaseManager use the StoreKit queue | H | S | kept: no NFC secure element on A5 devices. Not measured on device |
| N10 | B/CoreMotion/CMPedometer.m:40-54; B/CoreMotion/CMAltimeter.m:20-22 | `-queryPedometerDataFromDate:...`, `-startPedometerUpdatesFromDate:...`, `-startPedometerEventUpdatesWithHandler:`, `-startRelativeAltitudeUpdatesToQueue:withHandler:` | empty; the handler is never called, so the caller waits | calls the handler with data or an error (CoreMotion, CMPedometer) | no (0 files for both) | E | S | fixed: each handler is called once, asynchronously (main queue, or the given operation queue for the altimeter), with nil data and `CMErrorNotAvailable` in CMErrorDomain. That covers the absolute-altitude start too, which had the same empty body. Steps from the accelerometer would be a separate L item. Compile-checked for armv7 iOS 6.0; not run on device |
| N11 | B/UIKit/UIPointerInteraction.m:44-49; B/UIKit/UIPreviewInteraction.m:32; B/UIKit/UIScribbleInteraction.m:11, 33, 43, 79, 89 | `-invalidate`, `-willMoveToView:`, `-cancelInteraction`, `+isPencilInputExpected`, `-isHandlingWriting` | empty bodies and NO | pointer, Force Touch and Scribble hardware features (UIPointerInteraction, UIPreviewInteraction, UIScribbleInteraction) | no (UIPointerInteraction is commented out in Telegram) | H | S | kept: no pointer, no pressure sensor, no Apple Pencil on A5. Not measured on device |
| N12 | B/SceneKit/SCNView.m:584-592 | `-debugOptions`, `-setDebugOptions:` | stored; nothing draws | draws the chosen debug overlays (SCNView, SCNDebugOptions) | no (0 files) | E | M | open: nothing is drawn. The wireframe and statistics would be a GLES pass of their own, not done here |
| N13 | B/SceneKit/SCNView.m:605-615 | `-usesReverseZ` | always NO; setting YES says once | reverse-Z depth (SCNView, usesReverseZ) | no | S | M | open: OpenGL ES 2.0 has no clip control, so a projection and a greater depth test would reproduce it; not done here, and not verified on device |
| N14 | B/SceneKit/SCNView.m:466-474 | `-sceneTime`, `-setSceneTime:` | the scene clock read at wall time (approximation, C18) | the scene's time, which stops when paused (SCNView, sceneTime) | no (0 files) | C | M | the pause is in place: `setPlaying:` holds the time (RevenantSCNClock; `tests/SceneKit/clock_test.m` runs on the host, 12 checks, 0 failures). Open: the clock follows wall time while playing; C18 stays open |
| N15 | B/UIKit/UIView+iOS13.m:32-40 | `+modifyAnimationsWithRepeatCount:autoreverses:animations:` | sets a global repeat count and autoreverse that outlives the block; say-once | applies the repeat count only to the animations in the block (UIView, iOS 13) | no (0 files) | S | M | fixed: the block sets the repeat count and autoreverse of the enclosing group, and puts the caller's values back when it returns, in a `@finally`. The group stack (B/UIKit/RevenantAnimationDuration.m) records the repeat count and autoreverse of each group, and the setters are swizzled to record them (B/UIKit/UIView+InheritedAnimationDuration9.m); a nested group starts with UIKit's defaults. Verified: host test `UIKitBackports_animation_duration_test` (defaults, a nested group not inheriting, pop restores; the negative run fails); device probe on iPhone4,1 (iOS 6.1.3): the method exists, the block's animation has count 5 with autoreverse, and the change after the block has count 3 without it (3 PASS) |
| N16 | B/AVFoundation/AVAudioUnit.m:46-50 | `-loadAudioUnitPresetAtURL:error:` | returns NO with `kAudio_UnimplementedError` (NSOSStatusErrorDomain) | loads a preset file into the unit (AVAudioUnit) | no (0 files) | F | M | fixed: the preset plist is read (`RevenantAudioUnitReadPreset`, B/AVFoundation/RevenantAudioUnitPreset.m), and its dictionary is set as the unit's `kAudioUnitProperty_ClassInfo` (`RevenantAudioUnitApplyPreset`). A unit the engine has not attached yet keeps the preset and applies it when the engine attaches it (AVAudioUnit.m). Read errors are the file system's and the plist parser's; a set the unit refuses is an NSOSStatusErrorDomain error with its status. Verified: host test `AVFoundationBackports_audio_preset_test` on macOS (Apple's delay unit: a 1.5 s delay time written to a preset file and applied to a new unit reads back 1.5 s; a missing file and a non-dictionary plist are refused; the negative run fails as designed). The iOS 6 build compiles AVAudioUnit.m and the helper for armv7. Not run on the phone, and the attach-time apply is not exercised by any run yet |
| N17 | B/Network/NWListener.swift:40-41; B/Network/NWConnection.swift:133 | `NWListener` start; `NWConnection` server side | ENOTSUP when TLS has no server identity | the TLS error the identity check reports (Network, NWListener); the exact error is not verified | no; submodules/TelegramCore/Sources/Network/NetworkFrameworkTcpConnectionInterface.swift:140-147 uses `NWParameters(tls: nil)` | F | M | server-side SecureTransport on iOS 6 takes an identity; ENOTSUP is invented |
| N18 | B/Metal/RevenantMetalDrawable.m:49-57 | `-presentAtTime:`, `-presentAfterMinimumDuration:` | present now; the time is ignored | present at the time, and not before the minimum duration (MTLDrawable) | no (presentAtTime is not used) | E | M | fixed for `presentAtTime:`: the present runs on the main queue at the time, and never before it (device probe run 3: 3 PASS checks). `presentAfterMinimumDuration:` is fixed too: the layer keeps the time of its last presentation (an associated object set by `present`), and the drawable presents at that time plus the duration. Device probe on iPhone4,1 (iOS 6.1.3): it does not present at once after a previous presentation, and it presents no earlier than the duration after it (2 PASS) |
| N26 | O/UIKit/UIKitRevenant.swift (`corners(topLeftRadius:...)`); B/UIKit/UICornerConfiguration.m (`UICornerConfiguration`, `UICornerRadius`) | was: `UICornerConfiguration.corners(topLeftRadius:topRightRadius:bottomLeftRadius:bottomRightRadius:)` trapped (`preconditionFailure`); `corners(radius:)` had no member on iOS 6 | per-corner radii of a view's corner configuration (UICornerConfiguration, configurationWithTopLeftRadius:topRightRadius:bottomLeftRadius:bottomRightRadius:, UICornerConfiguration.h:26) | yes, submodules/TelegramUI/Components/GlassBackgroundComponent/Sources/GlassBackgroundComponent.swift:427 calls the per-corner form only inside `if #available(iOS 26.0, *)`, with a CAShapeLayer fallback below; prototypes/ContextMenuMorph/Sources/App.swift:83 calls `corners(radius:)` | F | M | fixed: every factory, the concentric radius, `UIView.cornerConfiguration` and `effectiveRadiusForCorner:` are implemented (per-corner radii by a CAShapeLayer mask with CSS-style radius fitting, in B/UIKit/RevenantCornerPath.c; the geometry is tested against an analytic oracle in tests/UIKit/corner_path_test.m), the members are in the lowered member list, and the overlay carries no release mark. Behaviour and limits: docs/reference/backports/UIKit/CornerConfiguration.md. Paseo-app and Expo were not searched in this change |
| N19 | B/UIKit/UIContextMenuInteraction.m:19, 233; B/UIKit/UIControl+Menus14.m:167-186 | `previewViewController` (nil); `willMoveToView:` (empty); the delegate callbacks (nil or empty) | no menu is ever presented | presents the context menu and its preview (UIContextMenuInteraction, iOS 13) | no (prototype doc only) | C | L | deferred: depends on UIMenu, which is another worker's (UIMenuElement is skipped in this brief) |
| N20 | B/UIKit/UIEditMenuInteraction.m:26, 42, 46, 50; B/UIKit/UITextView+EditMenu16.m:10, 14; B/UIKit/UITextField+EditMenu16.m:10, 14 | `dismissMenu`, `reloadVisibleMenu`, `updateVisibleMenuPositionAnimated:`, the will-present and will-dismiss callbacks | empty; no menu appears | shows the edit menu over the text (UIEditMenuInteraction, iOS 16) | no (docs only) | E | L | deferred: depends on UIMenu, skipped in this brief |
| N21 | B/UIKit/UIFieldBehavior.m:528-537 | `-childBehaviors` (empty array); `-addChildBehavior:`, `-removeChildBehavior:` | empty | field behaviours with child behaviours (UIFieldBehavior, iOS 9) | no (0 files) | C | L | open: needs a dynamics engine behind the behaviour; not done |
| N22 | B/SceneKit/SCNPhysicsWorld.m:83-103 | ray and contact tests (empty arrays); `-updateCollisionPairs` (empty) | no hits and no contacts | ray and contact tests over the bodies (SCNPhysicsWorld) | no (0 files) | C | L | open: needs a physics engine behind the bodies; not done |
| N23 | B/ReplayKit/RPScreenRecorder.m:24, 34, 45 | `-isRecording` (NO); `-cameraPreviewView` (nil); `-discardRecordingWithHandler:` (empty) | never records | records the screen (ReplayKit, RPScreenRecorder, iOS 9) | no (0 files) | C | L | open: a recorder needs the GLES frames of the app captured; not done |
| N24 | B/BackgroundTasks/BGTaskScheduler.m:66-75 | `-submitTaskRequest:error:` | always NO, with NotPermitted or Unavailable | queues the task for the system to run later (BGTaskScheduler, iOS 13) | no (plist keys only) | F | L | kept: iOS 6 has no scheduler to queue into; the codes are honest. The cancel methods at :77-83 are consistent with nothing stored |
| N25 | B/SceneKit/SCNView.m:594-603, 646-650 | `-overlaySKScene`, `-setOverlaySKScene:`, `-audioEnvironmentNode` | raise through `revenant_unsupported` | the SpriteKit overlay and the 3D audio environment (SCNView) | no (0 files) | F | L | kept: the overlay needs SpriteKit (an iOS 7 API); the audio node needs a 3D mixer; the raise stays. docs/explanation/backports-open-members.md:359 lists them |

## Hardware claims (H and D)

| Claim | Where | A5 hardware | Verdict |
|---|---|---|---|
| Apple Pencil double-tap; Scribble | T06 (B/UIKit/UIPencilInteraction12.m:10-18); N11 (B/UIKit/UIScribbleInteraction.m) | none | honest; not reproducible |
| Pointer and hover | T05 (B/UIKit/UIHoverGestureRecognizer.m:11-21); N11 (B/UIKit/UIPointerInteraction.m:44-49) | none (touch only) | honest; not reproducible |
| Force Touch (3D Touch) | N11 (B/UIKit/UIPreviewInteraction.m:32) | no pressure sensor | honest |
| Scroll wheel, trackpad | T04 (B/UIKit/UIPanGestureRecognizer+ScrollTypes134.m) | none | honest; the touch pan must still work |
| Motion coprocessor (activity) | T08 (B/CoreMotion/CMMotionActivityManager.m:5-7) | M7 absent | honest NO |
| Barometer (altimeter) | N10 (B/CoreMotion/CMAltimeter.m:5-7) | absent | honest NO; the handler must still answer |
| Pedometer | N10 (B/CoreMotion/CMPedometer.m:40-54) | M7 absent | the handler must answer; steps from the accelerometer would be an L item |
| Two cameras at once | T09 (B/AVFoundation/AVCaptureMultiCamSession13.m:5-12) | Apple's requirement is newer hardware | honest NO |
| NFC | B/CoreNFC/NFCReaderSession.m:92-94 (`NFCNDEFReaderSession`; body not read) | no NFC on A5 | honest; body not checked |
| ARKit | B/ARKit/ARSession.m:66-97 (body not read) | ARKit needs newer hardware | honest; body not checked |
| Metal GPU families | N08 (B/Metal/RevenantMetalDevice.m:88-95) | GLES 2 only (SGX543) | honest NO |
| Touch ID | T24 (B/LocalAuthentication/LAContext.m:61-66, policy 1) | no Touch ID | honest; the passcode half is F |
| PassKit payments | N09 (B/PassKit/PKPaymentAuthorizationController10.m:11-25) | no NFC secure element | honest NO |
| HEVC and AV1 hardware decode | T22; docs/explanation/backports-open-members.md:114 (D) | no hardware decoder for them | the NO is true; the doc's "no by design" is the gap, since a software decoder reproduces playback |
| Keyboard shortcut bar | T10 | partly: the iPad hardware keyboard | not hardware for the software keyboard (verify on iPad) |

A grep of `docs/` for hardware-limit phrases ("hardware limit", "iOS 6 lacks", "not available on iOS 6", "no hardware", "A5 has no") found one such claim, at `docs/explanation/backports-open-members.md:114`. The wider `hardware` grep was not read in full.

## Swift and overlay gates

| Where | Gate | Member hidden from iOS 6 | Telegram | Verdict |
|---|---|---|---|---|
| B/StoreKit/AppStore.swift:5 | iOS 15.0 | `AppStore.showManageSubscriptions(in:)` | yes, submodules/TelegramUI/Sources/AppDelegate.swift:939 | fixed, T03 |
| B/AppIntents/Spotlight.swift:150 | iOS 6.0 | `NSUserActivity.appEntityIdentifier` | no | fixed, N06 |
| O/Foundation/PresentationIntent.swift:239, 281, 314, 336 | iOS 15.0, macOS 12.0 | four PresentationIntent members | yes, submodules/BrowserUI/Sources/BrowserMarkdown.swift:8-9 | gap, T30 |
| B/RealityKit/ARView.swift:148, 177 | unavailable | `init?(coder:)` with a fatal error | no | not verified (below) |
| B/AppIntents/Entity.swift:148 | unavailable | transient entity, made by the app | no | by design; no gap |
| B/Network/NWProtocolTLS.swift:123 | macOS 10.12 | nothing on iOS | no | no effect on iOS 6 |
| B/Spatial/*.swift (16 lines) | deprecated | none hidden | no | no gap |

The 22 Swift `@available` lines in `B/` are the 22 above (AppStore 1, Entity 1, NWProtocolTLS 1, Spotlight 1, ARView 2, Spatial 16). The overlay has 4.

## Refusals (F rows)

Every row here refuses or raises. The list gives the error each one returns.

- T21 alternate icon: `NSFeatureUnsupportedError` (NSCocoaErrorDomain), set, nil and NO for the rest.
- T23 Sign in with Apple: `revenant_error` in the completion, by design.
- T24 LAContext: `LAErrorNotInteractive` (policy 2, invented text), `LAErrorBiometryNotAvailable` (policy 1), and a raise for any other policy.
- T25 `VNRecognizeTextRequest` and T26 `VNClassifyImageRequest`: `VNErrorUnsupportedRequest`.
- T27 speech: `initWithLocale:` returns nil; `requestAuthorization:` answers Restricted.
- T09 `AVCaptureMultiCamSession` init: raises `NSInternalInconsistencyException` (H).
- N16 `loadAudioUnitPresetAtURL:error:`: `kAudio_UnimplementedError`.
- N17 NWListener and NWConnection: `ENOTSUP`.
- N24 `BGTaskScheduler submitTaskRequest:error:`: `NotPermitted` or `Unavailable`.
- N25 `overlaySKScene`, `setOverlaySKScene:` and `audioEnvironmentNode`: raise through `revenant_unsupported`.

The refusals in `B/Security` (SecAccessControl, SecKey, SharedWebCredentials) are skipped by the brief and are not in this table.

## Reviewed, not findings

- `B/Contacts/CNChangeHistoryEvent13.m`: the base visitor and encoder are empty, and that is an abstract base. The subclasses implement them.
- `B/AVKit/AVPictureInPictureController.m:60-63`: `+isPictureInPictureSupported` answers YES because the in-app picture-in-picture window is implemented (pan, double-tap close). The honest limit is that there is no system-wide picture-in-picture.
- `B/Metal/RevenantMetalDrawable.m:37-47` (`present`) is real. The `endEncoding` no-ops in `MTLComputeCommandEncoder8.m` and `MTLBlitCommandEncoder8.m` are correct, because the GLES dispatch runs synchronously (`MTLComputeCommandEncoder8.m:153-176`).
- `B/UIKit/UIFeedbackGenerator.m:44-46`: `prepare` is empty, and that is a hint. The impact and notification generators are implemented.
- `B/BackgroundTasks/BGTaskScheduler.m:77-83`: the cancel methods are empty, which is consistent with nothing being stored.
- `B/AVFoundation/AVAudioUnit.m:53-54`: the base `revenant_applyPendingParameters` is empty; the effect class at `:83-85` overrides it.
- `B/Metal/RevenantMetalDevice.m:68-86`: `isLowPower`, `isHeadless`, `isRemovable` and `hasUnifiedMemory` are fixed per hardware. `supportsTextureSampleCount:` is computed.
- `B/Photos/PHChange8.m`: insertions, removals, changes and moves are implemented (T13).
- `B/Contacts/CNChangeHistory*`: the visitor dispatch is implemented.
- The `willMoveToView:` and `traitCollectionDidChange:` hooks, and the `UIPresentationController` hooks, are empty defaults.
- Metal debug markers and optimisation hints are no-ops with no observable effect.
- Telegram's own gates: `VNRecognizeTextRequest` sits behind `#available(iOS 13.0)` (`ImageContentAnalysis.swift:307`), and `VNDetectRectanglesRequest` behind `@available(iOS 11.0)` (`PGRectangleDetector.m:306-310`). The rectangle request is implemented (`B/Vision/VNHandlers.m:170, 280`), so it is not a finding.
- `accessibilityIgnoresInvertColors` (24 Telegram files): iOS 6 has no Smart Invert, so no effect is the true answer. Its body was not read.

## Open gaps

Found while linking the engine. Not blocking the engine.

- **IOSurface constants.** `frameworks/Backports/src/IOSurface/IOSurface11_0.m` defines 7 of the 15 `IOSurface` constants that WebCore imports, and all 22 functions. The 8 it lacks are `kIOSurfaceAllocSize`, `kIOSurfaceElementHeight`, `kIOSurfacePlaneBytesPerRow`, `kIOSurfacePlaneHeight`, `kIOSurfacePlaneInfo`, `kIOSurfacePlaneOffset`, `kIOSurfacePlaneSize` and `kIOSurfacePlaneWidth`. Their string values are `IOSurface` plus the suffix, as the 6.1.3 image holds them (`strings` of the extracted image). The engine does not need them from the backport: WebCore links the private IOSurface image directly (`IOSURFACE_LIBRARY` in `frameworks/WebKit/src/compat/stubs/IOSurfacePrivate.tbd`), and that image exports all of them on 6.0 and 6.1.3. The gap matters only to a native app that imports one of the 8 through the backport. The fix is a constant per name in `IOSurface11_0.m`, when a native app needs it.

## Not verified

- The constant scan covers 1172 rows (903 constant, 269 empty). The rows in this table were read individually. The remaining 235 non-UIKit, non-AV, non-Metal constants (`rest.txt` in scratch) were not classified one by one.
- `O/RealityKit`: `ARView.swift:148, 177` mark `init?(coder:)` unavailable with a fatal error. Whether Apple's `ARView` has that initialiser is not checked.
- `B/UniformTypeIdentifiers/UTType.swift:328-335`: `encode(to:)` writes the identifier string, and `decode` accepts either form. An earlier pass recorded that the SDK writes an object with an internal index, but the claim could not be found in `docs/` or `frameworks/Backports/` (a grep for "internal index" returned nothing). Check the SDK's encoding before changing either side.
- NSTextContentManager15.m (TextKit 2, partly stubbed) was not read in this pass. Telegram's `ChatInputTextNode.swift:32` uses an `NSTextLayoutManager` subclass, and that path is gated to iOS 16 (pass 1).
- `B/Metal/MTLBlitCommandEncoder8.m:60, 65, 80, 125, 129`: NSLog refusals for texture channel counts, region sizes, pixel formats and array slices. They were read in pass 1 and not classified.
- `B/ARKit/ARSession.m:66-97` and `B/CoreNFC/NFCReaderSession.m:92-94`: the verdict is hardware, but the bodies were not read in this pass.
- `B/CoreMotion/CMMotionActivityManager.m` and `CMAltimeter.m`: only the availability constants were read. The handlers are not checked, except that `CMPedometer` and `CMAltimeter` were read as empty.
- Telegram use was matched on the selector or class name. Guards around the call were read only where the table says so.
- `B/Network/NWPathMonitor.swift`: read in pass 1 only.
- The Telegram `supportsFamily` call (N08) is in vendored ffmpeg, from pass 1, not the app.
- Telegram's `AVCaptureSession` audio-session setter: the YES path was not checked against Telegram.
- Every device-only item (haptics, LAContext, CoreMotion, Speech, Vision, the picture-in-picture window) is untested on hardware.

## Skipped by brief

- SecAccessControl (`B/Security/SecAccessControl8.m:13-14`).
- SecKeyCopyExternalRepresentation (`B/Security/SecKey100.m:198-212`, errSecUnimplemented at :208).
- Shared web credentials (`B/Security/SharedWebCredentials8.m:15-16`).
- Secure Enclave.
- The os_log fallback.
- UIMenuElement. Its skip is why N19 and N20 depend on another worker's work.
- WebKit document-start work.

## Say-once call sites

Each call site of `revenant_say_once_for`, `revenant_menus_say_once` or `revenant_say_once`, with the first string literal on its line. That literal is the key, unless the line builds the key or passes it in; where the line has no literal, the cell reads `(no literal)`. The three helper definitions are left out.

| Call site | First string literal on the line |
|---|---|
| frameworks/Backports/src/AVFoundation/AVCaptureConnection+CameraIntrinsics11.m:20 | @"AVCaptureConnection.cameraIntrinsicMatrixDeliveryEnabled" |
| frameworks/Backports/src/AVFoundation/AVCaptureSession+ApplicationAudioSession7.m:24 | (no literal) |
| frameworks/Backports/src/AVFoundation/AVCaptureSession+ApplicationAudioSession7.m:35 | (no literal) |
| frameworks/Backports/src/Accessibility/RevenantBrailleMap.m:50 | @"AXBrailleMap.presentImage" |
| frameworks/Backports/src/Accessibility/RevenantChartDescriptors.m:629 | @"AXLiveAudioGraph.start" |
| frameworks/Backports/src/Accessibility/RevenantChartDescriptors.m:636 | @"AXLiveAudioGraph.updateValue" |
| frameworks/Backports/src/Accessibility/RevenantChartDescriptors.m:643 | @"AXLiveAudioGraph.stop" |
| frameworks/Backports/src/HealthKit/RevenantHKStore.m:18 | (no literal) |
| frameworks/Backports/src/JavaScriptCore/JSCAPI18.m:10 | @"JavaScriptCore.JSGlobalContextSetInspectable" |
| frameworks/Backports/src/JavaScriptCore/JSCAPI8.m:10 | @"JavaScriptCore.JSGlobalContextSetName" |
| frameworks/Backports/src/JavaScriptCore/JSCAPI8.m:19 | @"JavaScriptCore.JSGlobalContextCopyName" |
| frameworks/Backports/src/MessageUI/MFMailComposeViewController11.m:14 | @"MFMailComposeViewController.insertCollaborationItemProvider:completionHandler:" |
| frameworks/Backports/src/MessageUI/MFMessageComposeViewController7.m:111 | @"MFMessageComposeViewController.insertCollaborationItemProvider:" |
| frameworks/Backports/src/NotificationCenter/NCWidgetController.m:22 | @"NCWidgetController.setHasContent:forWidgetWithBundleIdentifier:" |
| frameworks/Backports/src/OpenGLES/EAGLContextMultiThreaded.m:103 | @"EAGLContext.multiThreaded" |
| frameworks/Backports/src/ReplayKit/RPScreenRecorder.m:18 | @"ReplayKit.RPScreenRecorder.available" |
| frameworks/Backports/src/SceneKit/RevenantSCNAnimation.m:190 | @"scenekit member speed" |
| frameworks/Backports/src/SceneKit/RevenantSCNAnimation.m:191 | @"scenekit member timeOffset" |
| frameworks/Backports/src/SceneKit/RevenantSCNAnimation.m:192 | @"scenekit member repeatDuration" |
| frameworks/Backports/src/SceneKit/RevenantSCNAnimation.m:194 | @"scenekit member fillMode" |
| frameworks/Backports/src/SceneKit/RevenantSCNAnimation.m:198 | @"scenekit member cumulative" |
| frameworks/Backports/src/SceneKit/RevenantSCNAnimation.m:199 | @"scenekit member valueFunction" |
| frameworks/Backports/src/SceneKit/RevenantSCNAnimation.m:203 | @"scenekit member group child duration" |
| frameworks/Backports/src/SceneKit/RevenantSCNAnimation.m:212 | @"scenekit animation class" |
| frameworks/Backports/src/SceneKit/RevenantSCNAnimation.m:324 | @"scenekit animation " |
| frameworks/Backports/src/SceneKit/RevenantSCNAnimation.m:331 | @"scenekit keypath " |
| frameworks/Backports/src/SceneKit/RevenantSCNRenderer.m:1008 | @"scenekit %p %@" |
| frameworks/Backports/src/SceneKit/RevenantSCNRenderer.m:1285 | @"scenekit lights %p" |
| frameworks/Backports/src/SceneKit/RevenantSCNRenderer.m:734 | @"linear textures" |
| frameworks/Backports/src/SceneKit/SCNPhysicsWorld.m:6 | @"SCNPhysicsWorld" |
| frameworks/Backports/src/SceneKit/SCNView.m:150 | @"scenekit drawable" |
| frameworks/Backports/src/SceneKit/SCNView.m:613 | @"scenekit reverse z" |
| frameworks/Backports/src/SceneKit/SCNView.m:87 | @"scenekit no context" |
| frameworks/Backports/src/UIKit/NSLayoutManager+Text13.m:18 | @"default-hyphenation" |
| frameworks/Backports/src/UIKit/NSLayoutManager+Text7.m:102 | @"glyph-font-substitution" |
| frameworks/Backports/src/UIKit/NSParagraphStyle+Text15.m:14 | @"default-hyphenation" |
| frameworks/Backports/src/UIKit/RevenantBarAppearance.m:208 | (no literal) |
| frameworks/Backports/src/UIKit/UIAccessibility13.m:35 | @"voice-control" |
| frameworks/Backports/src/UIKit/UIApplication+Scenes.m:6 | (no literal) |
| frameworks/Backports/src/UIKit/UIApplication+Scenes.m:62 | @"scene-refresh" |
| frameworks/Backports/src/UIKit/UICollectionView+SelectionFocus14.m:17 | @"collection-selection-follows-focus" |
| frameworks/Backports/src/UIKit/UIContextMenuInteraction.m:286 | @"sheet" |
| frameworks/Backports/src/UIKit/UIEditMenuInteraction.m:34 | @"edit-menu" |
| frameworks/Backports/src/UIKit/UIEditMenuInteraction.m:39 | @"edit-menu-present" |
| frameworks/Backports/src/UIKit/UIHoverGestureRecognizer.m:14 | @"hover-recognizer" |
| frameworks/Backports/src/UIKit/UIImage+Symbols.m:27 | @"symbol" |
| frameworks/Backports/src/UIKit/UILabel+LineBreakStrategy14.m:19 | @"line-break-strategy" |
| frameworks/Backports/src/UIKit/UIMenuSystem.m:41 | @"rebuild" |
| frameworks/Backports/src/UIKit/UIMenuSystem.m:47 | @"revalidate" |
| frameworks/Backports/src/UIKit/UINavigationItem+Groups16.m:27 | @"navigation-item-16" |
| frameworks/Backports/src/UIKit/UIPanGestureRecognizer+ScrollTypes134.m:18 | @"scroll-types" |
| frameworks/Backports/src/UIKit/UIPencilInteraction12.m:77 | @"pencil" |
| frameworks/Backports/src/UIKit/UIPointerInteraction.m:56 | @"pointer-interaction" |
| frameworks/Backports/src/UIKit/UIPointerLockState.m:56 | @"pointer-lock" |
| frameworks/Backports/src/UIKit/UIPrintInteractionController+Options7.m:21 | @"print-copies" |
| frameworks/Backports/src/UIKit/UIPrintInteractionController+Options7.m:33 | @"print-paper" |
| frameworks/Backports/src/UIKit/UIResponder+ItemsConfiguration.m:16 | @"items-configuration" |
| frameworks/Backports/src/UIKit/UIScreenshotService.m:28 | @"screenshot-service" |
| frameworks/Backports/src/UIKit/UIScribbleInteraction.m:51 | @"scribble" |
| frameworks/Backports/src/UIKit/UIScribbleInteraction.m:97 | @"indirect-scribble" |
| frameworks/Backports/src/UIKit/UISimpleTextPrintFormatter+Attributed7.m:61 | @"print-attributed" |
| frameworks/Backports/src/UIKit/UISplitViewController+PrimaryEdge11.m:18 | @"split-primary-edge" |
| frameworks/Backports/src/UIKit/UITabBar+Layout7.m:14 | @"tabbar-layout" |
| frameworks/Backports/src/UIKit/UITabBar+Tint10.m:19 | @"tabbar-unselected" |
| frameworks/Backports/src/UIKit/UITabBar+Tint10.m:35 | @"tabbaritem-badge" |
| frameworks/Backports/src/UIKit/UITableView+SelectionFocus14.m:17 | @"table-selection-follows-focus" |
| frameworks/Backports/src/UIKit/UITableView+Updates11.m:64 | @"table-separator-reference" |
| frameworks/Backports/src/UIKit/UITextFormattingCoordinator.m:41 | @"font-panel" |
| frameworks/Backports/src/UIKit/UITextInputTraits11.m:12 | @"%@: the keyboard of iOS 6 makes no smart substitutions, so the value is kept and read back and typing is as before" |
| frameworks/Backports/src/UIKit/UITextInputTraits11.m:51 | @"passwordRules" |
| frameworks/Backports/src/UIKit/UITextView+TextKit7.m:180 | @"textview-link-attributes" |
| frameworks/Backports/src/UIKit/UITextView+TextScaling13.m:18 | @"text-scaling" |
| frameworks/Backports/src/UIKit/UIView+ContentSizeAdjusting.m:11 | @"content-size-adjusting" |
| frameworks/Backports/src/UIKit/UIView+InvertColors.m:16 | @"invert-colors" |
| frameworks/Backports/src/UIKit/UIView+iOS13.m:41 | @"modify-animations" |
| frameworks/Backports/src/UIKit/UIViewController+Previewing.m:8 | @"previewing" |
| frameworks/Backports/src/UIKit/UIViewController+iOS13.m:22 | @"dark-override" |
| frameworks/Backports/src/UserNotifications/UNLocationNotificationTrigger10.m:146 | @"region" |
| frameworks/Backports/src/UserNotifications/UNUserNotificationCenter.m:211 | (no literal) |
| frameworks/Backports/src/UserNotifications/UNUserNotificationCenter.m:311 | @"title" |
| frameworks/Backports/src/UserNotifications/UNUserNotificationCenter.m:313 | @"category" |
| frameworks/Backports/src/UserNotifications/UNUserNotificationCenter.m:506 | @"alert" |
| frameworks/Backports/src/UserNotifications/UNUserNotificationCenter.m:665 | @"categories" |

## Expo modules: document picker delegates (expo-file-system 57.0.7)

Source: `expo-file-system` 57.0.7, `ios/FilePickingUtils.swift` and `ios/FilePickingHandler.swift`.

Delivered at run time, so the callbacks reach an app on iOS 6:

- `B/UIKit/UIDocumentPickerViewController.m:273-278` calls `documentPicker:didPickDocumentsAtURLs:`, and falls back to the deprecated `documentPicker:didPickDocumentAtURL:`. `:323-326` calls `documentPickerWasCancelled:`.
- `B/UIKit/UISheetPresentationController.m` calls `presentationControllerShouldDismiss:`, `presentationControllerWillDismiss:`, `presentationControllerDidDismiss:` and `presentationControllerDidAttemptToDismiss:` on the presentation delegate (lines 1036, 1301, 1396, 1457, 1587).
- `B/UIKit/UIViewController+Popover.m:98-104` calls `adaptivePresentationStyleForPresentationController:` and `presentationController:viewControllerForAdaptivePresentationStyle:`.

Not delivered, so not declared: `presentationController:willPresentWithAdaptiveStyle:transitionCoordinator:` (iOS 8.3), `adaptivePresentationStyleForPresentationController:traitCollection:` and `presentationController:prepareAdaptivePresentationController:` (iOS 15). Nothing in `B/` calls them. UIKit calls the trait-collection variant first when an app implements it, so an app that implements only that variant gets no callback on iOS 6.

Open at compile time, CI only:

- `frameworks/Backports/tools/lowered-members.txt` has no `protocol UIDocumentPickerDelegate` and no `protocol UIAdaptivePresentationControllerDelegate`. `toolchain/modules/apple/lowered.lua` (`protocol_status`) lowers a protocol member only when a backport class that adopts the protocol implements that method. The backport calls these delegate methods but never implements them, so nothing is lowered. The Expo conformance at `FilePickingUtils.swift:36` (`documentPicker(_:didPickDocumentsAt:)`, iOS 11) and `:66` (`presentationControllerDidDismiss(_:)`, iOS 13) therefore keep their SDK availability at deployment 6.0. The armv7 typecheck decides whether that is an error.
- A declaration-only header in `src/UIKit` was tried and reverted: a bare `protocol` line lowers only the protocol declaration, so it changes no member's availability and would only claim backing.
- Fix direction, not done: lower delegate members that the backport calls, which is a change to the lowering rule in `toolchain/modules/apple/lowered.lua`, or a backport class that implements them with real behaviour.

The task's cited lines `FilePickingHandler.swift:9` and `:12` are `private weak var module: FileSystemModule?` and `init(module: FileSystemModule)`. They reference `FileSystemModule` (declared at `FileSystemModule.swift:6`), not a picker API, so they are not evidence of a missing picker member. The picker-related lines are `FilePickingUtils.swift:25,36,62,66` and `FilePickingHandler.swift:49-51`.

## Expo modules: PHPicker and Photos types (expo-image-picker 57.0.20)

Source: `expo-image-picker` 57.0.20, `ios/ImagePickerHandler.swift`, `ImagePickerModule.swift`, `ImagePickerOptions.swift`, `MediaHandler.swift`, `ImageUtils.swift`.

Already backed before this change: `PHPickerViewController`, `PHPickerConfiguration`, `PHPickerFilter`, `PHPickerResult`, `PHAsset`, `PHAssetResource`, `PHAssetResourceManager`, `PHPhotoLibrary`, `PHImageManager`.

Added, with the iOS 6 behaviour stated:

- `PHLivePhoto` (`src/Photos/PHLivePhoto9.m`). iOS 6 has no Live Photos, so no instance can exist: `readableTypeIdentifiersForItemProvider` is empty, so `NSItemProvider canLoadObjectOfClass:` answers NO for it, and `objectWithItemProviderData:` returns an `NSCocoaErrorDomain` `NSFeatureUnsupportedError`. `size` is backed by an ivar that no code path sets.
- `PHAssetResourceTypePairedVideo`: `PHAssetCreationRequest` refuses it with a reason that names Live Photos (`src/Photos/PHAssetCreationRequest9.m`).
- `PHAsset fetchAssetsWithALAssetURLs:options:` (`src/Photos/PHAsset8.m`): looks each URL up through `RevenantPhotosStore assetWithIdentifier:`, the same path as `fetchAssetsWithLocalIdentifiers:`.
- `PHContentEditingInput`, `PHContentEditingInputRequestOptions` and `PHAsset requestContentEditingInputWithOptions:completionHandler:` (`src/Photos/PHContentEditingInput8.m`). The full-size image is the original bytes of the asset from `requestImageDataForAsset:`, written to a file under `NSTemporaryDirectory()`. Videos complete with a nil `fullSizeImageURL`. The info dictionary carries only `PHContentEditingInputErrorKey` and `PHContentEditingInputCancelledKey`; `PHContentEditingInputResultIsInCloudKey` is not set. A request for a video completes synchronously and returns request ID 0. `networkAccessAllowed` is accepted and passed on, but every AssetsLibrary asset is local, so there is nothing to download.
- `PHPickerViewControllerDelegate` (`src/Photos/PHPickerViewControllerDelegate.h`): the backport calls `picker:didFinishPicking:` at `src/Photos/PHPickerViewController14.m:83`.
- Fixed while doing this: `@synthesize a, b;` lowered only `a`, because the generator reads the first name (`toolchain/modules/apple/lowered.lua`, `implemented_in`). `PHAssetResourceRequestOptions.progressHandler` and `PHContentEditingInputRequestOptions` were affected; each property now has its own line.

CI only: the armv7 typecheck of `tests/availability/photos_picker.swift` decides whether `NSItemProviderReading` conformance of `PHLivePhoto` and `PHAssetResourceType.pairedVideo` are visible at iOS 6.0. The host check is a syntax-only compile of the five touched sources against the lowered VFS with the iOS 26.2 SDK.

## Expo modules: SF Symbol effects (expo-symbols 57.0.3)

Source: `expo-symbols` 57.0.3, `ios/SymbolEffects.swift`, `ios/SymbolRecords.swift`, `ios/SymbolView.swift`. The effect types are the `Symbols` framework's `NSSymbolBounceEffect`, `NSSymbolPulseEffect`, `NSSymbolScaleEffect`, `NSSymbolVariableColorEffect` and `NSSymbolEffectOptions`, which Swift imports as `BounceSymbolEffect` and so on. The UIKit methods are on `UIImageView` (`UIImageView.h:76-113`).

Added in `src/UIKit/`: `NSSymbolEffect17.m`, `NSSymbolEffectOptions17.m`, `UIImageView+SymbolEffects17.m`, with the internal header `RevenantSymbolEffects.h`.

The Swift surface is the runtime's `Symbols` overlay (`toolchain/src/swift-runtime/overlay/Symbols/`), shaped as the SDK's: `SymbolEffect`, `BounceSymbolEffect`, `PulseSymbolEffect`, `ScaleSymbolEffect`, `VariableColorSymbolEffect` and `SymbolEffectOptions`, with the SDK's equality and hashing. It re-exports the clang module `Symbols`, and its ObjC bridge calls the `__NS...` classes that `src/UIKit/` provides. The `addSymbolEffect` and `removeAllSymbolEffects` extension on `UIImageView` is in the `UIKit` overlay (`UIKitSymbolEffects.swift`), which imports `Symbols` without re-exporting it, as the SDK's does, so the build has no UIKit-to-Symbols cycle. `libswiftSymbols.dylib` references the effect classes through the flat namespace, which the Backports image exports, and loads `Symbols.framework` weakly, because iOS 6 has no such framework. `availability_test` typechecks `symbol_effects.swift` against the runtime with `lowered = false`, since the API is runtime-provided and the raw check would not prove anything. `symbol_effects_oracle_test` builds the probe `tests/symbol_effects/main.swift` against the macOS SDK and against the runtime's `Symbols` sources, and requires the two outputs to match; a copy with one `nonRepeating` value changed is the negative control and must differ.

- Bounce, pulse and scale are CoreAnimation keyframes on the image view's layer: `transform.translation.y`, `opacity` and `transform.scale`. Options set the repeat count (none: once; repeating: until removed; a count: that many cycles) and the speed (the cycle is 0.6 s divided by the speed).
- `removeAllSymbolEffects` and its options variants remove the animations this backport added. A removed animation completes with `finished` NO.
- Approximations, not checked on a device: the 0.6 s cycle, the 15% bounce height, the 1.1 and 0.9 scale peaks, and the 1 to 0.5 to 1 opacity pulse. The "up" bounce and "up" scale are the defaults when no direction is given.
- `wholeSymbol` and `byLayer` behave the same. A `UIImage` is one rendered image with no layers, so there is only one thing to animate.
- `NSSymbolVariableColorEffect` keeps its flags but does not animate. Layer-by-layer colour cycling has no CoreAnimation equivalent for a flattened image, so the view is not changed and a completion block gets `finished` NO.
- `addSymbolEffect:options:animated:` ignores `animated`. The effects have no lead-in to skip.

Not backed, because expo-symbols 57.0.3 does not call them: `removeSymbolEffectOfType:` (four variants), `setSymbolImage:withContentTransition:` (two variants), `NSSymbolEffectOptions optionsWithRepeatBehavior:` (iOS 18), the iOS 14 to 26 effects other than these (appear, disappear, wiggle, rotate, breathe, draw), and secure coding for the option and effect classes.

- Added for the rendering configurations `SymbolView.swift` applies: the four factories in `src/UIKit/UIImageSymbolConfiguration.m` (`configurationPreferringMonochrome`, `configurationPreferringMulticolor`, `configurationWithHierarchicalColor:` and `configurationWithPaletteColors:`) and the layer policy in `src/UIKit/RevenantSymbolRendering.c`. Copy, apply, equality, hashing, secure coding and `UIImage+Symbols.m` carry the rendering choice to `revenant_symbol_bitmap`, so the existing glyph renderer honours it.
- Monochrome draws the glyph black as a template image, so the image view's tint colour colours all of it.
- `preferringMulticolor` keeps the configuration but has no effect for this glyph set: the drawn glyph set carries no multicolor annotations, so it falls back to exactly the monochrome result, a template image tinted by the image view. Apple's `UIImage.SymbolConfiguration.preferringMulticolor` documentation states "If your symbol doesn't have multicolor annotations, the resulting image is a monochrome (template) symbol image" (quoted in Stack Overflow 69304679). No colour palette is invented.
- Hierarchical draws each path the glyph script paints as one layer, all in the given colour: opacity 1.0 for the first path, then the secondary, tertiary and quaternary levels of this checkout's label scale (`frameworks/Backports/src/UIKit/UIColorDynamic.m`, rows 1 to 3): 153/255 for the second, 76/255 for the third and 45/255 from the fourth on. Apple's `SymbolRenderingMode.hierarchical` documentation says the first layer takes the foreground style and the others its secondary and tertiary variants, and "Annotating SF Symbols" says to assign groups from primary to tertiary; Apple does not publish numeric opacities, so these steps are this repository's approximation, not a claim of parity with Apple's rendering. A glyph script that paints one path is simply the given colour.
- Palette gives path i the colour at index i modulo the number of colours, fully opaque. An empty palette falls back to monochrome. Hierarchical and palette images are original-rendered so the baked colours show; monochrome, multicolor and automatic stay template images.

## Expo modules: initializing a speech voice by identifier (expo-speech 57.0.3)

Source: `expo-speech` 57.0.3, `ios/SpeechModule.swift`, which calls `AVSpeechSynthesisVoice(identifier:)` when JavaScript passes a voice identifier.

Added `-[AVSpeechSynthesisVoice initWithIdentifier:]` in `src/AVFoundation/AVSpeechSynthesisVoice7.m`. It looks the identifier up case-insensitively through `+voiceWithIdentifier:`, which reads the VoiceServices voice list the backport already uses for `speechVoices`; an unknown identifier returns nil. The new instance carries the resolved voice's language, identifier, name and quality, so a voice obtained this way speaks through the same VSSpeechSynthesizer path as one obtained by language. The 22 identifiers in `RevenantHostIdentifiers()` are hard-coded by this backport, not measured from the 6.1.3 cache or from VoiceServices data, and were not verified on a phone; the 6.1.3 dyld cache's class list shows `VSSpeechSynthesizer` exposes only `availableLanguageCodes`, `availableVoices` and `availableVoicesForLanguageCode:`, with no `VSVoiceAsset` and no identifier-bearing voice API, so VoiceServices cannot supply the modern `com.apple.voice.*` identifiers (measured from `classes_armv7.json` of the 6.1.3 dyld cache). An unlisted voice takes the `com.apple.voice.super-compact.<language>.<name>` fallback. Not exercised on a phone.

## Expo modules: the route picker of expo-video 57.0.5

Source: `expo-video` 57.0.5, `ios/VideoAirPlayButtonView.swift`, which creates an `AVRoutePickerView`, sets its delegate, `activeTintColor` and `prioritizesVideoDevices`, and listens for the two presentation events.

Added `AVRoutePickerView` and `AVRoutePickerViewDelegate` in `src/AVKit/AVRoutePickerView.m`. The view is a `UIView` holding an `MPVolumeView` with the volume slider hidden and the route button shown; the button is found by its `routeButtonRectForBounds:` frame among the volume view's visible controls, and a touch on it calls `routePickerViewWillBeginPresentingRoutes:`. The end event follows `UIApplicationDidBecomeActiveNotification` or the popover dismissal notification; on an iPhone the MPVolumeView route sheet neither resigns active nor uses a popover, so the end event is not delivered there. This is recorded as a known limitation, not claimed as working behaviour. `activeTintColor` sets the view's tint colour, and `prioritizesVideoDevices` is stored but has no effect, because MPVolumeView on iOS 6 has no way to sort video routes. `AVKitBackports` already links MediaPlayer, so no library list change was needed. Not exercised on a phone.

## Expo modules: resource loading, variants and buffering (expo-video 57.0.5)

Source: `expo-video` 57.0.5, `ios/Cache/CachableRequest.swift`, `ios/Utils/AVAssetVariant+VideoTracks.swift`, `ios/VideoPlayer.swift` and `ios/VideoView.swift`.

Added, with the iOS 6 behaviour stated:

- `AVAssetResourceLoadingDataRequest` in `src/AVFoundation/AVAssetResourceLoadingDataRequest7.m`: the request range and the offset advanced by `respondWithData:`, with the data accumulated on the request. `AVAssetResourceLoadingRequest+Data7.m` supplies its `dataRequest` by parsing the request's Range header, and answers `contentInformationRequest` with nil: the 6.1.3 class list has no `contentInformationRequest` selector on `AVAssetResourceLoadingRequest` (measured from the dyld cache), so it cannot be supplied. Upstream 57.0.5 fills content information only in `fillInContentInformationRequest`, which is the sole caller of `cachedResource.onResponseReceived(response:)` and of `onError(VideoCacheUnsupportedFormatException(...))`, and both are gated on `contentInformationRequest != nil`, so neither side effect is delivered on iOS 6. finishLoading calls the iOS 6 -finishLoadingWithResponse:data:redirect: with the accumulated bytes and remembered response, so the real resource loader receives them. The range parser follows RFC 9110 section 14.1.2 and is host-tested with resource_range_test.lua: `bytes=A-B` is inclusive, `bytes=A-` runs to the end, and `bytes=-N` is the last N bytes of a known total; an absent Range header means no range was requested and serves the whole representation from offset 0 to the end, as RFC 9110 defines the header as an interpretation of a request that may carry none. With the total unknown (as it is on iOS 6) a suffix range, junk, a reversed range, a byte count that would overflow a signed 64-bit length, or a comma-separated range set is reported through finishLoadingWithError: rather than served from offset 0. A range set is refused rather than ignored because this loader can only answer with one contiguous range and cannot produce a multipart/byteranges response, and answering with the whole representation would send bytes the data task did not request. Measured from expo-video 57.0.5's `ios/Cache/ResourceLoaderDelegate.swift`: `addRangeHeaderFields` sets a single `bytes=A-B` or `bytes=A-` header and the cache path sets a single `bytes=N-` header, so a range set is a defensive fallback on this target. The parse result is cached per loading request under one lock and finishLoadingWithError: is sent once, because upstream reads loadingRequest.dataRequest several times in one loading request; one completion guard also prevents a second finishLoadingWithResponse: after an error. finishLoadingWithError: needs no backport because the 6.1.3 cache has that selector and the SDK gives it no availability annotation.
- `AVAssetVariant` and `AVAssetVariantVideoAttributes` in `src/AVFoundation/AVAssetVariant15.m`: the properties the track records read, with zero or nil defaults. The only use in expo-video sits behind `#available(iOS 26)`, so no instance is made on iOS 6.
- `currentMediaSelection` on `AVPlayerItem` in `src/AVFoundation/AVPlayerItem+CurrentMediaSelection5.m`: a fresh `AVMediaSelection` filled by asking the item for its selected option in each group of the asset and selecting that option on the new instance. Both selectors are in the 6.1.3 cache, so the answer is the real selection rather than a stored copy.
- `AVMediaSelectionOption.displayName` comes from the option's locale through `NSLocale displayNameForKey:NSLocaleLanguageCode`, falling back to an empty name when the option has no locale. `AVMediaSelectionGroup.defaultOption` uses the option flagged default when iOS 6 exposes `isDefault`, otherwise the first option. Both use the iOS 5 option and group objects the system really provides.
- `setMediaSelectionCriteria:forMediaCharacteristic:` on `AVPlayer` sorts the group's options with the iOS 5 `mediaSelectionOptionsFromArray:filteredAndSortedAccordingToPreferredLanguages:` when the criteria carry preferred languages, then selects an option with the iOS 5 `selectMediaOption:inMediaSelectionGroup:`. The selection is real, not a stored copy.
- `configuredTimeOffsetFromLive` on `AVPlayerItem` is stored only: iOS 6 has no live-edge offset to configure, so setting it changes no playback behaviour.

- `showsTimecodes` on `AVPlayerViewController` and `audiovisualBackgroundPlaybackPolicy` on `AVPlayer` are stored only. iOS 6 has neither a timecode overlay nor a background playback policy, so accepting and returning the value changes no playback behaviour; this is not claimed as working rendering or policy.

- `preferredForwardBufferDuration` on `AVPlayerItem`: an associated object that defaults to zero. The value is kept, but iOS 6 has no public way to set the player's forward buffer, so playback buffering is unchanged.
- `canStartPictureInPictureAutomaticallyFromInline` on `AVPictureInPictureController` and `AVPlayerViewController`: an associated object that defaults to NO, replacing the `@dynamic` declarations that had no implementation. Automatic inline picture-in-picture is not available on iOS 6.

None of these paths was exercised on a phone.

## SDWebImage 5.21.7 on iOS 6: Accelerate, CoreGraphics and the lock

Source: SDWebImage 5.21.7 (`2de3a496`), `SDWebImage/Core`, 60 files. Each file was syntax-compiled for armv7 iOS 6.0 against the lowered overlay with `-Werror=unguarded-availability` and `-Werror=unguarded-availability-new`, and the errors were grouped by name.

Covered without a change, with no unguarded error at iOS 6.0: `NSURLSession`, `NSURLSessionConfiguration`, `NSURLComponents` (Foundation); `UIGraphicsImageRenderer`, `UIGraphicsImageRendererFormat` (UIKit). `SDGraphicsImageRenderer.m` guards the iOS 10 names with `respondsToSelector:` and `@available`.

Changed:

- `vImageScale_ARGB16U` (iOS 7) and `vImageScale_Planar16U` (iOS 8) were not backed. `src/Accelerate/vImageScale7.m` and `vImageScale8.m` share `RevenantScale.h`. The filter is area averaging when downscaling (exact for integer ratios) and bilinear when upscaling, computed in float and rounded half up, clamped to 0 to 65535. `kvImageNoFlags` and `kvImageHighQualityResampling` select this same filter. `kvImageDoNotTile` is accepted. `kvImageGetTempBufferSize` returns without scaling. Unknown flags are refused. The `tempBuffer` argument is not used. An empty destination is a no-op; an empty source is refused.
- `CGColorSpaceUsesITUR_2100TF` (iOS 14) was a constant `false`. It now takes the colour space's name from `CGColorSpaceCopyName` (iOS 10) and compares it with `kCGColorSpaceITUR_2100_PQ` and `kCGColorSpaceITUR_2100_HLG`, inside `@available(iOS 14.0)`, since those names do not exist before iOS 14. Limit: an ICC-based colour space with a PQ or HLG transfer that carries no such name is not detected. On iOS 6 a colour space never carries these names, so the answer there is NO.
- `CGImageGetUTType` (iOS 9) was not backed. It now returns NULL for every image. Limit, decided with the coordinator: Apple returns the UTI of the ImageIO source for an image decoded by ImageIO. iOS 6 keeps no per-image record of its source. SDWebImage creates its images with `CGImageSourceCreateImageAtIndex`, and the Backports cannot wrap that: `src/attach.c` and `src/revenant_alias.h` alias Objective-C classes, not C functions. So `UIImage (Metadata)` `sd_imageFormat` gets `SDImageFormatUndefined`, and the lazy-decode check in `SDImageCoderHelper` reads "not lazily decoded". NULL is Apple's answer for images not created through ImageIO, not for these.

The scalers were measured against Apple's in process: `tests/vimage_scale/scale_test.c`, run by `tests/vimage_scale_test.lua`, which loads vImage with `dlopen`. Impulse responses show Apple's kernel is wider than ours: one source pixel spreads over neighbouring outputs when downscaling, and over more outputs, with wrap-around at the far edge, when upscaling. The difference is a kernel difference, not rounding, so there is no rounding bound. The test pins the measured worst case on each fixed input. On a linear ramp that is 33 (8x6 to 4x3), 116 (9x7 to 4x3), 151 (3x2 to 7x5) and 139 (4x4 to 8x8), out of 65535; interior pixels of a ramp agree within rounding. On pseudo-random noise it is 4645 to 12031.

Not ours: SDWebImage declares its own iOS 8 API with `API_DEPRECATED(... ios(8.0, 8.0))` (`SDWebImageAvoidDecodeImage`, `SDWebImageDownloaderAvoidDecodeImage`, `SDImageCacheAvoidDecodeImage`, `SDWebImageContextCustomManager`, the `shouldBlockFailedURLWithURL:error:` protocol method and the `options:context:` prefetch selectors) and calls it without a guard. Twelve of the 60 Core files fail `-Werror=unguarded-availability` for that reason; in a default build those are warnings.

Not checked here: `SDWebImageWebPCoder`, whose sources need libwebp headers on the include path that this check did not add; and anything on a device.

Lock at runtime: `SDInternalMacros.h` sets `SD_USE_OS_UNFAIR_LOCK` to 0 below iOS 10, so on iOS 6 SDWebImage locks with `OSSpinLock` and only links the `os_unfair_lock_*` symbols. `apple-compat` provides those symbols (`src/os_unfair_lock_*.c`, `unfair_lock.h`), with a host test that runs four threads against the system lock.
