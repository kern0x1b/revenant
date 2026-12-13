# The machine: one cache, one clean

How a build uses this machine's disk, what lives where, and how to give space back.

## What lives where

Everything revenant writes outside its sources goes into two folders.

The **store** holds the packages. It is one folder for the whole machine, `~/.revenant/store` (`REVENANT_STORE` names
another, as an absolute path). Every checkout and worktree reads and writes it, so a package key is built once per
machine, and the absolute paths in an install do not move (see [The shared store](#the-shared-store)).

| Folder of the store | What it is |
| --- | --- |
| `xmake/<key>` | the pinned and patched xmake, one folder per pin and patch set (`<key>.build.*` and `<key>.log` are `xmakew`'s build folders and logs) |
| `xmake-global/.xmake/packages` | the installed packages, `<letter>/<package>/<version>/<hash>` |
| `xmake-global/.xmake/cache/packages/<yymm>` | the folders builds work in, one folder per month; the folder of a build goes once it is installed, and stays when it fails |
| `xmake-global/.xmake/cache/downloads/<sha256>` | the downloaded archives, one copy each |
| `xmake-global/.xmake/users` | which installs each project resolves ([The package store](../reference/toolchain/store.md)) |
| `backports/<key>` | the Backports analysis the checkouts share ([Which analysis to share](#which-analysis-to-share)) |
| `ccache` | the compile cache of the Backports gate |
| `memo`, `suite-memo` | the remembered verdicts of prepush |
| `roots/*.txt` | the installs that other tools build against |

The **cache** holds the rest. Each checkout has its own: `./xmakew` sets `REVENANT_CACHE` to the `.cache` of the working
tree it runs in, so a linked worktree has its own `.cache` (git ignores it). `REVENANT_CACHE` names another folder. The
heavy part that never changes, the device releases of `.cache/dyld`, is not downloaded again per worktree: a device
configure clones it from another checkout (see [Which cache to clone](#which-cache-to-clone)). Scratch goes to
`.cache/scratch/<task>/`, and each run writes into a folder of its own, made with `workspace.fresh`. A file several
runs read or write is written under a temporary name and renamed over its target, so no run reads another's
half-written file. `toolchain/modules/cache.lua` finds the main checkout from any worktree (for the list of
checkouts). `./xmakew` links `xmake` and `xmake-global` of the cache to the store, so a tool that reads
`<cache>/xmake-global/.xmake/packages` reads the store's.

| Folder of the cache | What it is |
| --- | --- |
| `scratch/<task>` | the scratch of one task, written by the task and deleted when it ends |
| `dyld/<release>` | the shared caches and libraries of an iOS release, taken out of decrypted firmware |
| `firmware` | the firmware catalogue, downloads that resume, the root file systems (`rootfs/<device>/<release>_<build>`) and `work` |
| `emulator` | golden images, the images cloned from them and their host caches |
| `emulator-slots`, `devices` | the lock files that bound how many emulators run at once, and which run holds which device |
| `backports/<key>` | this checkout's copy of the Backports analysis |
| `corpus` | data read from applications and devices |

`REVENANT_EMULATOR_ROOT` and `REVENANT_CORPUS_ROOT` name folders elsewhere for the emulator and the corpus. The build
outputs are outside both folders: each `build/` and `.xmake/` that git ignores, in the main checkout, in every worktree,
and in every framework.

The firmware keeps only 6.1.3 and 6.0, and only armv7 within them; the scratch sweep (below) removes what is beyond that.

An emulator run clones the golden root file system. Its TMPDIR is `tmp` inside its run folder. When the run ends, pass or
fail, its root file system clone, its TMPDIR and its runtime folders are removed, unless `--keep` is given; the run folder
keeps its results and verdict.

## How to free disk

Disk use is in the two folders of [What lives where](#what-lives-where). In this order:

1. Look at what takes the room:

       du -sh ~/.revenant/store/* .cache/*

   `du` counts an APFS clone at its full size, so the sum can be above what the disk holds.

2. List what the sweep would remove, with the reason and the size. It reads only:

       ./xmakew l -P . tools/clean.lua --dry-run

3. Remove it:

       ./xmakew l -P . tools/clean.lua

   This removes the build outputs and the scratch of the checkouts, and the installs and build folders of the store that
   have had no user for seven days. `--all` removes the whole cache as well (see [One clean](#one-clean)). The sweep is safe
   while builds run. The rules are in [The package store](../reference/toolchain/store.md#the-sweep).

Do not remove installs by hand with xmake's own clean (`require --clean`). It sees only the installs that a target links,
so it can remove a toolchain or a binary package that a project uses.

## One clean

    ./xmakew l -P . tools/clean.lua [--dry-run]
    ./xmakew l -P . tools/clean.lua --all [--dry-run]

| Level | Removes | Keeps |
| --- | --- | --- |
| default | each worktree's ignored `.xmake` and `build`, the scratch folders of the cache, and of the store what has had no user for seven days | the rest of the store, the other folders of the cache |
| `--all` | the build outputs, everything under the cache and its links to the store, and of the store what has had no user for seven days | the rest of the store |

Only ignored and untracked build folders are removed: `git check-ignore` decides. The store is shared by every checkout
of the machine, so `clean` removes from it only by the rules of [the package store](../reference/toolchain/store.md): never
what a project, a tool, a running process or a kept install uses. With `--dry-run` it removes nothing and prints what of
the store no project uses.

## Scratch: kept while it is used, removed when it is not

`./xmakew` sweeps the scratch of finished tasks by itself, at most once a day, and prints what it freed:

    ./xmakew l -P . tools/clean.lua --scratch [--dry-run]

The sweep removes a folder `scratch/<name>` only when all three hold:

- no live worktree is named after it: the names come from `git worktree list` of the checkout, and the checkout's own
  name is always kept;
- nothing in it was modified in the last seven days (`find -mtime`);
- no process has a file open in it (`lsof -F n` lists every open path once, and the folder is matched against them).

The same run sweeps the package store, at most once a day for the whole machine
([The package store](../reference/toolchain/store.md)), and removes the firmware that the configured releases do not
need, with the same open-file check. If `lsof` fails, nothing is removed, and the command exits non-zero and says why.
The sweep records its run in `.cache/.scratch-swept`, and the wrapper runs it again only when that file is more than a day old.

The freed size is the change in free space on the volume, read with `df` before and after the sweep, not the sum of
`du`. Clones share their blocks, so `du` counts a clone's full size although it frees nothing. A clone (`cp -c -p`, or
`ditto` within one volume) takes no free space; `cp -p` takes the full size.

There is no clone across volumes, so a copy from a disk image is real. Every emulator image is a clone
(`emulator.clone` is `cp -c -R`), and the files the emulator copies into its image use `cp -c -p` too. The firmware's
root filesystem is copied once per release out of its disk image, with `ditto`; each emulator image after that is a clone of it.

Package installs clone too: the xmake patch in `packages/x/xmake/patches/` makes `os.cp` and `os.vcp` use `clonefile(2)`
for each regular file whose two volumes are the same. A destination that must be writable, a same-content check, another
volume, a symlink source or an existing destination uses xmake's ordinary copy. The bytes written are unchanged, so the
patch declares no build-output change and no package key moves.

## The shared store

All checkouts and worktrees of the machine share one package store: `~/.revenant/store`, or the absolute path in
`REVENANT_STORE`. The mechanism is in [The package store](../reference/toolchain/store.md#one-store-per-machine).

**Start every build with the `xmakew` of the checkout whose recipes it builds** (`$REVENANT_PATH/xmakew`), not with one
found on `PATH` or in another checkout. The recipes come from `REVENANT_PATH`, and the launcher and its xmake come from
the checkout whose `xmakew` runs. `./xmakew` sets `GIT_CEILING_DIRECTORIES` to the cache and the store, so git never looks
above them. `@addon/revenant/apple-ios` checks at load (`toolchain/modules/launch.lua`) that `REVENANT_STORE` is set and that
the store's package sources do not lie inside a git work tree which a ceiling does not hide. Otherwise it prints the
reason, names the `xmakew` to use, and stops before any package is installed.

**The cache and the store are two folders.** `REVENANT_CACHE` may not be the store, a folder inside it, or a link into it.
`./xmakew` refuses such a value, and `tools/clean.lua --all` would delete the store together with the cache. A cache that
holds an `xmake` or `xmake-global` folder of its own is refused: remove those two folders, and the next `./xmakew` makes the
links to the store.

**A project's `xmake-requires.lock` names the revenant repository of the `xmakew` that builds it.** With
`set_policy("package.requires_lock", true)`, xmake takes the recipes of every `revenant@...` package from the repository
and commit the lock records, not from `REVENANT_PATH`. `./xmakew` reads the `xmake-requires.lock` of the project it is
asked to build (`-P`, `--project`, else the checkout itself) and refuses, before anything starts, when a `revenant@` entry
names a local repository other than this checkout (paths compared after resolving links), or any repository at a commit
other than the checkout's `HEAD`. An entry that names the published repository by address is held to the commit only. The
fix: delete the lock, run the build once so that xmake writes a new one with this checkout as the repository, and commit it
with the pin. A lock without `revenant@` entries is not read further, and `--patchset` and `--build-xmake` do not check it.

### What a new cache lacks

A new cache has no `dyld` and no `firmware`; a task that reads them fetches them, or they are cloned from a cache that has
them with `cp -c -R -p` (an APFS clone). Two folders are needed by the checks:

- `<source>/dyld/6.1.3/classes_armv7.json`: the Backports generator decides from that file which SDK classes get a proxy,
  and stops without it.
- `<source>/firmware/rootfs/iPhone4,1/6.1.3_10B329`: the device runtime tests boot this root file system in the emulator.
  Without it every `backports_runtime` case fails.

`df -h /System/Volumes/Data` after a clone shows the cost: a clone takes little space until it is written to.

### Which cache to clone

`dyld` is the one part of a new cache that clones itself, at configure. The configure of an `iphoneos` build
(`toolchain/modules/apple/dyld_caches.lua`, `configure`) gives the checkout each release folder it lacks: the release
folder of `.cache/dyld` of the main checkout or of `.cache*/dyld` of another worktree (`git worktree list`) that holds a
`dyld_shared_cache_<arch>` with its `.source` note, or a `libraries_<arch>` folder, is copied into this checkout's
`.cache/dyld` with `cp -cR`, which makes APFS copy-on-write clones and takes no disk space. A release this checkout
already holds is left as it is. The copy goes through a staging folder and a lock.

A clone is refused, before any copy, unless its source is the cache of a checkout (a top that holds `xmakew`, with its
`.cache` folder at the top and no cache inside another one), and unless the source and the target are on one APFS
volume: `cp -c` would copy the bytes on any other volume, so the refusal names the volume instead. Volumes are compared by
their mount point (`df -P`), not by device number.

The firmware of the emulator and of `./xmakew firmware -P .` (the root filesystem, the kernelcache and the catalog) is cloned
the same way, but only when a command reads it, never at configure: a checkout takes the entry it needs from another
checkout, and downloads it only when no checkout holds it.

If no checkout holds the device release, configure stops and names the command that downloads it:

    ./xmakew firmware -P . --arch=armv7 fetch 6.1.3

`tools/dyld_caches.lua` runs the same step by hand and reports what it cloned.

    ./xmakew l -P . tools/dyld_caches.lua

The whole release folder comes with the cache: `classes_<arch>.json`, the selectors and the libraries outside the cache.
A clone taken while another checkout is writing `classes_<arch>.json` can hold a truncated file: remove the release folder
here and clone it again. A release no checkout holds is fetched with `./xmakew firmware -P . --arch=armv7 fetch <release>`.

### Which analysis to share

The Backports analysis (the facts of each framework, `.cache/backports/<key>`: one TSV per framework, `constant_intros.tsv`,
`install_names.tsv`) is keyed by content: by the SDK, the compiler, the digester and the four tools that write them
(`ast.lua`, `facts.lua`, `public.lua`, `sdk.lua` of `frameworks/Backports/tools`). A file under a key is the file every
checkout would write there. `constant_intros.tsv` is made in four shard processes (`facts.lua constant-intros`); the parent
merges the shards in framework order, so the file does not depend on the shard count
(`frameworks/Backports/tests/facts_parallel_test.lua`).

The store keeps one copy of each, `<store>/backports/<key>`, and `prepush` moves files between it and the checkout with
APFS clones (`cp` where the volume cannot clone). Before the first heavy check, the files the store holds under the keys of
the installed SDKs and the checkout lacks are cloned in; after the heavy checks, the files the store lacks are cloned out.
A file is never overwritten. Every file arrives by a rename out of a staging folder `.analysis-<id>` next to its
destination. The writer of a facts file asks `analysis_cache` for the canonical file in the store and writes there only
when it is absent, under its own lock; readers get an APFS clone of it.

The clang modules the digester builds while it reads the Swift frameworks are kept in `scratch-<key>` of the logs folder
(`build/generated/backports/logs`), removed when the extraction ends, also when it fails.

The facts key sees clang by the text of `clang --version` and the digester by its size and sha256 (`sdk.lua`). A clang
replaced in place with one that prints the same version line does not move the key: remove `<store>/backports/<key>` and
the folder in the checkout after such a change.

To run the same step by hand:

    ./xmakew l -P . tools/analysis_cache.lua [sync | restore | publish]

### The skeleton's input key

`frameworks/Backports/tools/generate.lua` publishes the skeleton under a versioned folder and keeps `skeleton` as a
pointer to the current version. The input key lives in `.input-key` inside that version. A later generator whose key is
the same stops before it reads any facts or scans `src/`: it prints `skeleton: inputs unchanged (<key>), generation skipped under <path>`
and changes nothing. The key covers the content of every input the generator reads: all files under
`frameworks/Backports/tools/` (including the generated `device-globals.txt`), all files under `frameworks/Backports/src/`,
every file under `toolchain/modules/` that the tools import, `frameworks/Backports/xmake.lua`, the iOS 6.1.3 device class
inventory, the facts cache folder named by `sdkfiles.cache_key(sdk)`, the list of framework names whose facts must be
present, and `REVENANT_GEN_SDK` and `REVENANT_BACKPORTS_LIBRARIES`. A missing input yields no key, which runs the generation.
The key is content-addressed: the folder of a worktree is not an input. The generated `.m` files include `revenant_alias.h`
by a path relative to the skeleton folder, because ccache's direct-mode key includes the path of a header named in the
source.

## Build each package once

A package's key is its build hash: the platform, the architecture, its configs and the toolchain names. The large packages
put a digest of the files that make their output into a readonly config, so the key changes exactly when those files do.
Regenerate the digests as the last step before a commit: a digest is a function of its inputs at the time it runs, and an
input edited afterwards (a source, a tool, or a generated list such as `frameworks/Backports/tools/lowered-members.txt`)
leaves it stale, and `digest_test` fails. The packages that carry one:

| Package | Digest config | Made from |
| --- | --- | --- |
| `swift-runtime`, `libcxx` | `recipe` | `port/digest.lua` in each recipe folder, which `toolchain/tools/recipe_digests.lua` writes from the recipe and the modules it runs |
| `llvm` | `recipe` | `packages/l/llvm/port/inputs.lua` (the archive's url and sha256, the version, every flag of git and cmake, the cmake targets) and the bytes of the patches it lists; not the recipe text |
| `swift` | `recipe` | the recipe and its patches |
| `dynarmic` | `recipe` | the recipe; its patches are in the build hash |
| `swift-bootstrap` | `recipe` | the recipe; the swift.org package is held by the version's sha256, outside the digest |
| `iphoneos-sdk` | `additions` | what the recipe adds to the SDK |

`llvm`'s recipe takes every value from `port/inputs.lua` and only expands it. `toolchain/tests/addon/llvm_inputs_test.lua`
fails on a flag or a cmake target written in the recipe, on a url or a commit anywhere before `on_test`, and on a second Lua
file in the recipe's folder or a module the recipe names beyond `port/inputs.lua`. Run it alone, without any package
installed, with `./xmakew l -P . toolchain/tests/light_suites.lua llvm_inputs_test`. A change to what the build installs
that is no flag (a step added, removed or reordered) raises `procedure` in the table by hand. The values in braces are
filled in by the build: `{build}`, `{install}`, `{arch}`, `{link_jobs}`, `{patch}`, `{clang}`, `{host_linker}`,
`{llvm_cmake_dir}`, `{resource_install}`, `{sysroot}` and `{sdk_version}`.

`llvm_recipe_aliases` in `port/inputs.lua` keeps installs made before the digest came from the table. An entry is used only
when the digest of the inputs is exactly its key. Delete an entry in the change that first alters an input.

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
(`packages/s/swift-runtime/xmake.lua`); its recipe digest includes `swift`'s recipe and patches.

The build hash has four terms beyond the platform, the architecture, the configs and the toolchain names; they are in
[the packages reference](../reference/toolchain/packages.md#the-build-hash), with the strict-dependency term in
[Strict dependencies](../reference/toolchain/packages.md#strict-dependencies). Installs of one key are never built at once
([How a package gets into the store](../reference/toolchain/store.md#how-a-package-gets-into-the-store)).

The emulator's golden images under `golden.noindex` are published by swapping a link to a generation folder
(`toolchain/modules/generations.lua`): a new image is built beside the old one, the name is swapped to it in one rename,
and the replaced generation stays for `REVENANT_GENERATION_GRACE` seconds (an hour by default) and while something holds it.

LLVM and Swift cap their link jobs at one for each 10 GiB of memory (`toolchain/modules/parallel.lua`;
`REVENANT_LINK_JOBS` overrides it).

## Prepush

`./xmakew l -P . tools/prepush.lua` runs the checks before a push. The light checks (layout, digests and the like) run
first; when one is red the run stops there, before any heavy check starts. Each check prints `start <name>` and then
`ok <name> <n>s` or `FAIL <name> <n>s`. `--keep-going` runs every check regardless, `--list` prints the names with the
heavy ones marked, and `--only <check,...>` runs just those (names with a space are quoted: `--only "layout,light suites"`).
A run with `--only` says that a push needs all checks. The heavy checks are `lowered members`, `lowered exports`,
`light suites`, `backports build`, `backports exports`, `backports device imports`, `backports init order` and
`backports device globals`.

Each log line is written and flushed as it happens (`say` in `tools/prepush.lua`). A log that stays at 0 bytes for more than
a few seconds means prepush itself is stuck.

### Checks that remember their result

`prepush` remembers each check that passed, in the shared store (`<store>/memo/<check>/<key>`, the 40 newest of each
check). The key is:

- the check's name and version, the xmake that runs it, the host, and the code that runs the checks (`tools/prepush.lua`);
- every `REVENANT_*` variable that is set and not empty, and `XMAKE_GLOBALDIR`, and the variables a check names (`LC_COLLATE`
  for `layout`). `REVENANT_CACHE` is not part of a key;
- the content of every tracked file, and every untracked file that git does not ignore and that the check reads. The
  private folders of a worktree (`.cache*`, `build`, `.xmake`, and the worktrees folder of `.claude`) are left out by pathspec;
- for the checks that run against what is installed (`recipe digests`, `lowered members`, `lowered exports`, `light suites`
  and the `backports` checks): the probes of the host tools, every install of `llvm`, `swift`, `swift-bootstrap`,
  `swift-runtime`, `libcxx`, `apple-compat`, `iphoneos-sdk`, `ld64` and `ldid` in the store with the digest of its
  `manifest.txt`, and the content key of the iPhoneOS SDK;
- for the `backports` checks, the identity of every complete device cache under `.cache/dyld` (each file's name, size and
  sha256; the size only from 32 MiB up).

What a key does not see: an install replaced in place with the same name and manifest, a tool replaced in place with the
same version line, the host's frameworks and tools that a check calls without naming them, the wall clock, and the
network. A change of the host's macOS or of any of those is the case for `--fresh`, which runs every check and records the
verdicts. A check that failed is never remembered. A run prints where each verdict came from: `ok layout memo` when it was
remembered and `ok layout 3s` when it ran.

What a check reads is declared on the check in `tools/prepush.lua` (`reads`, `skips`). A check that declares nothing reads
every file, so an undeclared check is slower, never stale. The light suites are remembered one by one in
`<store>/suite-memo/<suite>/<key>`. A suite's declaration is in `toolchain/tests/suite_reads.lua`; a suite with no declaration
reads the whole tree. The orchestrator starts each suite under `sandbox-exec` with a profile that denies `file-read*`
throughout the checkout and allows only the paths in that suite's declaration, the store and the checkout's scratch.

### The Backports gate

`backports build` configures the Backports component for iphoneos armv7 and builds every one of its libraries, with the
flags of the package, so a source the `backports` package cannot compile stops the push. The check works in a copy of the
checkout, `build/backports-gate/tree`, which `rsync -a --delete` brings up to date on every run. The copy keeps its own
`.xmake` and `build`. A shared `XMAKE_CONFIGDIR` would not do: the configure starts nested xmake processes that inherit it and
wait on the project lock the configure holds. A failure prints the compiler's errors and the path of the whole log,
`build/backports-gate/prepush.log`. To run the checks again, run `./xmakew l -P . tools/prepush.lua --fresh`, after
`./xmakew f -P . -c -y` where a fresh configuration is wanted.

Keep the caches (`.cache`/`REVENANT_CACHE`, `build/backports-gate`) between runs: a deleted cache leaves references in the
checkout's `.xmake` that make a later check fail, so remove `.xmake` together with a cache it names.

### The compile cache

A fresh worktree has no `build` folder, and xmake's builtin cache cannot share objects between trees, because its key carries
the absolute path of the tree. So the Backports targets (the rule `backports.cached` of `frameworks/Backports/xmake.lua`)
compile through ccache when it is installed. `toolchain/modules/apple/ccache.lua` gives each target a generated shim in place
of its four compilers, `<store>/ccache/shim/<key>/clang`, which runs `ccache` with the clang of the `llvm` package. The shim
sets `CCACHE_BASEDIR` to the parent of the main checkout, so that every worktree under it hashes the same paths, and
`CCACHE_NOHASHDIR` and `CCACHE_COMPILERCHECK=content`, with the cache in `<store>/ccache/cache` and a `CCACHE_CONFIGPATH` of
its own. It clears every other `CCACHE_*` variable of the invoking shell, except the ones that only observe or switch it off.
It turns xmake's builtin cache off for the target. Compiles that pass `-ivfsoverlay` are not cached.

With `REVENANT_CCACHE=off` the objects differ in the `sdk` field of the version load command, and the linked dylibs are the
same bytes. Without ccache installed nothing changes.

A cold `backports build` is mostly packages (`libcxx`, `tessdata`, `openssl-host`, `tesseract`, `leptonica`, `zxing-cpp`,
`ffmpeg-hevc`, `boringssl`, `ld64`) and then the Backports libraries; a machine without the cache builds all of them from
source.

### Light suites and temporary folders

`light suites` runs its suites in up to four processes, no more than xmake's number of jobs. The suites and the tools they
start use no system temporary folder: each suite works in a folder of its own under the scratch of the checkout, and
`prepush` starts each `lua()` step with `XMAKE_TMPDIR` and `TMPDIR` set to a folder of its own in that scratch.
`toolchain/modules/tmp_guard.lua` makes a suite that calls `os.tmpdir()` or `os.tmpfile()` fail, and `tmp_use_test` scans the
sources of the suites. A Unix socket path may not exceed 104 bytes, so the scratch folder path is kept short.

### Order and flags

The cheap checks run first and the heavy ones last, and the run stops at the first check that fails. `--keep-going` is the
exception. The full run before a push stays without flags.

## Sandbox note

The light suites run under `sandbox-exec` as described above. An orchestrator already inside the sandbox does not apply a
second one, so a suite that starts a nested orchestrator declares the nested suite's reads in its own profile.
`toolchain/tests/addon/sandbox_profile_test.lua` checks that the profile blocks an undeclared file and allows a declared one.
