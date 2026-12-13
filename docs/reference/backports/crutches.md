# Crutches: the stand-ins of the Backports lowering

The work that stands in for native behaviour on the Backports lowering, with what each stand-in does, the limit that comes with it, and
what would remove it. The entry numbers (C2 to C57) are stable references used by other pages; a removed stand-in has no entry.

Each entry has the same parts. **Stands in for** names the API. **Behavior** and **Gaps** describe what the code does and where it differs
from the release. **Checked** names the test that exercises it, and says where the check is only against macOS or only against the
literal contract. **Removal** is the condition that would take the stand-in out.

No test in the tree covers the iOS 6 device path of an entry unless its Checked line names a device probe or a device run.

## Open at the build level

### C2. The armv7 iOS 6.0 proof is a typecheck with a known reproduction gap

- Stands in for: a full CI compile of the Foundation overlay. The local proof typechecks the overlay sources with the same compiler, target,
  stdlib and patched shims as CI; it does not run IR generation or emit objects.
- Gaps: `NSValue.swift` and `CGFloat.swift` are gyb templates that are not expanded; the `ObjectiveC`, `CoreFoundation`, `CoreGraphics` and
  `Dispatch` swiftmodules come from a `swift-runtime` build.
- Removal: the CI full build of the head, with the `swift-runtime` prebuild and its check.

### C3. The extension guard is cleared for every member of the extension

- Stands in for: a per-operator lowering. The Equatable and Comparable requirements of `Measurement` are witnessed by operators inside
  `extension Measurement {`, whose guard covers the operators too.
- Widens: every other member of that extension reaches the iOS 6.0 floor.
- Checked: the armv7 iOS 6.0 typecheck compiles those members. No test runs them on an iOS 6 device.
- Removal: a device run of the `Measurement` members on iOS 6.

### C4. Non-public and type-level guards are cleared by rule

- Stands in for: naming each declaration. The lowering clears the guard of an implemented struct, class or enum, of non-public members of an
  implemented type, and of file-scope internal functions.
- Widens: these declarations reach the iOS 6.0 floor.
- Checked: the armv7 iOS 6.0 typecheck. No test runs their bodies on an iOS 6 device.
- Removal: a device run.

### C6. A reduced check for the weak class NSDateInterval in the lowering test

- Stands in for: a compile-time check of the members of `NSDateInterval`. The class keeps its class-level guard by design (the guard table
  records it as a weak import), so the IMPLEMENTED probe refers to it through an `id` receiver. `NSURLComponents` has no guard: its alias
  exports the class (`toolchain/modules/apple/flat_classes.lua`, the `EXPORTED` list), and the apple-ios rule links every binary against the
  flat-class stubs, so its reference is strong.
- Checked: the rest of the probe checks typed receivers and the lowered headers at armv7 iOS 6.0.
- Removal: the export dependency for `NSDateInterval` (a Backports library that exports it, linked into the runtime); the probe then returns to
  typed receivers.

### C7. Export dependency for weak classes and UIFocusSystem: pending

- The runtime's UIKit overlay imports `_OBJC_CLASS_$_UIFocusSystem` weakly (guard table, `UIKit.swift:398`). A consumer that needs the class
  unguarded cannot use it on iOS 6.
- Removal: the runtime links the Backports UIKit library that exports the class, so the load check's exports include it. Not implemented.

## SceneKit

### C8. Reverb is a dry and wet split on the ASA send

- Stands in for: the reverb of `AVAudioEnvironmentNode`. The dry gain is `volume × (1 − reverbBlend)` and the send level of the ASA reverb is
  `reverbBlend`; a blend of zero applies neither and needs no ASA.
- Gaps: the wet level of ASA is not calibrated against `AVAudioEnvironmentNode`'s reverb, so an equal blend gives equal dry and wet gains here,
  not equal loudness there.
- Not checked on the host any more: the host test `audio_test.m` was removed in #285, because it played tones on the machine. It checked: host readback of `AL_GAIN` and the `rvsl` send at blends 0, 0.25 and 0.5.
- Removal: a listening comparison on a device against `AVAudioEnvironmentNode` at the same blend.

### C9. Distance is OpenAL's clamped inverse law with `AVAudioEnvironmentNode`'s defaults

- Stands in for: the inverse distance model of `AVAudioEnvironmentNode` (reference distance 1, maximum distance 100000, rolloff factor 1).
  OpenAL's clamped inverse law is the same formula, set per source.
- Gaps: not compared with Apple's output.
- Checked: host readback of the three source parameters, and a falloff ratio between 0.15 and 0.35 for 1 m against 4 m.
- Removal: a device comparison of the falloff against `AVAudioEnvironmentNode`.

### C10. Custom AVAudioNode players are attached without spatialisation

- Stands in for: SceneKit placing a custom node in its environment. The node is connected to the main mixer of a shared `AVAudioEngine`.
- Gaps: a custom node is not positioned from its node's transform or from the listener, and `didFinishPlayback` is never called for it, because
  the node decides when its audio ends.
- Not checked on the host any more: the host test `audio_test.m` was removed in #285, because it played tones on the machine. It checked: host attach on start and detach on stop.
- Removal: an environment node that positions custom nodes, and an end notification for them.

### C11. `audioNode` is nil for players built from a source

- Stands in for: the internal `AVAudioPlayerNode` that SceneKit uses for a source player. The player plays through the OpenAL source instead, so
  there is no node to return.
- Checked: a source player has no node, and a node player returns its node (host).
- Removal: a source player that plays through an `AVAudioPlayerNode`, or a documented decision to keep `audioNode` nil.

### C12. The engine behind custom nodes is the Backports AUGraph lowering

- Stands in for: `AVAudioEngine` (iOS 8). The Backports build it on an AUGraph in `AVFoundationBackports`.
- Gaps: a tap is delivered in whole blocks of its `bufferSize` on a queue of its own, from a ring of mono samples, so a multi-channel tap gets
  channel 0 in every channel; the tap's `when` is nil; a tap installed on a running engine restarts the graph; `scheduleBuffer` with
  `.dataPlayedBack` fires when the buffer has left the render callback plus the session's output latency, not when it reaches the DAC. The
  microphone's content is not checked, because the room decides it: the probe checks that samples flow in the requested format, that the mute
  flag silences them and that bypass keeps them flowing.
- Voice processing and the microphone: `AVAudioInputNode` is live. `setVoiceProcessingEnabled:error:` replaces the graph's RemoteIO output node
  with a VoiceProcessingIO node (a graph holds one output node, so the old one is removed first; the graph must be uninitialized, and an
  initialized graph is stopped, uninitialized and brought back). `prepare` switches on the microphone on bus 1 of the output unit, sets it to
  16-bit mono at the tap's rate, and installs an input callback that renders it into the tap's pump. `isVoiceProcessingBypassed` and
  `isVoiceProcessingAGCEnabled` set `kAUVoiceIOProperty_BypassVoiceProcessing` and `kAUVoiceIOProperty_VoiceProcessingEnableAGC`;
  `isVoiceProcessingInputMuted` makes the callback deliver zeros. A mixer tap is a post-render notify on the mixer's unit.
  `scheduleBuffer:atTime:options:completionCallbackType:completionHandler:` and `AVAudioSessionMediaServicesWereResetNotification` are implemented.
- Not checked on the host any more: the host test `audio_test.m` was removed in #285, because it played tones on the machine. It checked: host attach, connect and detach against Apple's `AVAudioEngine`. On an iPad 2
  on iOS 6.1.3, the device probe `AudioVoiceProcessingProbe` (`frameworks/Backports/tests/device_probe/audio_voice_processing_main.m`, removed in #285 because it played sound on the phone) passed
  17 checks: voice processing switches on before the graph is built, the engine starts with the microphone, the mixer tap delivers 2048-frame
  mono 16 kHz chunks, the input tap delivers the same format, a muted input delivers only zeros, a bypassed one still delivers, and a
  played-back completion fires after the second of audio.
- Removal: a device run of a custom node playing through the engine.

### C13. Archives carry the URL of the source

- Stands in for: SceneKit's archive. A macOS archive of a source made with `initWithURL:` stores `url` as nil; the keys are otherwise the same as
  ours (`loops`, `positional`, `rate`, `reverbBlend`, `shouldStream`, `url`, `volume`).
- Gaps: our archive keeps the URL, so a source decoded from it plays. Apple's archive of the same source decodes to a source with no URL, which
  cannot play.
- Not checked on the host any more: the host test `audio_test.m` was removed in #285, because it played tones on the machine. It checked: the archive keys equal the macOS keys, and flags and values survive a round trip.
- Removal: a decision to match Apple's nil `url`, or to keep the URL as the only way to play after decode.

### C14. Velocity is a finite difference of positions

- Not a stand-in: SceneKit has no velocity of its own, so the velocity is the difference between the last two positions, and zero for the first
  sample. Listed for visibility.

### C15. Reverb needs the ASA procedures when the blend is above zero

- Stands in for: the reverb of `AVAudioEnvironmentNode`, through the ASA send of OpenAL (`alcASASetSource`, `rvsl`). A blend of zero needs no ASA.
- Gaps: the ASA procedures are not exported from `OpenAL.framework` on 6.1.3 (`_alcASASetSource`, `_alcASASetListener` and `_alcASAGetSource` are
  absent as exports). They are resolved at run time with `alcGetProcAddress`, and a device without them raises
  `NSInternalInconsistencyException` on a start with a blend above zero. On the emulator the three procedures resolve (C16); no real-device
  check is in the tree.
- Not checked on the host any more: the host test `audio_test.m` was removed in #285, because it played tones on the machine. It checked: host readback of the send through `alcASAGetSource`.
- Removal: that check passing on a real 6.1.3 device.

### C16. The OpenAL device path, the audio session and streaming run only on the host and the emulator

- Stands in for: the output path of `AVAudioSession` and `AVAudioPlayer`, which SceneKit uses on the device. The OpenAL device, the ExtAudioFile
  decode, source playback and stream playback run on the macOS host and on the 6.1.3 emulator.
- Gaps: no `AVAudioSession` category is set, so output follows the default session (mute switch, other audio). On the emulator (iPhone4,1)
  the runtime case `frameworks/Backports/tests/runtime/cases/scenekit_audio.m` (removed in #285, it played sound on the phone) passed its positive mode: OpenAL opens an output device,
  `ALC_EXT_ASA` is present, the three ASA procedures resolve through `alcGetProcAddress`, ExtAudioFile decodes a 2 s tone at 8000 Hz, and a
  source and a stream start and finish on their own. The tone fits its 3 s window with about 0.2 s of guest time to spare. The kernel reads the
  IO proc deadline (`CoreAudioHle::next_io_proc_deadline`) each time it chooses its next wakeup, so a callback in flight does not hide it; the
  IO proc keeps the grid of its start time (C22). Behaviour under host load is not checked.
- Checked: the emulator case (positive and negative modes). The host tests of these paths no longer play sound (#285): `action_run_test.m` has no audio cases, and `audio_test.m` was removed.
- Removal: a run on a real iPhone 4S with the mute switch set and other audio playing.

### C17. SCNView adopts SCNSceneRenderer; two members raise, and three properties store their value without effect

- Stands in for: the members of `SCNSceneRenderer` that have no GLES counterpart. Implemented natively: `hitTest:options:` (CPU ray picking
  against the triangles of the scene, with the search modes, back-face culling, bounding boxes, category masks and texture coordinates per
  channel), `isNodeInsideFrustum:withPointOfView:` and `nodesInsideFrustumWithPointOfView:` (world bounds against the frustum of the point of
  view), `prepareObject:shouldAbortBlock:` and `prepareObjects:withCompletionHandler:` (build the GL meshes and textures of an object ahead of a
  frame), `presentScene:withTransition:incomingPointOfView:completionHandler:`, `showsStatistics` (an FPS label over the view),
  `temporalAntialiasingEnabled` (the accumulation of C20 while the frame is still), `autoenablesDefaultLighting` (the renderer's implicit light,
  off by default as on iOS), `currentViewport` (the size of the last render), `workingColorSpace` (the device RGB space the GLES output is in), and
  `colorPixelFormat`, `depthPixelFormat`, `stencilPixelFormat` and `currentRenderPassDescriptor`, which are Metal objects: a GLES view has no Metal
  device, so they answer invalid or nil, as `device` does.
- Still raises: `overlaySKScene` and `audioEnvironmentNode`. Their classes are absent from the 6.1.3 image: the shared cache has no `SKScene` and
  no `AVAudioEnvironmentNode` string, and the image has no `SpriteKit.framework`. Each raises `NSInternalInconsistencyException` naming the member.
- Stored, with no effect: `loops` (C23) and `debugOptions` (C24). `usesReverseZ` always reads NO: the GLES renderer keeps the normal depth
  range, and setting YES is reported once and ignored.
- Gaps: `hitTest` tests triangle elements only, and `boneNode` is nil (no skinning). `showsStatistics` shows the frame rate only.
  `temporalAntialiasingEnabled` accumulates the samples of C20 while the frame is still; Apple's reprojection is not modelled.
  `autoenablesDefaultLighting` lights every draw in the scene uniformly, not from a light placed at the camera.
- Checked: `frameworks/Backports/tests/SceneKit/picking_test.m` (ray against triangle and box, back faces, frustum planes and box containment,
  index and vertex reads). The runtime case `frameworks/Backports/tests/runtime/cases/scenekit_members.m` checks each implemented member on the
  emulator and is registered in the runtime suite.
- Removal: a passing run of `scenekit_members`, and for the two raising members, a 6.1.3 image that has the class (none does), or a decision to
  drop the members.

### C18. sceneTime and playing run on a wall clock with an offset

- Stands in for: SceneKit's scene timeline. `sceneTime` is the wall time plus an offset while playing, and it is held while `playing` is NO;
  `setSceneTime:` sets it, and the frame's animations and delegate callbacks use it.
- Gaps: there is no timeline, so `loops` has no meaning here and raises (C23). The offset model holds the time across pauses and sets it on the
  wall clock; SceneKit's own timeline has durations and a scene-wide clock that are not modelled.
- Checked: host tests of `RevenantSCNClock` (`frameworks/Backports/tests/SceneKit/clock_test.m`): defaults, set while playing and paused, resume
  from the held time, and repeated pauses.
- Removal: a scene timeline with durations, replacing the wall clock.

### C19. audioEngine is the engine of custom audio nodes only

- Stands in for: the engine SceneKit uses for its audio. `SCNView.audioEngine` returns the shared `AVAudioEngine` that custom `AVAudioNode`
  players attach to (C10, C12). Source players play through OpenAL and are not on this engine, so attaching to it does not affect them.
- Gaps: a caller that expects SceneKit's own engine to hold every player finds only the custom ones.
- Not checked on the host any more: the host test `audio_test.m` was removed in #285, because it played tones on the machine. It checked: the node attach test.
- Removal: moving source players onto the same engine, or documenting the split as the intended API.

### C20. Jittering accumulates up to eight samples while the frame does not change

- Stands in for: the jittering of SCNView, which SceneKit performs automatically to reduce aliasing. Here each frame renders one sample of an
  eight-sample Halton sequence (the projection is shifted by up to half a pixel in clip space) and blends it into an accumulation buffer with
  weight 1/(n+1). The accumulated image is drawn to the drawable. `temporalAntialiasingEnabled` (C17) uses the same accumulation while the frame
  is still.
- Gaps: the accumulation restarts whenever the sceneTime, the scene or the point of view changes, so an animated frame is one jittered sample and
  shows the shift rather than a refined edge. Apple's timing and sample count are not known. The buffers are RGBA8, so the average drifts by up to
  one level per step. The accumulation uses a mix shader between two ping-pong textures, not blending: blending with `GL_CONSTANT_ALPHA` draws
  nothing on the emulator. No test runs the GLES path on a real device.
- Checked: `frameworks/Backports/tests/SceneKit/jitter_test.m` (the sample range, the eight-frame period, the weights and the mean of a running
  average). On the emulator the render case (C21) shows edge pixels with jittering and none without, and an identical centre.
- Removal: a device run that renders a still scene with jittering on and off and compares its edges, and a check of the animated case.

### C21. The GLES draw path on the emulator

- The `SCNPlane` builds a grid of positions, normals and texture coordinates with triangle indices. The jitter path presents to the framebuffer
  that is passed in: it does not read `GL_FRAMEBUFFER_BINDING`, which the emulator's GLES does not support. The accumulation uses the mix shader of
  C20.
- Gaps: the guest must be linked with the project's ld64; the Apple default linker produces binaries that trap with SIGILL on the emulator. The
  renderer there is SwiftShader, so no device GPU is checked.
- Checked: the runtime case `scenekit_render` (`frameworks/Backports/tests/runtime/cases/scenekit_render.m`) passes on the emulator. The plain
  snapshot and the jittered one differ in their edge pixels and have an identical centre.
- Removal: the same case passing on a real 6.1.3 device.

### C22. Late audio buffers are counted and logged, not replayed

- Stands in for: the device's catch-up of late audio. When an IO proc callback runs late, `CoreAudioHle` skips the grid points it missed
  (`io_proc_timeline_after`) and adds them to `underruns` in the IO proc registration. The count is printed as `underruns=` on the existing
  `[coreaudio-device] io-proc` lines, next to `callbacks=`.
- Gaps: the missed buffers are not replayed, so the guest hears them as a gap; the count is in the log, not returned to the guest.
- Checked: `emulator/tests/unit/io_proc_timeline_test.cpp`: delayed callbacks record underruns, every grid point is either played or an underrun,
  and the negative control shows the old schedule drifting off the grid. No test reads the log field back.
- Removal: delivering the due buffers to catch up, or a guest-visible count.

### C23. `loops` is stored and has no effect

- Stands in for: `SCNSceneRenderer.loops`, which restarts playback when the scene timeline reaches its end. The clock has no timeline end (C18), and
  nothing in the backport marks where the animations' content ends.
- Gaps: the value reads back as it was set and defaults to YES, as Apple's does, but playback never reaches an end, so neither value changes
  anything.
- Checked: the runtime case `scenekit_members` reads `loops` back after setting it to NO and to YES. The effect is not checked, because there is none.
- Removal: a scene timeline whose end is the last animation's end, so that NO stops `playing` there and YES wraps `sceneTime` to the start; a test
  that runs an animation past its end with `loops` set each way.

### C24. debugOptions is stored and draws no debug geometry

- Stands in for: the `SCNDebugOptions` overlays: wireframe, bounding boxes, physics shapes, light extents, skeletons and cameras. The value is kept
  and read back; no debug geometry is drawn, and `SCNDebugOptionRenderAsWireframe` does not change the image.
- Gaps: every option is a no-op. `RenderAsWireframe` and `ShowWireframe` could be drawn on the GLES renderer with `GL_LINES` over the triangle
  indices of each element, which the renderer already holds.
- Checked: the runtime case `scenekit_members` reads back `SCNDebugOptionShowWireframe` after it is set. No image is compared.
- Removal: drawing `RenderAsWireframe` and `ShowWireframe` on the GLES renderer, with a snapshot test that the wireframe image differs from the solid
  one; or documenting each remaining option as unsupported, with the member answering NO for it.

## Vision and text recognition

The text recognizer is described in [Vision text recognition on iOS 6](../../explanation/backports/vision-text.md). C25 covers the requests
that are not text.

### C25. Vision requests beyond the iOS 6 image-analysis engines

- Stands in for: `VNDetectRectanglesRequest`, `VNClassifyImageRequest`, `VNGeneratePersonSegmentationRequest`,
  `VNGenerateForegroundInstanceMaskRequest`, and the barcode symbologies other than QR and PDF417.
- Why: iOS 6 Core Image has face detection, but no rectangle, built-in image-classification, or subject-segmentation engine. Barcode requests use
  zxing-cpp for QR and PDF417 (`frameworks/Backports/src/Vision/VNBarcodeDecoder.mm`); the other symbologies are not implemented.
  `VNRecognizeTextRequest` is implemented with Tesseract and is not listed here (C26 to C36).
- Behavior: unsupported requests and unsupported requested barcode symbologies complete with `VNErrorUnsupportedRequest` in `VNErrorDomain`.
- Checked: generated QR and PDF417 fixtures test decoded payloads, symbology, normalized bounds, and corner coordinates. No accuracy comparison
  of barcodes against Apple's Vision is in the tree.
- Removal: an iOS 6 implementation checked against the corresponding Vision requests.

### C26. Tesseract's accurate models stand in for Vision's accurate text recognizer

- Stands in for: `VNRecognizeTextRequest` at the accurate level, for every revision, language and region of interest.
- Why: iOS 6 has no text recognizer, so the backport reads the text with Tesseract 5.5.3 and the pinned tessdata_best LSTM models.
- Behavior: the text matches macOS Vision on the fixtures exactly. Line and word boxes deviate from Vision's in normalized coordinates by at most
  0.0323 (`uk.png`) against a tolerance of 0.04. The boxes are Tesseract's segmentation, so a region with another line structure may split or join
  lines differently from Vision.
- Checked: `frameworks/Backports/tests/Vision/text_test.mm` compares each fixture with macOS Vision on the same image.
- Removal: an iOS 6 implementation of Vision's own recognizer, checked against macOS Vision on the same fixtures.

### C27. The fast models stand in for Vision's fast text recognizer, with misreads

- Stands in for: `VNRequestTextRecognitionLevelFast` for the six languages of macOS's fast list: `en-US`, `fr-FR`, `it-IT`, `de-DE`, `es-ES` and
  `pt-BR`.
- Why: tessdata_fast is Tesseract's fast LSTM model set, the nearest match to Vision's fast engine.
- Behavior: the fast models misread characters: `42` reads as `A2` in `de.png`. The fast check accepts an edit distance of up to 0.2 of the expected
  length; the accurate check is exact. Russian and Ukrainian are refused at this level, as on macOS.
- Checked: `text_test.mm` runs the fast fixtures with that tolerance.
- Removal: a fast engine checked against macOS Vision on the fixtures without the edit-distance allowance.

### C28. Word ranges, confidence, candidates and line text stand in for Vision's observations

- Stands in for: `VNRecognizedTextObservation` as Vision builds it: character ranges, Vision's confidence values, and the candidates of
  `topCandidates:`.
- Why: Tesseract reports lines and words, with a confidence per word; the backport maps them onto Vision's types.
- Behavior: word ranges cover Tesseract's words, so `10:30` is one word where macOS Vision reports two. A word whose text is not found in the line
  text is skipped. The confidence is the mean of Tesseract's word confidences divided by 100, so it is continuous where Vision's are 0.5 or 1.0.
  `topCandidates:` returns one candidate per line. The text of a line is Tesseract's own line text, so the spacing of Latin text is kept.
  `minimumTextHeight` is applied to the line boxes.
- Checked: `text_test.mm` checks the expected lines, word ranges and boxes of each fixture. The confidence values are not compared with macOS Vision.
- Removal: a character-level segmentation of the line, and a confidence mapping checked against Vision's values on the fixtures.

### C29. Dictionary toggles and a user-words file stand in for language correction and custom words

- Stands in for: `usesLanguageCorrection` and `customWords`.
- Behavior: `usesLanguageCorrection = NO` turns off Tesseract's dictionaries (the `load_*_dawg` variables, set in
  `frameworks/Backports/src/Vision/VNTextRecognizerCore.cpp`). That approximates Vision's behaviour; it is not Vision's algorithm. `customWords`
  is written to a file in `NSTemporaryDirectory()`, named by a hash of the words, and read by Tesseract as `user_words_file`.
- Checked: none against macOS Vision for either option.
- Removal: a correction checked against macOS Vision on the fixtures with correction on and off, and a custom-word test against Vision's output.

### C30. Nearest models stand in for the identifiers Tesseract has no model for

- Stands in for: the Vision identifiers that have no Tesseract model of their own.
- Behavior: `yue-Hans` and `yue-Hant` read with `chi_sim` and `chi_tra`; `ars-SA` with `ara`; `no-NO`, `nn-NO` and `nb-NO` with `nor`; `vi-VT`
  with `vie`. The vertical models `chi_sim_vert` and `jpn_vert` are not packaged, so Tesseract logs that it cannot find them and reads horizontal
  text.
- Checked: none against macOS Vision for these identifiers; the fixtures contain no Cantonese, Najdi Arabic or vertical text.
- Removal: a model for each identifier, or the vertical models packaged and checked on vertical fixtures.

### C31. The CJK spacing rule approximates the spacing of Tesseract's words

- Stands in for: the spacing between Chinese and Japanese words in Vision's text.
- Why: Tesseract puts a space between each Chinese or Japanese word unit, and Vision does not.
- Behavior: the backport drops a space when both neighbours are ideographs or kana (U+3040 to U+30FF, U+3400 to U+9FFF, U+F900 to U+FAFF). Without it
  the Chinese fixture reads `你 好 世界`. Hangul is not covered.
- Checked: `text_test.mm` on the Chinese and Japanese fixtures.
- Removal: spacing taken from Vision's own rule, checked on the fixtures, or a Tesseract output without the extra spaces.

### C32. A cropped copy stands in for the region of interest

- Stands in for: `regionOfInterest` as Vision applies it inside the image.
- Why: Tesseract's `SetRectangle` returns no lines for a region that starts at row 0.
- Behavior: the region is copied into its own buffer before recognition, and the boxes are shifted back by the region's origin. Each call copies the
  region once.
- Checked: `text_test.mm` checks the region fixture (region {0, 0.6, 1, 0.4}).
- Removal: a Tesseract region that reads a region starting at row 0, checked on the fixture.

### C33. A Core Image luma plane stands in for Vision's grayscale input

- Stands in for: the luminance Vision recognises from.
- Why: Tesseract reads one 8-bit plane. Core Image renders the image as RGBA8 and the plane is its luma, `(306 R + 601 G + 117 B + 512) >> 10`,
  with the orientation applied afterwards.
- Behavior: the luma of a photograph may differ from Vision's. For each call the RGBA scratch is 4 bytes per pixel and the plane is 1 byte per
  pixel; both are released when the call returns, since `RevenantVisionTextLines` drains its own autorelease pool.
- Checked: the fixtures pass. The luma is not compared with Vision's.
- Removal: a plane checked against Vision's input on the fixtures, or a plane rendered without the RGBA scratch.

### C34. A recognition engine is kept for the life of the process

- Stands in for: Vision's loading and unloading of its models for each request.
- Why: loading a Tesseract model is slow on the device, so the engine is kept per datapath, language, user-words file and correction setting,
  and replaced when any of them changes.
- Behavior: after the first recognition the engine stays resident between calls. The host test prints `LEAK` lines at exit because the engine is
  still allocated when the leak checker runs. The engine is held as a raw pointer.
- Checked: the device probe, three calls in one process (see the explanation page linked in the Vision section).
- Removal: a load and unload per request, checked for time and memory on the device.

### C35. Tesseract and Leptonica are built for iOS with reduced features and a NEON patch

- Stands in for: the text engine's libraries on iOS 6, which have no packaged OpenMP runtime, image codecs or training tools.
- Why: Tesseract is built with `-DOPENMP_BUILD=OFF`, Leptonica without its codecs, and the TIFF probe is answered in the build
  (`LEPT_TIFF_RESULT`, `LEPT_TIFF_COMPILE_SUCCESS`, `packages/t/tesseract/xmake.lua`). Tesseract finds NEON at run time only through `getauxval`
  or `elf_aux_info`, which Darwin lacks, so the compiled NEON matrix path is not selected by default.
  `packages/t/tesseract/patches/5.5.3-apple-neon-sysctl.patch` reads `hw.optional.neon` on Apple ARM instead.
- Behavior: Tesseract runs on one of the two A5 cores. Leptonica prints `pixReadMemTiff`, `bmfCreate` and `changeFormatForMissingLib` on stderr;
  none changes a result. With the patch the NEON path is selected (`dotproduct neon`), and the text is unchanged.
- Checked: the device probe with `DOTPRODUCT=neon` and `DOTPRODUCT=generic` on the two-line image.
- Removal: an OpenMP build of Tesseract for iOS, which lets the LSTM use both cores, or a Tesseract release that reads `hw.optional.neon` on Darwin,
  which drops the patch.

### C36. The recognition time stands in for Vision's latency on the device

- Stands in for: the latency of `VNRecognizeTextRequest` on the device, which Apple's engine provides.
- Why: Tesseract's LSTM runs on the A5 CPU, and its page analysis runs first. The dominant cost is not profiled.
- Behavior: on the iPhone 4S the accurate level takes seconds for a two-line fixture and tens of seconds for a 12-line page; the fast level is
  faster than the accurate one on the same fixtures.
- Checked: the device probe, three calls per configuration, on the iPhone 4S (dual A5, iOS 6.1.3).
- Removal: a profile that names the dominant cost on the device, and a change that brings a 12-line page below a stated target with the accurate
  fixtures unchanged.

## Build

### C37. armv7 Objective-C `-Wformat` warnings are not errors

- Stands in for: `-Werror` on the `-Wformat` class, for the Objective-C targets whose upstream copts set `-Werror` (14 generated targets). The
  generator adds `-Wno-error=format` only when `is_arch("armv7")`, so the relaxation is armv7-only. Every other `-Werror` stays strict, and no source
  is edited.
- Why: on armv7 (ILP32) `NSInteger` is `int`, the same width as `long`, so passing an `NSInteger` to `%ld` is the same size and benign at runtime.
  Clang still reports the type mismatch as `-Wformat`, which `-Werror` makes fatal, for example in `submodules/LegacyComponents/Sources/PGPhotoProcessPass.m`.
- Behavior: the format warnings stay warnings on armv7. Swift `-warnings-as-errors` is unchanged. The `LegacyComponents` target still fails on a
  different error, `UIActivityIndicatorViewStyleMedium` (iOS 13), which this entry does not cover.
- Removal: a source change that passes `-Wformat` on armv7, or a decision to keep `-Werror` strict for these targets.

## WebKit find

The find backport stands in for the find of WebKit behind `UIFindInteraction` (iOS 16). It runs on the system `UIWebView` on iOS 6.

### C38. Page search is injected JavaScript, not WebKit's find

- Stands in for: the find of WebKit. The backport injects a script that walks the text nodes of the page in document order, splits the matches and
  wraps them in spans (yellow for matches, orange for the current one).
- Gaps: the DOM changes while a search is active (split text nodes and wrapping spans), so a page script that reads its own text nodes can see the
  change. Matches inside iframes, shadow roots and text generated by CSS are not found.
- Checked: a Mac Catalyst `WKWebView` probe gives the same counts as native find on the same pages (5, 1, 0 and 5, and the backward wrap from none
  to 4). Not checked on iOS 6 `UIWebView`.
- Native find on iOS 6.1.3: the `UIWebView` document view answers `findString:options:` through its `WebView`, and
  `markAllMatchesForText:caseSensitive:highlight:limit:` counts the same matches as the script. The backport does not use it; whether it scrolls
  the page is not checked.
- Removal: a device run on the iPhone 4S with the same counts, and a check that a page script still reads its text after the search is cleared.

### C39. Search results come by polling, not from the page

- Stands in for: the result callback of `UIFindInteraction`. The session starts a 0.05 s `NSTimer` that calls `poll()` in the page until the search
  reports done, then posts `RevenantFindSessionResultsDidChange`. A step asked for during a search waits for the search to finish.
- Gaps: up to 50 ms of latency after the last batch. The timer runs only while a search is active and stops on clear.
- Checked: the Catalyst run gives the same counts as the synchronous search (C38).
- Removal: a page-side notification from the batch loop in place of the timer, or a device run that shows the period is not visible.

### C40. The obstruction and the keyboard overlap are set by hand

- Stands in for: the bottom obstruction that `UIFindInteraction` computes from its navigator and the keyboard. The navigator places itself above
  the keyboard from `UIKeyboardWillChangeFrameNotification` (frame from `UIKeyboardFrameEndUserInfoKey`, converted to view coordinates) and gives the
  session its height plus the overlap through `revenant_setBottomObstruction:`.
- Gaps: the keyboard path is checked only with the frame that the notification reports; keyboard overlap is not checked on a device. The
  navigator's height is a constant, 44 pt, or 88 pt with the replace row.
- Checked: the first-scroll centring uses `innerHeight` minus the obstruction. In the Catalyst probe it centres the middle page's first match at
  713, native at 718.
- Removal: a device run with the keyboard up during a find session, comparing the centred position with native `WKWebView` on the same page.

### C41. The navigator is the backport's own view, not Apple's find bar

- Stands in for: the find navigator of `UIFindInteraction` (iOS 16), which does not exist on iOS 6. `RevenantFindNavigator` is a plain `UIView`
  (`frameworks/Backports/src/UIKit/UIFindInteraction.m`) with previous and next chevrons (U+2039 and U+203A), a search field, a count label, a close
  control, and the replace row when it is requested.
- Gaps: the look, tint and spacing are the backport's own, and the navigator does not use the system's find bar animation. Its colours follow the
  trait collection only as far as the UIKit backport delivers trait changes.
- Checked: the Catalyst comparison and the layout dump of the find test app.
- Removal: a review of the navigator against a native find bar on iOS 16 and a device screenshot on iOS 6.1.3.

### C42. Page calls are synchronous on iOS 6

- Stands in for: the asynchronous `evaluateJavaScript:` of `WKWebView`, which `UIWebView` does not have. The backport evaluates
  `stringByEvaluatingJavaScriptFromString:` on the main thread, so each `poll()`, `step()` and `clear` call blocks the caller for its duration.
  The search itself is batched through `setTimeout` inside the page, 200 text nodes per tick, so no single call walks the whole page.
- Gaps: a `poll()` or `step()` call that runs during a long batch waits for that batch to finish on the page side. The batch size of 200 is not
  tuned on a device.
- Checked: the counts are identical with batching (Catalyst). The blocking time per call is not checked on iOS 6.1.3.
- Removal: a device measurement of the blocking time per call and of the batch size, and a batch size chosen from it.

### C43. No behaviour of the find backport has run on an iOS 6 device

- Stands in for: the iOS 6 runtime of the find backport: `UIFindInteraction` and `UIFindSession` on the UIKit backport, `WKWebView`'s
  `findInteraction` over `UIWebView`, and the page script on the iPhone 4S's WebKit.
- Gaps: the find test app has no results from an iOS 6 device. The symbol gate checks names, not behaviour.
- Checked: none on a device for the backport. The host tests pass (`backports_avfoundation`, `backports_uikit`, the symbol gate).
- Removal: a device run of the find test app whose results file has the counts of C38 and the centred offsets of C40.

## WebKit and page policy

### C44. `WKWebpagePreferences` stores JavaScript and content-mode choices the engine does not apply

- Stands in for: `WKWebpagePreferences.allowsContentJavaScript` (JavaScript off for one page) and `preferredContentMode` (desktop or mobile rendering
  for one page).
- Gaps: both values read back as set. The engine has one JavaScript state and one rendering mode for every page, so a page always runs JavaScript
  and renders the same way whatever the value. Setting `allowsContentJavaScript` to NO logs once, and setting `preferredContentMode` at all logs
  once (`frameworks/Backports/src/WebKit/WKWebpagePreferences13.m`).
- Checked: none. No test reads these two members back or loads a page with JavaScript off.
- Removal: an engine that applies a per-page JavaScript state and rendering mode.

### C45. The document-start hook is assumed to run before the page's own scripts

- Stands in for: `WKUserScriptInjectionTimeAtDocumentStart`, for every main-frame load, through the WebKit1 `webView:didClearWindowObject:forFrame:`
  delegate callback (`frameworks/Backports/src/WebKit/WKWebView.m`).
- Gaps: the callback is meant to run before the page's own scripts. That order is assumed, not tested on a device.
- Checked: none for the WebKit1 hook.
- Removal: a device run that shows a document-start script ordered before the page's scripts on a `file:` load, a `data:` load, a history load and a
  network load.

## AVFoundation

### C46. Swizzled `AVCaptureMetadataOutput` and `AVCaptureSession` methods add QR codes on iOS 6

- Stands in for: a QR path on the iOS 6 metadata output, which the release lacks; the class is present, so the overlay cannot add a type. `+load` in
  `frameworks/Backports/src/AVFoundation/AVCaptureMetadataOutput+MachineReadableCode7.m` replaces six implementations with `method_setImplementation`:
  `availableMetadataObjectTypes`, `metadataObjectTypes`, `setMetadataObjectTypes:` and `setMetadataObjectsDelegate:queue:` on
  `AVCaptureMetadataOutput`, and `addOutput:` and `removeOutput:` on `AVCaptureSession`. Each replacement calls the implementation it replaced.
- Why it cannot be avoided: an iOS 6 system class's existing methods have no link-time override, and the backport keeps the standard API shape, so
  an app's own `AVCaptureMetadataOutput` code gets QR unchanged.
- Widens: `availableMetadataObjectTypes` lists QR on iOS 6 whether or not the app asks for it. The getter and setter otherwise pass through to the
  system: while QR is not requested and no internal output runs, the native implementations receive the arrays the app passed. Each metadata output
  also keeps a weak session reference, which is inert.
- Checked: the iOS 6.0 class inventory (see `docs/reference/backports/AVFoundation/README.md`) lists the owning classes of the six selectors and shows
  no QR path. The iOS 6.1.3 shared cache exports one metadata object type constant, `AVMetadataObjectTypeFace`, and no QR constant.
  `BackportsQRMetadataProbe` checks that a face request leaves the session with one output and a QR request adds one, and that the type reads back.
- Removal: a system hook that makes QR available on iOS 6 `AVCaptureMetadataOutput`, which the 6.0 inventory shows does not exist; or an explicit
  backport class the app opts into instead of the transparent standard API.

### C52. AVPlayer volume and mute are a per-item gain, kept in place by swizzled player methods

- Stands in for: the player-level gain of iOS 7's `AVPlayer.volume` and `isMuted`. The iOS 6 player has only the private `_setVolume:`, which moves the
  volume of the whole device. `frameworks/Backports/src/AVFoundation/AVPlayerVolume7.m` stores the state on the player and applies it as the private
  `AVPlayerItem.volumeAdjustment` of each item the player holds. `+load` replaces `replaceCurrentItemWithPlayerItem:` on `AVPlayer` and
  `insertItem:afterItem:`, `removeItem:`, `removeAllItems` and `advanceToNextItem` on `AVQueuePlayer` with blocks that call the original and then
  re-apply or release the gain.
- Why the replaced methods cannot be avoided: the FigPlayer properties of the system hold a user volume, a user mute and a full mute (the device's),
  and a volume only on a playback item, so there is no player-level gain to set. The player does not notify an item that it joined it, so the gain
  is set where the app attaches the item.
- Widens: while the volume is below 1 or the player is muted, every item of the player carries a changed `volumeAdjustment`. An app that reads that
  private value sees ours, and one that sets it afterwards is overwritten at the next application. The app's `audioMix` is not touched. An audio tap of
  the app sees the sound before the gain.
- Checked: `frameworks/Backports/tests/AVFoundation/player_volume_test.m` on the host (its `--negative` run fails) and on the device (target
  `PlayerVolumeTest`). The test reads the gain the items carry. A device probe, `PlayerSignalProbe`
  (`frameworks/Backports/tests/device_probe/player_signal_main.m`, removed in #285 because it played a tone), plays a tone and meters it with the phone's microphone; the levels order the
  cases, but the microphone path compresses, so they are not a calibrated gain. The backport's gain, the audio-mix mechanism and a change during
  playback order as expected.
- Removal: none for iOS 6: a player-level gain, or a notification that an item joined a player, neither of which the 6.0 and 6.1.3 inventories show.

### C53. `AVAssetTrack.minFrameDuration` is the shortest sample duration, read from one pass over the track

- Stands in for: the stored minimum frame duration of an iOS 7 track. `frameworks/Backports/src/AVFoundation/AVAssetTrackFrameDuration7.m` reads every
  sample of the track once with a passthrough `AVAssetReader`, keeps the shortest positive duration and caches it on the track.
- A composition track (`AVCompositionTrack`, which the SDK redeclares for Swift, so it needs its own implementation) takes the shortest frame of the
  source tracks of its non-empty segments, each scaled by the segment's time mapping. That answer is not cached.
- Gaps: the first call on a track costs a pass over its samples, on the thread that asks, and the time grows with the bytes of the track. A track
  that cannot be read (no asset, reader failure) gives `kCMTimeInvalid`. A composition track costs one pass per distinct source track on every call.
- Why a pass is still needed: the FigTrack, FigAssetReader and FigPlayer property lists of 6.0 and 6.1.3 hold no stored minimum frame duration (they
  have the nominal frame rate, the natural size, the time ranges and the format descriptions only). The sample cursor that a track keeps inside the
  media server is not an exported symbol, and no AVFoundation class on the device holds one.
- A track counts as visual when its media type is video or it has the visual characteristic. On the iPhone 4S a composition video track answers NO to
  `hasMediaCharacteristic:AVMediaCharacteristicVisual`, because it carries no format description, while its media type is video.
- Checked: `frameworks/Backports/tests/AVFoundation/track_frame_duration_test.m` on the host and on an iPhone 4S, on a clip with unequal frame
  durations, played by a composition track, with an empty segment, stretched to twice its length, and as an audio track.
- Removal: none for iOS 6; the system does not store the value, and no cheaper route exists.

### C57. `AVCaptureSessionPresetInputPriority` reaches iOS 6 as the video preset of the chosen format's size, by replaced methods of `AVCaptureSession`

- Stands in for: the iOS 7 preset under which a session leaves the device's active format as the application chose it.
- Why it cannot be avoided: iOS 6 refuses the value with an exception, its session replaces the active format by its preset's when it starts, and the
  methods exist in the system, so a category would not be defined to win. `+load` swaps `canSetSessionPreset:`, `setSessionPreset:`, `startRunning`,
  `commitConfiguration`, `removeInput:` and `dealloc` (`method_setImplementation`), only where the system exports no
  `AVCaptureSessionPresetInputPriority`.
- Widens: `sessionPreset` shows the preset in use where the application set InputPriority; a 420f choice is captured as 420v; a size no video preset
  captures is captured as High; a change in a running session waits for the next commit or start.
- Checked: the device probe `CaptureInputPriorityProbe` (`frameworks/Backports/tests/device_probe/capture_formats.device`) on the iPhone 4S, and the
  runtime case `avfoundation_capture_format` (`frameworks/Backports/tests/runtime/cases/avfoundation_capture_format.m`).
- Removal: a session of iOS 6 that keeps the chosen format, which the system does not have.

## Colour and graphics

### C47. `UIKeyboardAppearanceLight` is the Default appearance on iOS 6

- Stands in for: `UIKeyboardAppearanceLight`, which the SDK declares as value 2 for iOS 7. The lowered header in `toolchain/modules/apple/lowered.lua`
  (lines 131 to 137) declares it `UIKeyboardAppearanceLight API_AVAILABLE(ios(6.0)) = UIKeyboardAppearanceDefault`, so the value is 0. On iOS 6 the
  keyboard has one light appearance, Default, and one dark one, Alert (value 1, the same as Dark).
- Gaps: the light and default appearances are one value on iOS 6, so an app cannot tell them apart there, and nothing else changes.
- Checked: the iOS 27.2 SDK header `UIKit.framework/Headers/UITextInputTraits.h` declares the three values and the alias of Alert to Dark. The enum
  constants are not exported symbols, so the 6.1.3 cache cannot show them.
- Removal: none for iOS 6. The mapping is the iOS 6 behaviour, not a stand-in for a missing one.

### C49. IOSurface is a CPU buffer on iOS 6, with no kernel surface behind it

- Stands in for: the IOSurface C API (`IOSurfaceCreate`, lookup, lock and unlock, base addresses, plane accessors, values, use counts, purgeable
  state), which iOS 6 lacks. `frameworks/Backports/src/IOSurface/IOSurfaceCPU.m` implements the SDK's `IOSurfaceRef.h` signatures over one `calloc`ed block per surface.
  The CF type is registered through CoreFoundation's `_CFRuntimeRegisterClass` and `_CFRuntimeCreateInstance`, which the iOS SDK exports but does not
  declare; the class descriptor is declared in the file.
- Gaps: a surface is visible to `IOSurfaceLookup` only inside its process; there are no global surfaces and no mach ports, so
  `IOSurfaceCreateMachPort`, `IOSurfaceLookupFromMachPort`, the property maximum and alignment queries, the component and subsampling queries and
  `IOSurfaceAllowsPixelSizeCasting` are not exported and fall to the skeleton's abort stub. A lock counts nested locks and bumps the seed on a write
  unlock, but does not exclude other threads. Unlocking an unlocked surface returns `kIOReturnBadArgument`, where the system returns
  `kIOReturnNotLocked`, which this SDK does not declare. `IOSurfaceSetPurgeable` records the state; volatile reclaims nothing, and empty zeroes the
  buffer. Rows are aligned to 16 bytes and the allocation is not page-rounded; macOS aligns rows to 128 and rounds allocations to pages, so the row
  stride differs from the system's while the values match. Without a bytes-per-element key, only BGRA (4), RGhA (8) and L008 (1) are inferred from
  the pixel format. Values are stored as given; the colour space is an opaque property.
- Checked: `frameworks/Backports/tests/IOSurface/main.c` prints the same output against the macOS framework and against this file, except for the
  row stride and the allocation size. Compiled for armv7 and arm64 at `-target *-apple-ios6.0` against the iOS 26.2 SDK, with no warnings.
- Removal: none for iOS 6. The Metal path (C50) and the layer path (C51) copy this buffer to and from the GPU and the screen; a device with shared
  IOSurface memory would make both copies unnecessary.

### C50. An IOSurface texture is a GL texture copied from the surface and synchronised at commit

- Stands in for: `-newTextureWithDescriptor:iosurface:plane:`, which binds the surface's memory to the GPU. The surface is a CPU buffer on iOS 6
  (C49), which CoreVideo cannot bind, so the texture is an ordinary GL texture filled from the surface's bytes (`frameworks/Backports/src/Metal/RevenantMetalTexture.m`).
- Gaps: the texture is a copy. It is uploaded when it is created and again whenever the surface's seed changes, which happens on each write unlock.
  Rendering into it, or blitting into it, marks it dirty; a committed command buffer then reads each dirty texture back into the surface with
  `glReadPixels`, once per commit rather than per draw, and clears the mark. A CPU write without lock and unlock is not seen. A CPU write that lands
  while the GPU has unsynchronised rendering keeps the GPU result, and logs it. Only 8-bit RGBA and BGRA, 2D, one level and one plane are supported.
- Checked: all `frameworks/Backports/src/Metal/*.m` files compile for armv7 and arm64 with iOS 6.0 and the target's flags; the Metal host test
  `binary_archive_test` passes. The surface path is not run against GL ES: the host has no GL ES context, and no device or emulator run covers it.
- Removal: none for iOS 6. The layer path (C51) reads the surface's bytes after the commit that rendered into it.

### C51. An IOSurface assigned to a layer's contents is shown as a CGImage copied from the surface

- Stands in for: `-[CALayer setContents:]` with an `IOSurfaceRef`, which iOS 6 does not show from a CPU buffer. `frameworks/Backports/src/Metal/CALayer+IOSurfaceContents.m`
  swaps `setContents:` for a replacement in `+load`, the same way the other swizzles in the backports do. Only a value whose `CFGetTypeID` is
  `IOSurfaceGetTypeID()` is converted. `nil` and every other value, including a `CGImageRef`, reach the original method unchanged: same object, no copy,
  same arguments. The MetalEngine of the consuming app sets `layer.contents` to a surface only when its surface id changes, and to `nil` when the layer
  has no surface, so the conversion runs on those changes; the refresh below covers the writes in between.
- Conversion: under `IOSurfaceLock` with `kIOSurfaceLockReadOnly` the bytes of the rows (`IOSurfaceGetBytesPerRow` times the height) are copied once
  into a `CFData`, which backs a `CGDataProvider` and a `CGImage` with 8 bits per component, 32 bits per pixel, device RGB and premultiplied alpha.
  BGRA is `kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst`; RGBA is `kCGImageAlphaPremultipliedLast`. The original method receives the
  image, which Core Animation retains; the converter releases its own reference at once. The layer keeps the surface, retained, and the seed it read
  under the lock, in an associated object. A `nil` value, or any value that is not a surface, drops that association and the layer's entry in a weak
  registry.
- Per frame: `RevenantIOSurfaceLayersRefresh()` runs at the end of `RevenantMetalSynchroniseSurfaceTextures()`, once per committed command buffer (C50),
  and rebuilds the image of each registered layer whose surface seed has changed since its last conversion. A layer whose seed is unchanged keeps its
  image and costs one seed read. Setting the same surface with the same seed does not rebuild the image either.
- Threads: a conversion runs on the main thread. A call from another thread, or a refresh from a commit made on another thread, is dispatched
  asynchronously to the main queue, so the layer changes after the call returns. The order of a background set against a later main-thread set is
  not kept. The registry is guarded by `@synchronized`.
- Gaps: the layer's `contents` reads back as the `CGImage`, not the surface. Formats other than 8-bit BGRA and RGBA (for example the 64-bit half-float
  surface used for an extended-range pixel format) are passed on unchanged, so they show nothing on iOS 6. The image has no scale, and
  `contentsScale` is left as the layer has it. A surface changed on the CPU without a lock and unlock is not seen until the next write unlock. The change
  reaches the screen at the next Metal commit, not at the write.
- Checked: `frameworks/Backports/tests/QuartzCore/iosurface_contents_test.m` runs on macOS against the native QuartzCore with the swizzle installed,
  12 checks: a `CGImage` keeps its identity, `nil` clears, a BGRA surface becomes a `CGImage` with its bytes, the same surface and seed keep the
  image, a write is shown after the refresh, an unchanged seed keeps the image, a `CGImage` set after a surface stops the refresh, an unsupported
  format is passed on, and a surface set from a background thread appears on the main thread. Its negative run fails one check. The file compiles
  for armv7 and arm64.
- Cost per frame, derived from byte counts: a full-screen 960 by 640 BGRA surface is 2.46 MB. A refreshed layer adds one copy of that and one read
  by Core Animation when it uploads the image, about 5 to 7 MB of memory traffic per refreshed full-screen layer per commit, on top of the readback
  in C50. An unchanged layer adds only the seed read. The time is not derived: it depends on the A5's memory bandwidth, which is not known.
- Removal: none for iOS 6. A Core Animation that shows an IOSurface from CPU memory would make the swizzle and the copy unnecessary; this is not known for iOS 6.

### C54. `CIContext` render into a Metal texture draws through the GL framebuffer, except with no colour space under the default working space, and draws nothing into RGBA32F

- Stands in for: `-[CIContext render:toMTLTexture:commandBuffer:bounds:colorSpace:]` (with `+[CIContext contextWithMTLDevice:options:]` and
  `-[CIImage initWithMTLTexture:options:]`) on the GL-backed Metal backport. `frameworks/Backports/src/Graphics/CIContextMetal9.m` binds the framebuffer of
  the texture, clears the covered part to transparent and calls `drawImage:inRect:fromRect:` on a context whose output colour space is the call's colour
  space (made once per colour space from the options the app gave, and kept on the context). No copy through memory, no CPU pixel work.
- Open part 1, the memory route: a call with no colour space (`NULL`) on a context that was made without `kCIContextWorkingColorSpace` keeps the
  memory route, `render:toBitmap:colorSpace:NULL` and `replaceRegion:`: a copy of the frame through memory, which is slower than the draw. A draw
  cannot replace it: with the default working space, a context whose output is `NSNull` converts to device RGB exactly like one with the default
  output, and that differs from the memory route. The default working space cannot be named to set the output equal to it
  (`CGColorSpaceCreateWithName` gives NULL for `kCGColorSpaceGenericRGBLinear`, `kCGColorSpaceSRGB` and `kCGColorSpaceLinearSRGB` on the device).
  With a working space of `NSNull` or a given colour space the draw equals the memory route, so those take the framebuffer.
- Open part 2, RGBA32F: a render into an `MTLPixelFormatRGBA32Float` texture draws nothing, because the GPU has no framebuffer for it
  (`glCheckFramebufferStatus` returns 0x8cdd on the A5), and iOS 6.1.3 does not export `kCIFormatRGBAf` (RGBAh, RGBA8, BGRA8 and ARGB8 are present), so the
  bitmap route has no format either. The backport returns early for that format rather than reading the missing constant.
- Other differences kept: only the backport's own device and 2D textures work; the `commandBuffer` argument is not used, because the backport's encoders
  and the draw both issue GL commands on the same context, so a render is ordered with the passes before and after it. The GL state restored afterwards
  is the framebuffer binding, viewport, scissor box and enable, clear colour and colour mask; other state that `drawImage:` changes is not restored
  (a Metal pass sets its own).
- Checked: `CIMetalProbe` (`frameworks/Backports/tests/device_probe/ci_metal_main.m`) on the iPhone 4S passes its checks, and its `--negative` run
  fails. The values equal CoreImage's own memory render for the working spaces and colour spaces that take the framebuffer; a draw replaces what the
  texture held; a stale GL state before the draw changes nothing; and no GL error is raised. Not checked: a Metal pass of the backport reading the
  texture after such a render, and the consuming app's own frames.
- Gap, not a result of this path: a Metal texture of 4 by 2 or 8 by 2 texels does not read back what `replaceRegion:` wrote, while 4 by 4 and 2 by 2 do.
  The cause (texture backport or driver) is not diagnosed. The known gap is recorded in [CoreImage](CoreImage/README.md).
- Removal: a way to make `drawImage:` write working-space values (a named linear colour space, or an output of none that CoreImage honours under a
  default working space), or a Metal texture that CoreImage reads and writes directly; iOS 6 offers neither.

## Foundation

### C48. The download status is Current or NotDownloaded from `NSURLUbiquitousItemIsDownloadedKey`

- Stands in for: `URLResourceValues.ubiquitousItemDownloadingStatus` and `NSURLUbiquitousItemDownloadingStatusKey`, which iOS 7 introduced. The
  Foundation overlay getter in `toolchain/modules/apple/lowered.lua` returns the status through `NSURLUbiquitousItemDownloadingStatusKey` inside an
  `#available(iOS 7.0)` branch, and otherwise reads `NSURLUbiquitousItemIsDownloadedKey` (iOS 5 to 7, deprecated in the SDK as equal to Current):
  `.current` when the item is downloaded, `.notDownloaded` when it is not, and nil when the key is absent. The fallback builds those two values from the
  status names rather than naming the constants: iOS 6 does not export them, and the backport defines them with the same string values
  (`frameworks/Backports/src/Foundation/NSURL+UbiquitousItemTransfer.m`).
- Binding: iOS 6.0 and 6.1.3 do not have `NSURLUbiquitousItemDownloadingStatusKey`; no image in either dyld shared cache exports it. The header keeps
  it at iOS 7.0, so the import binds weakly and is NULL on iOS 6. Lowering it to iOS 6.0 would make the import strong and stop the image from loading on
  iOS 6. Foundation exports `NSURLUbiquitousItemIsDownloadedKey` on both releases, so it binds strongly; the header lowers its iOS 7 deprecation to
  iOS 5.0.
- Gaps: `.downloaded`, a local copy that is not the newest version, is never returned, because iOS 6 does not report it. Downloading, uploading and
  their errors are not mapped. The deprecated key is only as exact as iOS 6 is.
- Checked: the getter text was compiled against stand-in types at an iOS 7 target; the Swift overlay itself was not typechecked for iOS 6. The 6.1.3
  shared cache exports `NSURLUbiquitousItemIsDownloadedKey`, `NSURLUbiquitousItemPercentDownloadedKey`, `NSMetadataUbiquitousItemIsDownloadedKey` and
  `NSMetadataUbiquitousItemPercentDownloadedKey`, and no downloading-status key. The percent key is not used, because an iCloud item cannot be put in
  each state on the test device to check it.
- Removal: none for iOS 6. A device check of `.current` and `.notDownloaded` against a real iCloud file would replace the assumption that the deprecated key is accurate.

### C56. The iOS 6 `NSURL` escapes what macOS keeps in a host or port, and does not split a fragment off a URL without an authority

- Stands in for: the `NSURL` of iOS 17 and later holding a URL string as written. `frameworks/Backports/src/Foundation/NSURL+Encoding17.m`
  (`URLWithString:encodingInvalidCharacters:`) and `revenant_url_reference` (what the markdown backport uses for link destinations: the initialiser with a base URL) pass the string the parser
  wrote to `CFURLCreateWithBytes`, the one system call that accepts raw characters (`+[NSURL URLWithString:]` returns nil for a space, and
  `CFURLCreateWithString` too). The iOS 6 `CFURL` escapes some of them.
- Gaps: (1) a space, `|`, `[`, `]` or a lone `%` in a host or port, which macOS keeps in `absoluteString`, shows as `%20`, `%7C`, `%5B`, `%5D` or `%25`
  on the device; `host` returns the decoded text on both. (2) A URL with a scheme and no `//` (`a:b#f`, `mailto:a@b.c#f`, `a:b?x#f`): the device holds
  the `#` as `%23`, `fragment` is nil and `resourceSpecifier` carries it, where macOS has the fragment. Plain `+[NSURL URLWithString:]` of the system does
  the same, so this is the system's rule for such a URL, not a result of the backport. A relative reference that macOS resolves (`-a:b`, `+a:b`,
  `.mailto:a@b.c`, `1a:b`) is resolved with a `./` in front, so its `relativeString` is `./-a:b` where macOS has `-a:b`; the absolute string is the same.
- Checked: `UrlDumpProbe` gives the same URL strings on the device as on the host for the markdown corpus lines, and for generated lines differs only
  in the escapes of gap (1), where the strings decode to the same text. `MarkdownDumpProbe` (`frameworks/Backports/tests/device_probe/markdown_url_corpus.txt`)
  differs from the host only by the host-space escapes of gap (1); the text, the ranges and the presence of every link agree with the host.
- Removal: an iOS 6 `CFURL` that keeps these characters, which the system does not offer.

## URL parsing

The URL components parser that the `NSURLComponents` backport uses is checked against macOS on the corpus and on generated lines
(`frameworks/Backports/tests/url_components_oracle_test.lua`, with `frameworks/Backports/tests/url_components/fuzz.lua`), and on the device with
`UrlDumpProbe`: no differences in the components, and no differences in the URL form beyond the escapes described in C56. The parser is
`frameworks/Backports/src/Foundation/RevenantURLParser.m`; `frameworks/Backports/src/Foundation/NSURLComponents.m` keeps the string the parser accepted
and returns it from `string` until a setter changes the components. The IDNA host conversion uses ICU's UTS 46 functions, found at run time in
`/usr/lib/libicucore.dylib`.
