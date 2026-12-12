# Nested frameworks in the lowered overlay

A framework nested in another, such as `MPSCore.framework` inside `MetalPerformanceShaders.framework`, is reached by a
framework-style include of its parent's header. `MetalPerformanceShaders.h` imports `<MPSCore/MPSCore.h>`.

Clang resolves that include next to the including file. Under the overlay the including file is the copy that the
lowering writes, so the lookup runs in the copied tree. The copied tree must therefore hold the headers of every
framework nested in a mapped framework.

The overlay copies every header of each framework nested under a framework whose `Headers` folder it maps
(`nested_headers_of_changed` in `toolchain/modules/apple/lowered.lua`). The copies hold the SDK's own text, so the
lowering does not change them. `frameworks/Backports/tests/lowered_vfs_test.lua` asserts that `MPSCore.h` is copied.
