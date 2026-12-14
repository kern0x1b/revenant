# The machine: the shared folder, the cache and the build folder

How a build uses this machine's disk, what lives where, and how to give space back.

## What lives where

Everything revenant writes outside its sources goes into two folders, the shared folder and the cache. Packages are in neither:
xmake installs them into its own global folder, `XMAKE_GLOBALDIR` or `~/.xmake` (see [the README](../../README.md)).

The **shared folder** holds what checkouts share. It is the absolute folder named by `REVENANT_STORE`, and without that variable
it is the `.cache` of the checkout (`toolchain/modules/revenant/cache.lua`). Checkouts share an analysis only when they
name the same shared folder (see [Sharing between checkouts](#sharing-between-checkouts)).

| Entry of the shared folder | What it is |
| --- | --- |
| `backports/<key>` | the Backports analysis the checkouts share ([Which analysis to share](#which-analysis-to-share)) |

The **cache** holds the rest. Each working tree has its own: `REVENANT_CACHE` names it, and otherwise it is the `.cache`
of the working tree the command runs in, so a linked worktree has its own (git ignores it). The firmware is not in it:
it is a package ([Firmware](#firmware)). Scratch is not in it either: `workspace.fresh` makes a folder of its own for
each run under `build/scratch/` (`toolchain/modules/revenant/workspace.lua`). `toolchain/modules/revenant/cache.lua`
finds the main checkout from any worktree (for the list of checkouts). A file several runs read or write is written
under a temporary name and renamed over its target, so no run reads another's half-written file.

| Folder of the cache | What it is |
| --- | --- |
| `emulator-slots` | the lock files that bound how many emulators run at once |
| `emulator` | the emulator's folders: `golden.noindex` (golden images), `images.noindex` (the images cloned from them) and `cache.noindex`; `REVENANT_EMULATOR_ROOT` names another folder |
| `backports/<key>` | this checkout's copy of the Backports analysis |
| `corpus` | data read from applications and devices (`REVENANT_CORPUS_ROOT` names another folder) |

The build outputs are outside both folders: the `build/` folder of each checkout and worktree, which xmake makes, and
each `.xmake/` folder that git ignores.

An emulator run clones the golden root file system. Its TMPDIR is `tmp` inside its run folder. When the run ends, pass or
fail, its root file system clone, its TMPDIR and its runtime folders are removed, unless `--keep` is given; the run folder
keeps its results and verdict.

## How to free disk

Disk use is in the folders of [What lives where](#what-lives-where) and in the `build/` folder of each checkout.

1. Look at what takes the room:

       du -sh build .cache

   `du` counts an APFS clone at its full size, so the sum can be above what the disk holds.

2. Remove what no build uses. This branch has no command that sweeps the cache, the shared folder or the scratch folders:
   `toolchain/modules/revenant/retention.lua` holds the sweep rules (a seven-day age and an open-file check with `lsof`),
   but nothing calls it. Check that no process has a file open in a folder (`lsof +D <folder>`), then remove the folder.
   Build outputs of a worktree that is gone can be removed with the worktree.

Remove packages with xmake's own commands rather than by deleting their folders by hand.

## Clones

The freed size is the change in free space on the volume, not the sum of `du`. Clones share their blocks, so `du` counts a
clone's full size although it frees nothing. A clone (`cp -c -p`, or `ditto` within one volume) takes no free space;
`cp -p` takes the full size.

There is no clone across volumes, so a copy from a disk image is real. Every emulator image is a clone
(`emulator.clone` is `cp -c -R`), and the files the emulator copies into its image use `cp -c -p` too. The firmware's
root filesystem is copied once per package out of its disk image, with `ditto`; each emulator image after that is a clone of it.

## Sharing between checkouts

Checkouts share one folder for the Backports analysis when they name it in `REVENANT_STORE` (an absolute path); see
[What lives where](#what-lives-where) for the default.

**Keep the shared folder and the cache apart.** `REVENANT_CACHE` and `REVENANT_STORE` are read as two folders. Nothing in
`toolchain/modules/revenant/cache.lua` refuses a cache that is the shared folder or sits inside it, so keep them apart by hand.

**A project's `xmake-requires.lock` has one section per platform and architecture.** With
`set_policy("package.requires_lock", true)`, `toolchain/modules/revenant/packaging.lua` reads the section of the slice being
built, and stops with the reason when the section is missing. The fix is to build the project once for that slice, so that
xmake writes the section, and to commit it with the pin.

### Firmware

The firmware a build, a test or the emulator reads is an `iphoneos-firmware` package, installed like any other package
into xmake's global folder. Its restore images are downloaded from Apple's servers by its recipe (`packages/i/iphoneos-firmware`).

### Which analysis to share

The Backports analysis (the facts of each framework, `.cache/backports/<key>`: one TSV per framework, `constant_intros.tsv`,
`install_names.tsv`) is keyed by content: by the SDK, the compiler, the digester and the four tools that write them
(`ast.lua`, `facts.lua`, `public.lua`, `sdk.lua` of `frameworks/Backports/tools`). A file under a key is the file every
checkout would write there. `constant_intros.tsv` is made in four shard processes (`facts.lua constant-intros`); the parent
merges the shards in framework order, so the file does not depend on the shard count.

The shared folder keeps one copy of each, `<REVENANT_STORE>/backports/<key>`, and `toolchain/modules/revenant/analysis_cache.lua` moves files
between it and the checkout with APFS clones (`cp` where the volume cannot clone): `restore` clones in the files the shared folder
holds under the keys of the installed SDKs and the checkout lacks, `publish` clones out the files the shared folder lacks. A file is never overwritten. Every file arrives by a rename out of a staging folder `.analysis-<id>` next to its
destination. The writer of a facts file asks `analysis_cache` for the canonical file in the shared folder and writes there only
when it is absent, under its own lock; readers get an APFS clone of it.

The clang modules the digester builds while it reads the Swift frameworks are kept in `scratch-<key>` of the logs folder
(`build/generated/backports/logs`), removed when the extraction ends, also when it fails.

The facts key sees clang by the text of `clang --version` and the digester by its size and sha256 (`sdk.lua`). A clang
replaced in place with one that prints the same version line does not move the key: remove `<REVENANT_STORE>/backports/<key>` and
the folder in the checkout after such a change.

### The skeleton's input key

`frameworks/Backports/tools/generate.lua` publishes the skeleton under a versioned folder and keeps `skeleton` as a
pointer to the current version. The input key lives in `.input-key` inside that version. A later generator whose key is
the same stops before it reads any facts or scans `src/`: it prints `skeleton: inputs unchanged (<key>), generation skipped under <path>`
and changes nothing. The key covers the content of every input the generator reads: all files under
`frameworks/Backports/tools/` and the lowering lists in `toolchain/src/lowering/` (including the generated `device-globals.txt`), all files under `frameworks/Backports/src/`,
every file under `toolchain/modules/revenant/` that the tools import, `frameworks/Backports/xmake.lua`, the iOS 6.1.3 device class
inventory, the facts cache folder named by `sdkfiles.cache_key(sdk)`, the list of framework names whose facts must be
present, and `REVENANT_GEN_SDK` and `REVENANT_BACKPORTS_LIBRARIES`. A missing input yields no key, which runs the generation.
The key is content-addressed: the folder of a worktree is not an input. The generated `.m` files include `revenant_alias.h`
by a path relative to the skeleton folder, so that the path a compile names does not depend on the checkout.

## Build each package once

A package's key is its build hash: the platform, the architecture, its configs and the toolchain names. A package whose code
is in this repository puts a digest of the files that make its output into a readonly config, so the key changes exactly
when those files do. Third-party packages have no digest: each is pinned by its url and its commit or checksum, and its
key follows from those. Regenerate the digests as the last step before a commit: a digest is a function of its inputs at
the time it runs, and an input edited afterwards (a source, a tool, or a generated list such as
`toolchain/src/lowering/lowered-members.txt`) leaves it stale. `toolchain/tools/recipe_digests.lua` rewrites every one of
them from the list `RECIPES` of `toolchain/modules/revenant/digest.lua`, which names each recipe and its inputs. The packages that carry one:

| Package | Digest config | Made from |
| --- | --- | --- |
| `swift-runtime` | `recipe` | `port/digest.lua`: the recipe, its modules, its patches and the lowered text of the headers the runtime build reads |
| most packages whose code is in this repository, for example `swiftui`, `network`, `tipkit` and `backports` | `sources` | `port/digest.lua`: the recipe and the sources it builds |
| `ffmpeg-hevc`, `createml`, `musickit`, `swift-data` | `recipe` | `port/digest.lua`, with the inputs named for it in `RECIPES` |
| `iphoneos-sdk` | `additions` | what the recipe adds to the SDK |

`swift-runtime`'s digest does not take the whole member set (`lowered-members.txt`, `device-members.txt`). It holds what the
build reads: `toolchain/src/swift-runtime/reads/lowered-reads.txt` lists every SDK header the runtime build reads, and the
digest hashes the lowered text of exactly those headers, next to the recipe and its modules. A header outside the list is
replaced in the runtime's overlay by an `#error` that names it. The Swift overlays (`Foundation`, `AVFoundation`) are lowered
from the pinned swift sources; `toolchain/src/swift-runtime/reads/swift-overlay-reads.txt` lists every lookup the lowering
makes, and a lookup outside the list fails the build. After a change that adds a read, run the runtime build once with
`REVENANT_RUNTIME_READS_RECORD=<folder>` to record the lookups, copy `swift-overlay-reads.txt` from that folder into
`toolchain/src/swift-runtime/reads/`, add the header the `#error` named to `lowered-reads.txt`, and run
`toolchain/tools/recipe_digests.lua`. The recording switches the lookup check off, so an install made with
`REVENANT_RUNTIME_READS_RECORD` set is not checked: build it again without the variable.

A change to documentation rebuilds nothing. `swift-runtime` takes `swift` as a host, private dependency
(`packages/s/swift-runtime/xmake.lua`); its recipe digest includes `packages/s/swift/xmake.lua`.

The build hash is described in [the packages reference](../reference/toolchain/packages.md#the-build-hash).

The emulator's golden images under `golden.noindex` are published by swapping a link to a generation folder
(`toolchain/modules/revenant/generations.lua`): a new image is built beside the old one, the name is swapped to it in one rename,
and the replaced generation stays for `REVENANT_GENERATION_GRACE` seconds (an hour by default) and while something holds it.

Swift caps its link jobs at one for each 10 GiB of memory (`toolchain/modules/revenant/parallel.lua`;
`REVENANT_LINK_JOBS` overrides it).

## Build outputs of worktrees

A fresh worktree has no `build` folder, and each one builds its own objects. This branch has no compile cache: no
ccache shim and no `backports.cached` rule exist, so a worktree compiles the Backports from source.
