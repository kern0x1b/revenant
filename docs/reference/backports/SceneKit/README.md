# SceneKit on iOS 6: particle systems and the Swift module

iOS 6 has no SceneKit. The backport (`frameworks/Backports/src/SceneKit`) is a set of Objective-C classes with the SDK's
names, and a Swift module of the same name for the parts of SceneKit that the SDK has only in Swift.

## SCNParticleSystem

`SCNParticleSystem` carries the SDK's whole data model. A program that configures a system compiles at armv7 iOS 6.0, and
the values read back as written: the intensity and its variation (`particleIntensity`, `particleIntensityVariation`),
birth direction and location, damping, collision, charge, mass, friction, bounce, the image sequence properties,
`local`, `writesToDepthBuffer`, `blackPassEnabled`, `fresnelExponent`, the idle and emission durations and their variations,
the spawned systems, `colliderNodes`, `handleEvent:forProperties:withBlock:`, the modifier add and remove calls,
`reset` and `+particleSystemNamed:inDirectory:`. The five enumerations (`SCNParticleBirthDirection`,
`SCNParticleBirthLocation`, `SCNParticleEvent`, `SCNParticleImageSequenceAnimationMode`, `SCNParticleModifierStage`) are
lowered with it. Coding and copying carry the properties.

Limit: the renderer does not draw particles. A system attached to a node keeps its configuration and draws nothing; the
renderer reports the count of such systems. The members are listed in `frameworks/Backports/modules/revenant/apple/lowering/lowered-members.txt`.

## The Swift module

`SceneKit.swift` is the Swift side that the SDK's overlay gives: `SCNVector3` and `SCNVector4` initialisers without labels
from `Float`, `CGFloat`, `Double`, `Int` and SIMD vectors, the conversions to SIMD, the `SCNMatrix4` and `simd` matrix
initialisers, `SCNGeometryElement(indices:primitiveType:)`, the `SCNGeometrySource` array initialisers, the
`boundingBox` and `boundingSphere` tuples of `SCNBoundingVolume`, `SCNSceneSource.entryWithIdentifier(_:withClass:)` and the
bridging of the three value types to `NSValue`. It is a Swift module named like the SDK framework, so it is built with
`-import-underlying-module` and its sources do not import it.

A consumer builds the `SceneKit` target of the `Swift` component and passes its module folder with `-I`, as it does for
`IOSurface` and `UniformTypeIdentifiers` (see `docs/explanation/backports/lowered-implemented-names.md`).

## Checks

`frameworks/Backports/tests/framework_overlay_test.lua` builds the module for armv7 at iOS 6.0 and typechecks
`frameworks/Backports/tests/SceneKit/overlay.swift`, which uses `SCNVector3` with and without labels and the particle
intensity properties. The simd accessors of `SCNNode` (`simdPosition` and the others, iOS 11) are not part of the module.

No test in the tree covers particle drawing or the particle data model at run time, and none runs on a device.
