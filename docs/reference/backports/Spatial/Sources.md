# Spatial: sources and the Float twin

## The files

- `SpatialFoundation.swift`, `SpatialGeometry.swift`, `SpatialMatrix.swift`, `SpatialProtocol.swift` and
  `SpatialTransform.swift` hold each scalar-dependent family once, written for `Double`. Their `Float` half is not
  in the tree: `frameworks/Backports/tools/spatial_float.lua` writes it into the target's generated folder as
  `<Name>Float.swift`, from the Double text.
- `SpatialScalarIndependent.swift` holds what carries no scalar: `Axis3D`, `Dimension3DSet`, `SPEulerAngleOrder`,
  the un-parameterised protocols the two halves' concrete types are named through (`Primitive3D`,
  `Translatable3D`, `Rotatable3D` and the rest), and the two tolerances.
- `SpatialSIMDHelpers.swift` holds the helpers on `simd` that this release does not spell, written out for both
  scalars by hand: `identity3x3`, `first3`, `floor3`, `ceil3`, `indexOfFlip`, and the extensions on the matrices.

## The Float twin

The generator takes each Double file and rewrites it line by line:

- `Double` becomes `Float`; `simd_double...` becomes `simd_float...`; `simd_quatd` becomes `simd_quatf`.
- The C math is named per scalar: `Darwin.sin` becomes `Darwin.sinf`.
- Every type a Double file declares takes the suffix `Float`, and so does every reference to it. `defaultTolerance`
  becomes `defaultToleranceFloat`.
- A conformance list is the one place the two halves differ beyond names: the Float half names its protocols per
  scalar and drops the un-parameterised ones. The table in the tool holds the lists that differ, one per row.

The Float half's pi is `Float.pi`, the scalar's own constant, and not a Double value converted to Float.

## The matrices

- The matrices are column-major, as `simd` and every graphics API on the platform spell them. A point and a
  direction are column vectors on the right of the matrix, which is why the geometry types apply one with
  `simd_mul(matrix, vector)`, and why a vector of the affine four-by-three carries a `w` of zero where the
  four-by-four carries one.
- `simd` provides no `inverse` for a four-by-four at this deployment target. The inverse is Gauss-Jordan elimination
  with partial pivoting, on a flat row-major list with the matrix and the identity side by side. The entry (row, column)
  of the matrix is at `row * 4 + column`. The pivot for a column is the largest entry down it. A column whose largest
  entry is zero leaves the matrix singular, which is the only way the inverse fails.
- The quaternion arithmetic is done on the four numbers a quaternion is made of, in the order real part then
  imaginary part. The SDK's `SPRotation3D` is a union of a `simd_double4` and a `simd_quatd`, so the arithmetic runs on
  the vector and the quaternion is only ever a reading of it.

## The geometry and the transformations

- Each geometry type is a union of a named struct and a `simd` vector in the SDK's C headers
  (`usr/include/Spatial/Structures.h`), so every `vector` member is that storage read one way or another, and a
  `simd_packed_*` initialiser fills it side by side.
- The algorithms are the SDK's C headers' own (`usr/include/Spatial`), named at each one. Where the SDK's Swift
  interface and the running system disagree, the backport follows the running system.
- `SPRay3DMake` normalises a direction that has a length and keeps a direction of zero length at zero. Normalising
  unconditionally would turn a zero direction into NaN components: `Ray3D(origin: .zero, direction: .zero).direction`
  is `(0, 0, 0)`, and its `isZero` is true.
- An affine transformation's `isRectilinear` checks that its three-by-three part turns only by whole quarter turns:
  the angle of its quaternion, reduced modulo a quarter turn, must be below `spatialDefaultTolerance()`.
