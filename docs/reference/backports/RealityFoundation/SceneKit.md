# RealityFoundation and RealityKit below iOS 8.0

Both overlays are not backported below iOS 8.0. Their packages (`packages/r/realityfoundation`, `packages/r/realitykit`) refuse on load
at a lower deployment target, rather than link an image that loads a framework the release lacks. The open gap is listed in
[the Backports README](../../../../frameworks/Backports/README.md).

## What the overlays need

- Both libraries load SceneKit.framework: libswiftRealityFoundation imports 13 symbols of it and libswiftRealityKit 3 (SCNGeometry,
  SCNGeometryElement, SCNGeometrySource, SCNMaterial, SCNNode, SCNScene, three semantics constants, three lighting models,
  SCNMatrix4Identity, SCNHitTestResult, SCNView).
- The iOS 6.1.3 dyld cache has no SceneKit, so an image that loads it fails at launch on that release.
- The Backports SceneKit library (`frameworks/Backports/src/SceneKit`) provides `-[SCNView hitTest:options:]`
  (`RevenantSCNPicking.m`), `+[SCNNode nodeWithGeometry:]` (`SCNNode.m`) and the `SCNHitTestResult` category of `RevenantSCNPicking.h`.
- `RealityKit`'s `ARView` uses the hit test for every gesture on an entity (`frameworks/Backports/src/RealityKit/ARView.swift`), and
  `RealityFoundation`'s `SceneKitBridge.swift` uses `SCNNode(geometry:)`.

What is open: the overlays are linked ahead of the framework with a weak load of it, and the Backports SceneKit library has to cover every
symbol listed above on iOS 6.1.3 before an overlay can be built below iOS 8.0.

## Audio

`frameworks/Backports/src/RealityFoundation/` has no audio file. The RealityFoundation audio types (`AudioResource`, `AudioFileResource`,
`AudioPlaybackController`, `AudioEngine`) set `AVAudioPlayerNode.volume` twice. The SDK declares `volume` through `AVAudioMixing`, which is
`API_AVAILABLE(ios(8.0))`, and the port's `AVAudioPlayerNode` (`frameworks/Backports/src/AVFoundation/RevenantAVAudioEngine.h`) declares no
`volume`. The audio types need a `-[AVAudioPlayerNode volume]` implementation in the Backports before they can be built for iOS 6. Until then
they are not in the tree.
