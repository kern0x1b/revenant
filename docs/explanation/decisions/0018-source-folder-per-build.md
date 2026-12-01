# 0018: A package builds from pinned archives in a tree that leaves with the install

Status: accepted; the shared cache folder, the clones and downloads which stay, and the missing cleanup step are
superseded by [0026](0026-the-store-keeps-what-a-project-uses.md)

## Context

xmake keeps a package's downloaded source and the tree it unpacks in `<cache>/packages/<month>/<letter>/<name>/<version>`,
a folder named by the package and its version, not by the build. Two builds of one package (the libcxx of two
applications, whose configs or digests differ, so whose build hashes differ) installed by two xmake processes on one
store share it, and the second one unpacks over the files the first one is compiling: a patched source became the upstream
one in the middle of a compile and `libc++abi.1.0.dylib` failed to link with `___cxa_thread_atexit` undefined
(2026-11-20, two applications on one store).

A source tree kept in that folder also stays after the install, and a store that is built into again and again keeps
growing by trees nothing reads.

## Decision

- A source is a pinned archive: `add_urls` and `add_versions` with its sha256, and `add_resources` for each further
  upstream. xmake keeps the downloaded archive, unpacks it for an install and removes the unpacked tree itself once the
  install has passed its test.
- Two recipes are still git clones: `packages/w/webkit`, a partial checkout of the trees it names, and
  `packages/x/xmake`, with its submodules. xmake removes only what it unpacked from an archive, so their clones stay in
  the cache after the install.
- llvm, libcxx, swift-runtime and swift, whose builds are long and patch their own sources, call
  `own_cache(package)` (`modules/package_recipes.lua`) from `on_source`. It sets the package's `cachedir` to a folder
  named by a hash of the platform, the architecture, the requested version and configs, and every file of the recipe's
  folder, so two builds that differ in any of these do not share a folder. Every other recipe works in the folder xmake
  gives it.
- No recipe copies its own source tree. A recipe that needs a resource at a place in its tree moves it there
  (`place_resource`), or moves it into the build folder (`take_resource`). swift-runtime copies the `share/swift-source`
  of the installed compiler into its build tree (`os.vcp`) to patch it, and the copy leaves with that tree.
- A build tree is inside the unpacked source, or is a folder the recipe names to xmake as `cleanable_sourcedir`
  (`build_folder`; swift moves its whole tree into one, because its build script writes beside the sources), which xmake
  removes with the sources.
- No xmake patch, no lock and no cleanup step.

## Consequences

- Two builds of one package that differ in what the folder is named by run at once on one store, each in its own
  sources.
- An archive is downloaded and stored once for each such folder, not once for each version.
- An install that fails keeps its tree, which is what a developer reads; the next install of that package unpacks it
  anew, so an interrupted build starts again from the beginning. The compile cache is what makes that cheap.
- Open ([#29](https://github.com/kern0x1b/revenant/issues/29)): every recipe without `own_cache` still works in
  `<name>/<version>/source`. Two builds of one version with different build hashes, installed at once on one store,
  unpack there over each other, and a successful install of one removes the source while the other is still building.
- What remains of the race for the recipes with `own_cache`: the folder is named before the dependencies are resolved,
  so two builds with the same recipe and the same requested configs but different versions of a dependency have
  different build hashes and still share it.
- Two builds of one build hash never meet: xmake holds `<installdir>.lock` from the download through the install.

## Enforced by

`toolchain_light/source_lock_test`: two processes install two builds of one package, the second unpacking while the first
is building. With the folder xmake gives them (the control) the first one compiles the unpatched source; with `own_cache`
both compile the patched one. The same file runs two processes that install one build hash, with and without `own_cache`:
the second one must not be installing while the first still is, and the first one must see its patched source to the end.
