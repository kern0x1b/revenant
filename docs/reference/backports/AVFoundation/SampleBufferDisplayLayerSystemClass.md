# AVSampleBufferDisplayLayer: the class iOS 6 already has

iOS 6.0 and 6.1.3 carry a class named `AVSampleBufferDisplayLayer` in `/System/Library/Frameworks/AVFoundation.framework`.
The Backports library defines no class of that name: `frameworks/Backports/src/AVFoundation/AVSampleBufferDisplayLayer8.m` is a category on the system class.
`docs/explanation/backports/shadowed-classes.md` states the rule for a class the device exports: it never gets a proxy, and the members a later SDK added live on the real class.
An image linked against an older version of the Backports library still binds the class symbol to `libAVFoundationBackports.dylib`, which re-exports it from
AVFoundation, so the image loads and gets the system's class (`docs/explanation/backports/class-reexports.md`).

## What the system class is

The member list comes from the iOS 6.0 and 6.1.3 shared-cache inventories (identical for this class) and from the `6.1` branch of
`nst/iOS-Runtime-Headers` (`Frameworks/AVFoundation.framework/AVSampleBufferDisplayLayer.h`). The two sources agree member for member.

- Superclass `CALayer`. One instance variable, `_sampleBufferDisplayLayerInternal`, an `AVSampleBufferDisplayLayerInternal`
  with `aboveHighWaterLevel`, `contentLayer`, `controlTimebaseSetByUser`, `hasEnqueuedSamples`, `isRequestingMediaData`,
  `mediaDataRequester`, `presentationSize`, `serialQueue`, `videoGravity` and a `struct OpaqueFigVideoQueue *videoQueue`.
  The variables show a Fig video queue and a content layer of the private class `AVSampleBufferDisplayLayerContentLayer`;
  what the queue accepts and draws is not in the inventory.
- Instance methods: `controlTimebase`, `setControlTimebase:`, `enqueueSampleBuffer:`, `flush`, `flushAndRemoveImage`,
  `isReadyForMoreMediaData`, `requestMediaDataWhenReadyOnQueue:usingBlock:`, `stopRequestingMediaData`, `videoGravity`,
  `setVideoGravity:`, `init`, `dealloc`, `finalize`, `setBounds:`, `addAnimation:forKey:` and the private
  `_addAnimationsForContentLayer:size:gravity:`, `_createVideoQueue`, `_refreshAboveHighWaterLevel`,
  `_setControlTimebase:`, `_updatePresentationSize:`. The release's header lists no conformance to
  `AVQueuedSampleBufferRendering`.

## Against the SDK

| SDK member | iOS 6.1.3 |
|---|---|
| `controlTimebase`, `setControlTimebase:`, `videoGravity`, `setVideoGravity:` | present |
| `enqueueSampleBuffer:`, `flush`, `flushAndRemoveImage`, `isReadyForMoreMediaData`, `requestMediaDataWhenReadyOnQueue:usingBlock:`, `stopRequestingMediaData` | present |
| `status`, `error` (iOS 8) | absent |
| `isReadyForDisplay`, `requiresFlushToResumeDecoding`, `outputObscuredDueToInsufficientExternalProtection`, `preventsCapture`, `preventsDisplaySleepDuringVideoPlayback`, `sampleBufferRenderer`, `hasSufficientMediaDataForReliablePlaybackStart` (later SDKs) | absent |

The system class has the whole queue API of iOS 8 except the status pair. The Backports category adds the missing members, as below.

## Two classes under one name

When the Backports library is loaded next to the system class, the runtime prints
`Class AVSampleBufferDisplayLayer is implemented in both AVFoundation and libAVFoundationBackports`. The app then sees:

- two classes registered under the name; `objc_getClass` and `[AVSampleBufferDisplayLayer alloc]` answer the system's,
  from `/System/Library/Frameworks/AVFoundation.framework/AVFoundation`: superclass `CALayer`, instance size 52, one
  instance variable `_sampleBufferDisplayLayerInternal` at offset 48;
- the class the Backports library exported under that name is another one, with its own instance variables.
  No code can allocate it by name, so none of its methods runs on a layer an app made.

The Backports class under that name lists `status`, `error`, `timebase`, `isReadyForDisplay`, `sampleBufferRenderer` and the
other members the system lacks, as stand-ins that do not answer. Calling `status` on it aborts the process, so the Backports library must not define a class of this name.

## What Backports provides

`frameworks/Backports/src/AVFoundation/AVSampleBufferDisplayLayer8.m` is a category on the system class, as
`AVCaptureMetadataOutput` is, which adds what the SDK declares and the system class lacks:

| Member | Answer |
|---|---|
| `status`, `error` | `Unknown` and nil at first; `Rendering` after a frame is enqueued; `Unknown` and nil after `flush` and `flushAndRemoveImage`; `Failed` is never reached |
| `isReadyForDisplay`, `hasSufficientMediaDataForReliablePlaybackStart` | yes after a frame that is not `DoNotDisplay` is enqueued, no after a flush |
| `requiresFlushToResumeDecoding` | yes only when `status` is `Failed`, so never |
| `outputObscuredDueToInsufficientExternalProtection` | no |
| `preventsCapture`, `preventsDisplaySleepDuringVideoPlayback` and their setters | the value set, kept for each layer |
| `timebase` | the layer's control timebase; when it has none, a timebase on the host clock is made, kept by the layer's state and given to the system through `setControlTimebase:` |
| `sampleBufferRenderer` | nil |

The state of each layer is an associated object. The three system methods that change it, `enqueueSampleBuffer:`, `flush`
and `flushAndRemoveImage`, are wrapped at `+load` with `method_setImplementation`, call the system's first, and then
change the state and post the key-value notifications for `status` and `readyForDisplay`. Everything else, the Fig queue,
`isReadyForMoreMediaData`, `requestMediaDataWhenReadyOnQueue:usingBlock:`, `controlTimebase` and `videoGravity`, is the
system's own.

The wrapped `enqueueSampleBuffer:` also draws what the system queue does not. A frame that holds an uncompressed image buffer
(`32BGRA`, `32ARGB`, `420v`, `420f`) and is not `DoNotDisplay` is converted on the CPU (the formats, the matrix table and the
ranges are in [the formats page](SampleBufferDisplayLayerFormats.md)) and becomes the layer's own `contents`, with `contentsGravity` from `videoGravity`.
It is shown at once when the frame is `DisplayImmediately`, has no timestamp or the layer has no control timebase, and otherwise when its timestamp is
reached on the control timebase (a dispatch after the wait divided by the rate). `flush` cancels the frames not yet
shown and keeps the image on the layer; `flushAndRemoveImage` cancels them and removes the image. Compressed frames
(H.264) are left to the system queue alone.

The notifications for `status` and `readyForDisplay` are posted on the main queue, whatever queue called the wrapped
method: from the main thread they are posted before the call returns, from any other thread they are posted shortly after, in the order of the calls, and
a call made from inside an observer is posted after the observer returns. Each change notifies once. The pixels of a frame
are copied into memory the image owns at the enqueue, so the frame does not depend on the sample buffer afterwards.

The category is for iOS 6 only. On iOS 7 and later every one of its members is a real system member and the category
would replace it, so the library must not be loaded there.

Limits: the system reports no failure on iOS 6, so `status` never becomes `Failed` and `error` stays nil;
`isReadyForDisplay` turns on at the enqueue, not when the frame's timestamp is reached; a frame is not dropped when a
later one is due too (each is shown in turn); a timebase with rate 0 never shows a frame whose time is ahead, and a rate
change does not move the frames already waiting; and the conversion runs on the thread that enqueues.

Tests: `frameworks/Backports/tests/runtime/cases/avfoundation_display_layer.m` checks the state machine on the system class,
`frameworks/Backports/tests/runtime/cases/avfoundation_display_layer_formats.m` checks the colour channels for each format
and matrix, and `frameworks/Backports/tests/avfoundation_test.lua` checks that the Backports objects define no class of the name and none of
the system's own members.

## On the iPhone 4S (iPhone4,1, iOS 6.1.3)

On the device, enqueueing `32BGRA`, `420v` and `420f` frames (64x64, `DisplayImmediately`) raises nothing, and `isReadyForMoreMediaData` is 1 before and after it.
The device case is `frameworks/Backports/tests/runtime/cases/avfoundation_system_display_layer.m`.

- Layers with `contents` in the layer's tree draw no pixels under `renderInContext:`.
- The tree is `AVSampleBufferDisplayLayer` > `AVSampleBufferDisplayLayerContentLayer` > `CALayerHost`. The host holds a non-zero
  context id. The queue creates a remote Core Animation context and the render server composites the video, so a layer's `contents` and `renderInContext:` cannot show the frame.

### What the screen shows

`frameworks/Backports/tests/device_probe/avfoundation_draw_main.m` (`AVFDrawProbe`) puts known-colour 80x80 frames into layers of the
system class beside a plain magenta view and a black reference. `UIGetScreenImage` reads the middle 40x40 points of each block.

- The system queue alone draws the uncompressed frames (`32BGRA`, `420v` and `420f`, with or without a control timebase, for a frame due at the current time) as black.
- The wrapper draws the same frames in their colours: the `32BGRA` red exactly, and the `420v` green and `420f` blue to within one level per channel.
- An H.264 frame (compressed) is drawn by the system queue, and the wrapper does not change it. The capture sees what the queue draws.
- A plain magenta view is captured as magenta and the black reference as black.

The black rows are therefore the queue's: the iOS 6.1.3 video queue accepts uncompressed frames (ready, no error, no log line) and draws nothing for them.
The wrapper's frames are the layer's own `contents`.
