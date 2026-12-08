# QR codes through AVCaptureMetadataOutput on iOS 6

The iOS 6 AVFoundation class AVCaptureMetadataOutput exists, so the backport overlays it rather than replacing it.

The iOS 6.0 class inventory has these members:

- AVCaptureMetadataOutput: availableMetadataObjectTypes, metadataObjectTypes, setMetadataObjectTypes:, metadataObjectsDelegate,
  metadataObjectsCallbackQueue and setMetadataObjectsDelegate:queue:. It has no rectOfInterest.
- AVMetadataObject: type, bounds, time and duration. AVMetadataFaceObject is the only subclass; there is no
  AVMetadataMachineReadableCodeObject class.
- AVCaptureVideoDataOutput: setSampleBufferDelegate:queue:, videoSettings, availableVideoCVPixelFormatTypes and
  alwaysDiscardsLateVideoFrames.
- AVCaptureSession: addOutput:, removeOutput:, canAddOutput:, beginConfiguration and commitConfiguration.

The backport swaps the implementations of availableMetadataObjectTypes, metadataObjectTypes, setMetadataObjectTypes:,
setMetadataObjectsDelegate:queue:, addOutput: and removeOutput:, with `method_setImplementation` at `+load`
(`frameworks/Backports/src/AVFoundation/AVCaptureMetadataOutput+MachineReadableCode7.m`). Each replacement calls the
implementation it replaced. A link-time backport cannot override the existing methods of a system class on iOS 6, so this is
the only mechanism. The crutch is entry C46 in `docs/reference/backports/crutches.md`.

Guard: when the app requests no QR type, the type setter and getter forward to the native implementations with the arrays
the app passed, the delegate setter forwards and then finds nothing to start, and addOutput:/removeOutput: forward and
keep a weak session reference. No internal output is added. The one visible difference while QR is not requested is that
availableMetadataObjectTypes lists QR on iOS 6.

While the release has no QR type, the output has a delegate and it is in a session, the session gets one internal
AVCaptureVideoDataOutput in NV12 (full range when the release offers it), with late frames discarded. Each frame's luma plane
goes through `revenant_qr_decode_region`, limited to rectOfInterest, and each code is delivered as an
AVMetadataMachineReadableCodeObject on the delegate's callback queue. The delegate gets an empty array once when the codes
leave the frame. The internal output is removed when the metadata output loses its session, its delegate or the QR type.

A code's bytes are converted to UTF-8 from the charset its ECI declares. The metadata path registers the converter at load
(`frameworks/Backports/src/AVFoundation/RevenantQRECI.c`, `revenant_qr_install_default_converter`), which maps the ECI to an
IANA charset name and resolves it with CoreFoundation's `CFStringConvertIANACharSetNameToEncoding`. A code whose bytes do
not decode in the charset it declares is not delivered, and the engine flags it; the drop is logged on the first occurrence
and every hundredth. The engine never guesses: with no converter registered, a non-UTF-8 ECI code is flagged the same way.

Coordinates follow the iOS 7 convention: corners and bounds are normalized to the frame as the video data output
delivers it, which is the sensor's landscape frame, and rectOfInterest is in the same space. A preview layer must convert
them with its own transform; transformedMetadataObjectForMetadataObject: is not backported for QR objects.

Limit: no test in the tree checks the QR path on a device. Not checked there: whether the release reports only the face type
from availableMetadataObjectTypes, whether a session takes a second video data output alongside the app's own, whether the
NV12 full-range format is offered, the frame rate and decode time per frame on the A5, whether the corner coordinates line up
with the preview, and how the release's native face detection behaves when only QR is requested. The device probe for these
checks is in `frameworks/Backports/tests/qr_metadata` (BackportsQRMetadataProbe target).

# AVPlayer volume and mute, and AVAssetTrack minFrameDuration on iOS 6

`AVPlayer.volume` and `AVPlayer.isMuted` are iOS 7 members, and so is `AVAssetTrack.minFrameDuration`. Telegram's MediaEditor
(`MediaEditorPlayerView`, `MediaEditorComposer`, `MediaEditorValues`) calls all three without a `#available` check, so they are
implemented, not guarded. The lowering drops the availability of a name that `frameworks/Backports/tools/lowered-members.txt`
lists; that file is generated from the `@implementation` blocks of `frameworks/Backports/src`.

## What the iPhone 4S (iOS 6.1.3) has

- `AVPlayer` has the private `_volume` and `_setVolume:`. They change the volume of the whole device, the one the hardware
  buttons set. The backport does not use them: an app that mutes its player would mute the phone.
- `AVPlayerItem` has the private `volumeAdjustment` and `setVolumeAdjustment:` (the item's `kFigPlaybackItemProperty_Volume`,
  present in the 6.0 and 6.1.3 shared caches alike). A gain set that way applies to that item only, as a linear factor. On the
  phone's microphone, 0.5, 0.25 and 0.1 give the same level as an audio mix with that volume, 0 gives the ambient level, 2 is
  louder than 1, and the factor multiplies with the gain of an audio mix. It changes while the item plays. An audio tap
  (`MTAudioProcessingTap`) sees the sound before either gain.
- `AVAssetTrack` has no `minFrameDuration`, and `AVAssetTrack.asset` is a weak reference, so a track does not keep its asset alive.
- `AVAssetReader` with a track output and `outputSettings:nil` hands out the compressed samples with their durations.

## Volume and mute

`frameworks/Backports/src/AVFoundation/AVPlayerVolume7.m` keeps the player's volume and mute state in an associated object, so `volume` reads back as
set (clamped to 0 to 1, default 1) and `isMuted` is independent of it. The gain applied is 0 while muted and the volume otherwise. It reaches the sound as
the `volumeAdjustment` of each item the player holds: the item's own value at the time the player first touched it, times the gain.

- The app's audio mix is never replaced, scaled or read, and no track has to be loaded: the gain is set at once, on items whose tracks have not loaded too.
- The gain is applied when the volume or mute changes, when `replaceCurrentItemWithPlayerItem:` runs, and on a queue player when an item is inserted, to every
  item the player holds. At full volume the item gets its own value back and the record is dropped.
- `+load` replaces `replaceCurrentItemWithPlayerItem:` on `AVPlayer` and `insertItem:afterItem:`, `removeItem:`, `removeAllItems` and
  `advanceToNextItem` on `AVQueuePlayer` (`class_replaceMethod` with a block that calls the original first; the crutch is C52). A removed item gets its own value back, and a player
  that is released gives back every item that is left, so an item that outlives a muted player is not left muted.

Limits: an item that the app takes out of one player and puts into another is given its own value on removal and takes the new player's gain on
insertion; the player's rate and `AVAudioSession` are untouched.

Tests: `frameworks/Backports/tests/AVFoundation/player_volume_test.m`. The host test supplies `volumeAdjustment` itself, because macOS has no such member.

## minFrameDuration

`frameworks/Backports/src/AVFoundation/AVAssetTrackFrameDuration7.m` returns the shortest sample duration of a visual track, read once with a passthrough
`AVAssetReader` over the whole track and cached on the track. A track with no samples, a non-visual track, a reader that does not complete and a track
whose asset is gone give `kCMTimeInvalid`, an invalid time that a caller testing validity or taking the reciprocal reads as unknown. The first call reads every sample of the
track once (compressed, not decoded, and with `alwaysCopiesSampleData` off so the reader does not copy each sample) and the answer is kept, so the cost is one
pass over the track. The system stores no value to read instead: no such property is in the FigTrack lists of 6.0 and 6.1.3, and no sample cursor is reachable.
`samplePresentationTimeForTrackTime:` returns the time it is given and so cannot step along the samples.

A composition track has no samples of its own, and the SDK redeclares the property on `AVCompositionTrack` for Swift (`AVCompositionTrack
(SynchronousTrackInterface)`), which is the declaration Telegram's `MediaEditorVideoExport.frameRate(for:)` and `MediaEditor.swift` resolve to. The same file
gives `AVCompositionTrack` its own `minFrameDuration`: the shortest of the source tracks of the track's non-empty segments, each source track read
as above from a new `AVURLAsset` of the segment's `sourceURL` and `sourceTrackID`, and each scaled by the segment's time mapping (the target duration over the
source duration, so a clip stretched to twice its length has twice the shortest frame). An empty segment adds nothing, a track that is not video gives
`kCMTimeInvalid`, and the answer is not kept, because a mutable composition changes. The lowering needs the class named: a member that a class implements is
lowered where that class declares it, not where a subclass declares it again (`docs/explanation/backports/lowered-implemented-names.md`).

A track is visual when its media type is video or it has the visual characteristic. The characteristic alone is not enough: on iOS 6.1.3 (iPhone 4S)
`hasMediaCharacteristic:AVMediaCharacteristicVisual` answers NO for a composition video track, which has no format description.

Tests: `frameworks/Backports/tests/AVFoundation/track_frame_duration_test.m`. It covers a 320 by 240 clip with unequal frame durations, composition tracks
that play, stretch or follow an empty segment, and an audio composition track. No test covers a track whose frames are all the same length, a variable-rate
H.264 asset longer than a few seconds, a track of an asset on the network, or a segment whose source file has moved. The cost of the first call on a clip
longer than 30 s on the A5 is not checked.

## The capture preset InputPriority

`AVCaptureSessionPresetInputPriority` (iOS 7) tells a session to leave the device's active format as the application chose it. iOS 6 has no such preset: on the
iPhone 4S `canSetSessionPreset:` answers NO to it and `setSessionPreset:` raises "AVCaptureSessionPresetInputPriority is not a supported preset.".
`frameworks/Backports/src/AVFoundation/AVCaptureSession+InputPriority7.m` replaces methods of `AVCaptureSession` (C57) and hands the system a preset it has in its
place. It does nothing where the system exports the constant.

Setting InputPriority puts the session at `AVCaptureSessionPresetHigh` and marks it. A marked session reads the active format of its camera before each
`startRunning` and `commitConfiguration` and after `removeInput:`, and sets the video preset that captures that size:

| size of the chosen format | preset |
|---|---|
| 352x288 | `AVCaptureSessionPreset352x288` |
| 480x360 | `AVCaptureSessionPresetMedium` |
| 640x480 | `AVCaptureSessionPreset640x480` |
| 960x540 | `AVCaptureSessionPresetiFrame960x540` |
| 1280x720 | `AVCaptureSessionPreset1280x720` |
| 1920x1080 | `AVCaptureSessionPreset1920x1080` |

A session with no camera, a camera with no active format, another size, or a size whose preset the session cannot take is at High. The mark
ends when the application sets another preset. The backport's `dealloc` takes the mark away before the system's own `dealloc` runs, so any
`removeInput:` the system's teardown sends finds no mark.

What differs from iOS 7:

- `sessionPreset` stays the system's method and reads the preset in use, never InputPriority. The system's own code reads this getter while it adds an input
  (`-[AVCaptureSession _canAddInput:failureReason:]`) and builds the capture (`-_rebuildInternalCaptureOptions`) and knows no other value; a getter that
  answered InputPriority made `canAddInput:` answer NO for the back camera of the iPhone 4S. An observer of the preset hears each preset the session moves to.
- The video presets capture 420v: a chosen 420f format is captured as 420v of the same size.
- No video preset captures 2048x1536, 2592x1936 or 3264x2448 of the back camera, or 320x240 of the front one: such a choice is captured as High captures
  (1920x1080 on the back camera, 640x480 on the front one).
- A format changed in a running session is taken at the next `commitConfiguration` or `startRunning`, not at the call of `setActiveFormat:`. That method is not
  replaced: the system calls it itself when it starts a session and when the preset of a running one changes, and its calls cannot be told from the application's.

On iOS 6.1.3 (iPhone 4S, back camera), as the device probes `frameworks/Backports/tests/device_probe/capture_formats.device` and
`CaptureInputPriorityProbe` in `frameworks/Backports/tests/device_probe/capture_input_priority_main.m` show:

- a 420f 640x480 format chosen before `startRunning` runs at preset 640x480, with active format 420v 640x480;
- a 420v 1280x720 format chosen in a running session inside `beginConfiguration` and `commitConfiguration` runs at preset 1280x720;
- when the camera is removed, the preset is High and the front camera can be added.

The runtime case `avfoundation_capture_format` (`frameworks/Backports/tests/runtime/cases/avfoundation_capture_format.m`) covers this with a camera and an input made by the case,
together with the photo formats and the field of view. No test covers an application in a call or one that is using its camera.

## Which formats are photo formats

`isPhotoFormat` of `AVCaptureDeviceFormat` is a private member of later releases that an application reads through key-value coding to leave the formats of still
photographs out of the ones it films with. On iOS 6 `valueForKey:@"isPhotoFormat"` raises `NSUnknownKeyException` on each format of the back camera of
the iPhone 4S, whose dictionary holds the size and the frame rates alone. `frameworks/Backports/src/AVFoundation/AVCaptureDeviceFormat+PhotoFormat7.m` answers YES
for the two formats the photo preset takes and no video preset does, from the table for the back camera of the iPhone 4S
(`frameworks/Backports/tests/device_probe/capture_formats.device`): 420f 3264x2448, the capture of the preset, and 420f 2048x1536, the active format of
a running session under it. Every other format answers NO, among them 2592x1936 and the 420v forms of the large sizes, which no preset takes.

The table covers the back camera of the iPhone 4S only. A format of another size answers NO there. No test covers the photo formats of another camera.

## The field of view of a format

`videoFieldOfView` is the horizontal field of a format in degrees. The formats of iOS 6 hold no angle (the dictionary of each has `Width`, `Height`,
`MinFrameRate` and `MaxFrameRate`) and the system gives its applications none, so `frameworks/Backports/src/AVFoundation/AVCaptureDeviceFormat+FieldOfView7.m`
computes it for the cameras of the iPhone 4S from the focal length the system writes into every frame (4.28 mm), the published pixel pitch of its sensor
(1.4 um) and the part of the width each size covers:

| camera and size | degrees |
|---|---|
| back 4:3 (480x360 to 3264x2448) | 56.19 |
| back 16:9 (960x540, 1280x720, 1920x1080) | 49.22 |
| front 320x240, 480x360, 640x480 | 56.19 |
| front 352x288 | 52.41 |

The pitch of the front sensor is not known, and its angle does not come from its size. Both cameras write an equivalent of 35 mm into their 4:3
frames, the front one with a focal length of 1.85 mm, and equal equivalents of frames of one shape are equal angles: the front camera's 4:3 sizes are
given the back camera's angle, and its 352x288 the part of that angle which the 352x288 size covers. This is an inference from the EXIF; it is the least certain of the values.

The derivation, the source of the pitch, and the uncertainty (about 1.7 degrees for the back camera, 3 for the front one) are in
`frameworks/Backports/tests/device_probe/capture_field_of_view.device`. These are computed values, not values reported by a later iOS for this phone.

The camera of a format is the one whose `formats` hold that object. The answer is 0, which the SDK documents as an unknown field of view, for a format no camera
lists, for a size not in the table, and on every other model: no other camera is covered.

The runtime case `avfoundation_capture_format` checks the table with cameras made by the case.
