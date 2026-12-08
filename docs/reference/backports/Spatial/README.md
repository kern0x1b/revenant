# Spatial: what is built here, and what is compared

`frameworks/Backports/src/Spatial` is the source of the `Spatial` module that `xmake.lua` builds into `libswiftSpatial.dylib`, for a
release that has no Swift module of its own: the SDK carries Spatial for arm64 only, and every release this runtime targets is armv7.
The five files that hold a scalar-dependent family are written once, for `Double`. The `Float` twin of each is generated at configure
time from its Double text, as [the sources](Sources.md) describe.

The module builds for `armv7-apple-ios6.1.3` with the recipe's flags, against the armv7 standard library of the Swift runtime.

## Spellings the port uses

- The C library's math is named per scalar and through `Darwin` (`acos` beside `acosf`). This runtime's Foundation is
  swift-corelibs-foundation and declares no math, so `Foundation.acos` would reach `double acos(double)` and every Float call would be
  a type error.
- Transformations compose on the right: `a.rotated(by: b)` is `b * a`.

## Comparison with Apple's Spatial

The comparison builds one file of 943 values twice, against Apple's Spatial.framework on the macOS host and against this module, and
compares them number by number. The harness is not in the tree. Its last run recorded 940 values that agree, 3 named divergences and
no other difference. Nothing in this module is claimed verified beyond that run.

The three divergences, with the host's value, the port's value and the reason:

| value | host | port | why |
| --- | --- | --- | --- |
| `d.rotation.eulerAngles.xyz.z` | 0.61327141523361206 | 0.61327139037901746 | the last term of the extraction, on a matrix the two sides print the same seventeen digits for; the other two terms agree to one ulp |
| `d.rotation.eulerAngles.zxy.y` | 0.40688398480415344 | 0.40688398209126875 | the last term of that order's extraction, on the same matrix; six formulas computed on it, the Float-rounded ones included, reach no better than 4e-9 |
| `f.description` | `(radians: 0.5235988)` | `(radians: 0.52359873)` | the Float half's degrees to radians rounds three ulps from the host's, on operands both sides agree on; `Float.pi` prints 3.1415925 either way |

No tolerance is widened for these. The comparison matches the three values exactly, so a difference anywhere else fails.

## Apple's surface the module does not carry

Compared with the host's interface (the harness is not in the tree): the coordinate-space family (`CoordinateSpace3D`,
`CoordinateSpaceValue3D`, `WorldReferenceCoordinateSpace`), `swingTwist`, `slerp`, `spline`, `changeBasis(from:to:)`,
`Point3D.unapplying(_: ScaledPose3D)`, `ProjectiveTransformable3DFloat.applying`, the C-level `__SPEulerAngleOrder.pitchYawRoll`, and the
per-axis `minX`/`midX`/`maxX` of `Rect3DFloat`.

The module carries these names, which Apple's surface does not declare: `AffineTransform3D.applying`, `ProjectiveTransform3D.matrix3x3`,
`Rotation3D.affineTransform`, `Rotation3D.isUnit`, `Rotation3D.rotation(to:)`, `EulerAngles.vector`, `Rect3D.mid`, `Rect3D.merged`,
`Ray3D.contains`, `Point3D.uniformlyScaled`, `Vector3D.translated`, `SphericalCoordinates3D.isZero`, `Vector3D.vector`/`simd`, and
`ProjectiveTransform3D.scaleComponent` as a `SIMD4` where Apple's is a `Size3D`.
