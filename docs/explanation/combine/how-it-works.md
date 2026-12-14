# How it works

Combine is not a fork. The code is OpenCombine's, built on one upstream commit; what is ours is the
series of commits on the `patched/2026.10.19` branch of `revenant-ios/OpenCombine`. The `revenant@combine`
recipe in `packages/c/combine/` pins the head of that branch and builds the patched sources inside revenant.

The recipe downloads the archive at that pin and merges the three upstream modules into one tree. The
commits carry only content edits. The layout of the tree is in
[the package reference](../../reference/combine/package.md#how-the-tree-is-laid-out).

There are two ways to take the package:

- `revenant@combine` as it is: the recipe compiles that tree against
  `revenant@swift-runtime` and installs `libCombine.a`, `libCombineHelpers.a` and
  the `Combine` module.
- `revenant@combine` with `sources = true`: the recipe installs only the tree, and
  the project compiles it. No target in the repository sets this option.
