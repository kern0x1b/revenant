# How it works

Combine is not a fork. The code is OpenCombine's, pinned at one upstream commit; what is
ours is the patch series in `packages/c/combine/patches/`, applied by the `revenant@combine`
recipe in `packages/c/combine/`, which builds the patched sources inside revenant.

The recipe fetches OpenCombine at its pinned commit, applies the patches in order, and merges
the three upstream modules into one tree. The patches carry only content edits. The layout of
the tree is in [the package reference](../../reference/combine/package.md#how-the-tree-is-laid-out).

There are two ways to take the package:

- `revenant@combine` as it is: the recipe compiles that tree against
  `revenant@swift-runtime` and installs `libCombine.a`, `libCombineHelpers.a` and
  the `Combine` module.
- `revenant@combine` with `sources = true`: the recipe installs only the tree, and
  the project compiles it. No target in the repository sets this option.
