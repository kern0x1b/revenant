# The machine: one cache, one clean

How a build uses this machine's disk, what lives where, and how to give space back.

## What lives where

Everything revenant writes outside its sources goes into two folders.

The **store** holds the packages. It is one folder for the whole machine, `~/.revenant/store` (`REVENANT_STORE` names
another, as an absolute path), and every checkout and worktree reads and writes it, so a package key is built once per
machine and the absolute paths in an install never move (the section "The shared store" below).

| Folder of the store | What it is |
| --- | --- |
| `xmake/<key>` | the pinned and patched xmake, one folder per pin and patch set (`<key>.build.*` and `<key>.log` are `xmakew`'s build folders and logs) |
| `xmake-global/.xmake/packages` | the installed packages, `<letter>/<package>/<version>/<hash>` |
| `xmake-global/.xmake/cache/packages/<yymm>` | the folders builds work in, one folder per month; the folder of a build goes once it is installed, and stays when it fails |
| `xmake-global/.xmake/cache/downloads/<sha256>` | the downloaded archives, one copy each |
| `xmake-global/.xmake/users` | which installs each project resolves ([The package store](../reference/toolchain/store.md)) |
| `backports/<key>` | the Backports analysis the worktrees share ("Which analysis to share") |
| `ccache` | the compile cache of the Backports gate |
| `memo`, `suite-memo` | the remembered verdicts of prepush |
| `roots/*.txt` | the installs that other tools build against (below) |

The **cache** holds the rest. It is one folder, `~/.revenant/cache`, shared by the main checkout and every linked
worktree, outside all of them; `REVENANT_CACHE` names another folder. `./xmakew` exports both folders it uses, so each
tool and test it runs reads the same ones, and it links `xmake` and `xmake-global` of the cache to the store. The build
folder of each checkout is `<cache>/build/<name>-<key>`, where the key is computed from the checkout's absolute path
(`toolchain/modules/cache.lua` `build_key`, the same function as `xmake.lua`): no two checkouts write the same object
files, and a checkout's folder carries a `CHECKOUT` file that names it. prepush removes that folder at the end of its
run, success or failure, and the log stays; the next build takes its objects from the compiler cache (ccache). A folder
whose checkout is gone is found by `./xmakew l tools/own_folders.lua check` and removed by `tools/clean.lua`. A checkout
keeps only `.cache/scratch/<task>/` for its temporary files (git ignores it).

| Folder of the cache | What it is |
| --- | --- |
| `scratch/<task>` | the scratch of one task, written by the task and deleted when it ends |
| `dyld/<release>` | the shared caches and libraries of an iOS release, taken out of decrypted firmware |
| `firmware` | the firmware catalogue, downloads that resume, the root file systems (`rootfs/<device>/<release>_<build>`) and `work` |
| `emulator` | golden images, which took a first boot to make, the images cloned from them and their host caches |
| `emulator-slots`, `devices` | the lock files that bound how many emulators run at once, and which run holds which device |
| `backports/<key>` | this checkout's copy of the Backports analysis |
| `corpus` | data read from applications and devices |

`REVENANT_EMULATOR_ROOT` and `REVENANT_CORPUS_ROOT` name folders elsewhere for the emulator and the corpus. The build
outputs are outside both folders: each `build/` and `.xmake/` that git ignores, in the main checkout, in every worktree,
and in every framework of each.

The firmware keeps only 6.1.3 and 6.0, and only armv7 within them; the daily scratch sweep (below) removes what is beyond
that in the cache.

An emulator run clones the golden root file system. Its TMPDIR is `tmp` inside its run folder. When the run ends, pass or
fail, its root file system clone, its TMPDIR and its runtime folders are removed, unless `--keep` is given; the run folder
keeps its results and verdict. `emulator.remove` makes the files writable before it removes them, and a removal that
fails raises.

## How to free disk

Look first at what takes the room:

    du -sh ~/.revenant/store/* ~/.revenant/cache/*

`du` counts an APFS clone at its full size although the clone takes no room, so the sum can be above what the disk holds.

The build outputs and the scratch of the checkouts go with `tools/clean.lua` (the next two sections), and so do the
installs and build folders of the store that no project uses, after a term of grace
([The package store](../reference/toolchain/store.md)). They are listed, with the reason and the size, by

    ./xmakew l -P . tools/clean.lua --dry-run

which reads only. To remove packages by hand, without the term, xmake's own clean names the installs no project refers to. See its list first; this answers every question with no
and removes only empty version and package folders:

    ./xmakew require -P . --clean --clean_modes=package </dev/null

xmake knows only of the projects whose targets link an install, so its list holds toolchains and installs which `roots/`
names. Compare it with the report above before removing anything.

A store that an earlier xmake patch set wrote, or that a checkout on an older revenant pin still writes, holds installs as
folders `<hash>.g<token>` with a link `<hash>` to each. A listed `<hash>.g<token>` is an install in use: xmake looks for
the folder's own path in the references of a project, which record `<hash>`, so it calls the folder `unused`, and
removing it leaves the link pointing at nothing. See whether the store has such folders:

    find ~/.revenant/store/xmake-global/.xmake/packages -mindepth 4 -maxdepth 4 -type d -name '*.g*'

While it prints any, do not run the clean with `-y`. Remove by hand only folders that the list names without a `.g`
suffix, under `xmake-global/.xmake/packages/<letter>/<package>/<version>`. When it prints none, xmake removes the list:

    ./xmakew require -P . --clean --clean_modes=package -y

Either way, remove only when no build runs on this machine, in any checkout (a build may be using what the list names).
At the question about an install on a terminal, Enter means yes.

An install leaves no cache folder behind, and its downloads are kept once in `cache/downloads`
([ADR 0026](../explanation/decisions/0026-the-store-keeps-what-a-project-uses.md)). What an earlier xmake left in
`cache/packages` stays until someone removes it.

## One clean

    ./xmakew l -P . tools/clean.lua [--dry-run]
    ./xmakew l -P . tools/clean.lua --all [--dry-run]

| Level | Removes | Keeps |
| --- | --- | --- |
| default | each worktree's ignored `.xmake` and `build`, the scratch folders of the cache, and of the store what has had no user for the term | the rest of the store, the other folders of the cache |
| `--all` | the build outputs, everything under the cache and its links to the store, and of the store what has had no user for the term | the rest of the store |

Only ignored and untracked build folders are removed: `git check-ignore` decides. The store is shared by every checkout
of the machine, so at every level `clean` removes from it only by the rules of
[the package store](../reference/toolchain/store.md): never what a project, a tool, a running process or a kept install
uses. With `--dry-run` it removes nothing and prints what of the store no project uses.

## Scratch: kept while it is used, removed when it is not

`./xmakew` sweeps the scratch of finished tasks by itself, at most once a day, and prints what it freed:

    ./xmakew l -P . tools/clean.lua --scratch [--dry-run]

The sweep is `--scratch`, and it is safe while builds run. It removes a folder `scratch/<name>` only when all three hold:

- no live worktree is named after it: the names come from `git worktree list` of the checkout, and the checkout's own
  name is always kept;
- nothing in it was modified in the last 7 days (`find -mtime`);
- no process has a file open in it (`lsof -F n` lists every open path once, and the folder is matched against them).

The same run sweeps the package store, at most once a day for the whole machine
([The package store](../reference/toolchain/store.md)).

In the same run it removes the firmware the configured releases do not need, with the same
open-file check. If `lsof` fails, nothing is removed, and the command exits non-zero and says why. The sweep records its run in
`~/.revenant/cache/.scratch-swept`, and the wrapper runs the sweep again only when that file is more than a day old.

Seven days: a paused task or a weekend keeps its scratch; a folder that no live worktree names and that nothing has
touched for a week is rebuilt in minutes if it is needed again.

The freed size is the change in free space on the volume, read with `df` before and after the sweep, not the sum of
`du`. Clones share their blocks, so `du` counts a clone's full size although it frees nothing. A clone (`cp -c -p`, or
`ditto` within one volume) takes no free space; `cp -p` takes the full size.

There is no clone across volumes, so a copy from a disk image is real. Every emulator image is a
clone (`emulator.clone` is `cp -c -R`), and the files the emulator copies into its image use `cp -c -p` too. The
firmware's root filesystem is copied once per release out of its disk image, with `ditto`, and no clone can be made
from there; each emulator image after that is a clone of it.

Package installs clone too: the xmake patch in `packages/x/xmake/patches/` makes `os.cp` and `os.vcp` use
`clonefile(2)` for each regular file whose two volumes are the same. A destination that must be writable, a
same-content check, another volume, a symlink source or an existing destination uses xmake's ordinary copy: a
symlink destination is written through, not replaced. The two also differ on ACL: a clone inherits the ACL of
the destination directory, while copyfile copies the ACL of the source. The bytes written are unchanged, so the
patch declares no build-output change and no package key moves.

## The shared store

**There is one package store per machine, and a worktree needs no clone of it.** A store per worktree would build the
same keys once in each, and put millions of files through the file-system event daemon. The store is one folder at a
fixed path, so an install's absolute paths (a CMake cache, a manifest, a pkg-config file) are the same for every
worktree and never need to be rewritten.

`./xmakew` takes the store from `REVENANT_STORE` (an absolute path) or `~/.revenant/store`, builds the pinned xmake into
`<store>/xmake/<key>` once for the machine (under a lock on `<store>/xmake/<key>.lock`, so launchers that ask at once wait for
one build and use it), runs it with `XMAKE_GLOBALDIR=<store>/xmake-global`, and links `xmake` and
`xmake-global` of the cache to those. The wait has no limit: before it takes the lock the launcher prints the path of the build
log, and a hung build is found from it. A linked worktree takes `<worktree>/.cache` for its cache when `REVENANT_CACHE` is
unset, and any folder `REVENANT_CACHE` names, empty or not, with no marker. What it holds is small: the
scratch of its tasks, and (when a task needs them) `dyld` and `firmware`.

**The cache and the store are two folders, and the cache is never the store or inside it.** `tools/clean.lua --all`
removes the whole cache, so with a cache that is the store it would delete the store. `./xmakew` refuses to start when
`REVENANT_CACHE` is the store, a folder inside it, or a link into it (the paths are compared after resolving links, also
for folders that do not exist yet), naming `REVENANT_CACHE`, the store and `REVENANT_STORE`. A store somewhere else than
`~/.revenant/store` is `REVENANT_STORE`, never `REVENANT_CACHE`. `tools/clean.lua --all` also refuses, before it removes
anything, a cache that is the store, lies inside it or contains it (`REVENANT_CACHE=~/.revenant` contains it).

**A cache that still holds an `xmake` or `xmake-global` folder of its own is refused, and `~/.revenant` itself can be such a
cache.** A real `xmake-global` in a cache would be read by the tools that read it beside the store's, and it is not the
store's, so `./xmakew` stops before it makes anything and says to remove `<cache>/xmake` and `<cache>/xmake-global`; the
installs they hold are built again, once, and the next `./xmakew` makes the links to the store. `~/.revenant` is also the
home of the device lease table `devices/<udid>.lease` (the table is `<REVENANT_CACHE>/devices`), so with
`REVENANT_CACHE=~/.revenant` and those folders in it every `./xmakew` call is refused, and a window that claims the
phone with that home stops at its first call ("phone does not answer"), with no other message.

**Start every build with the `xmakew` of the checkout whose recipes it builds** (`$REVENANT_PATH/xmakew`), not with one found
on `PATH` or in another checkout. The recipes come from `REVENANT_PATH`, the launcher and its xmake from the checkout
whose `xmakew` runs. An older launcher puts the packages in a private store that can lie inside the application's git
work tree, and there xmake's `git apply` of the recipe patches skips every patch without an error (`Skipped patch`,
exit 0, "install ok"): glslang, spirv-cross and apple-compat then fail with `'absolute' is unavailable: introduced in
iOS 13.0`, because the patch that removes `std::filesystem` is not applied, and the run builds what the shared store
already holds. Two things keep that from looking like a platform defect.
`./xmakew` sets `GIT_CEILING_DIRECTORIES` to the cache and the store, so git never looks above them. And
`@addon/revenant/apple-ios` checks at load (`toolchain/modules/launch.lua`) that `REVENANT_STORE` is set, which only the
launcher of the shared store does, and that the package sources under `XMAKE_GLOBALDIR` do not lie inside a git work tree
that a ceiling does not hide (it walks up looking for `.git`, the way git does, without starting a process, because xmake's
description scope has none); otherwise it prints the reason, naming the `xmakew` to use, and ends the load before any
package is installed. xmake's description scope has no `raise`, so the load ends with an `unknown interface` error after
the printed reason. An install that applied fewer patches than its recipe lists cannot be detected afterwards without
patching xmake, which would move the xmake key of every checkout, so the check removes the condition instead.

**A project's `xmake-requires.lock` names the revenant repository of the `xmakew` that builds it.** With
`set_policy("package.requires_lock", true)` xmake takes the recipes of every `revenant@...` package from the repository and
commit the lock records, not from `REVENANT_PATH`: a lock that names another checkout or commit mixes its recipes with
this toolchain, which fails on a package the store does not hold (`apple-compat`: `the ld64 956.6 package is required
but has no install folder`) or builds an old one from source for an hour.
`./xmakew` reads the `xmake-requires.lock` of the project
it is asked to build (`-P`, `--project`, else the checkout itself) and refuses, before anything starts, when a `revenant@`
entry names a local repository other than this checkout (paths compared after resolving links) or any repository at a
commit other than the checkout's `HEAD`; an entry that names the published repository by address is held to the commit
only. The message names the lock's repository and commit and this checkout. The fix is the same each time the pin moves:
delete the lock, run the build once so that xmake writes a new one with this checkout as the repository, commit it with
the pin. A lock without `revenant@` entries is not read further, and `--patchset` and `--build-xmake` do not check it.

Two builds of one package key never run at once, because the install is locked by its folder (`<installdir>.lock`). The
long builds that patch their sources (llvm, libcxx, swift-runtime, swift) also unpack into a cache folder of their own
for each recipe and configs, and every build has a folder of its own below that, named by its build hash, so builds of
one version can run at once ([ADR 0026](../explanation/decisions/0026-the-store-keeps-what-a-project-uses.md)).

### What a new cache lacks

A new cache has no `dyld` and no `firmware`; a task that reads them fetches them (the iOS 6.0 shared cache, the firmware
catalogue), or they are cloned from a cache that has them with `cp -c -R -p` (an APFS clone) before the first run
(`dyld` clones itself, see "Which cache to clone"):

- `<source>/dyld/6.1.3/classes_armv7.json` exists. The Backports generator decides from that file which SDK classes get a
  proxy and stops without it; an inventory of another release gives a skeleton with proxies the 6.1.3 device does not
  need.
- For the device runtime tests, `<source>/firmware/rootfs/iPhone4,1/6.1.3_10B329` exists. A cache without it runs every
  `backports_runtime` case as failed, because the emulator has no root file
  system to boot. A missing one is cloned from a cache that has it with `cp -c -R -p` (an APFS clone, no second copy on
  disk), before the first run.
- `df -h /System/Volumes/Data` after a clone: a clone costs little until it is written to, and the floor of the disk rule
  holds.

### Which cache to clone

`dyld` is the one part of a new cache that clones itself. `tools/dyld_caches.lua`, and the first thing every prepush run does,
gives the checkout each release folder it lacks: a folder of `.cache/dyld` of the main checkout, then of `.cache*/dyld` of
every other worktree (`git worktree list`), that holds a `dyld_shared_cache_<arch>` with its `.source` note (the harvest writes
the note right after the cache, so a folder whose harvest is still running does not count) or a `libraries_<arch>` folder is
cloned into this checkout's `.cache/dyld` with an APFS clone (no second copy on disk, no network). The first source that holds a
release wins. A release this checkout already holds is left as it is; a folder here that holds no cache, while a source holds
that release, is reported and not overwritten (an unfinished fetch may be writing it); a source folder that holds no cache is
not a release. The clone goes through a staging folder next to `dyld` and a lock: two runs that clone the same release at once
put one clone in place and the other's copy is removed, and a staging folder an aborted run left is removed an hour later.

```
./xmakew l -P . tools/dyld_caches.lua
```

The whole release folder comes with the cache: `classes_<arch>.json` (the inventory the Backports generator reads), the
selectors and the libraries outside the cache. A clone taken while another checkout is writing `classes_<arch>.json` (the
`firmware classes` command writes it after the harvest) can hold a truncated file: remove the release folder here and clone it
again. Nothing is fetched: a release no checkout holds is still fetched with
`./xmakew firmware -P . --arch=armv7 fetch <release>`, and `firmware/rootfs` is cloned as the section above says.

### Which analysis to share

The Backports analysis is what a new worktree would compute from nothing although no file of it differs from the file any
other checkout computes: the facts of each framework (`.cache/backports/<key>`: one TSV per framework, `constant_intros.tsv`,
`install_names.tsv`). The folder is keyed by content: by the SDK, the compiler, the digester and the four tools that write
them (`ast.lua`, `facts.lua`, `public.lua`, `sdk.lua` of `frameworks/Backports/tools`), so a file under a key is the file
every checkout would write there. A cold
`constant_intros.tsv` takes about 3 minutes and the facts of the frameworks about 100 s. `facts.lua` makes
`constant_intros.tsv` (one `clang -ast-dump` per umbrella header) in four shard processes (`facts.lua constant-intros`,
one `runjobs` job per shard, all four at once whatever the load): each shard takes every fourth framework, keeps for each
name its first introduction and its last kind, and the parent merges the shards in the order of the frameworks, so the
file does not depend on the shard count. `tests/facts_parallel_test.lua` compares the bytes of none to sixteen requested
shards on a fixture SDK of seven frameworks, where at most seven processes start, checks that each shard process wrote
its own pid (distinct, none of them the pid of the process that asked, none at all for one shard or for a read of the
cache), and checks a header that does not compile.

The clang modules the digester builds while it reads the Swift frameworks are not kept: they belong to the one extraction that
builds them, in `scratch-<key>` of the logs folder (`build/generated/backports/logs`), which the four shards share and which is
removed when the extraction ends, also when it fails, and replaced by the next one if it was killed.

The store keeps one copy of each, `<store>/backports/<key>`, and `prepush` moves files between it
and the checkout, with APFS clones (no second copy on disk; where the volume cannot clone, `cp` copies): before the first heavy
check that runs, the files the store holds under the keys of the installed SDKs and the checkout lacks are cloned in; after
the heavy checks, also after a failed one, the files the store lacks are cloned out. A file is never overwritten (the same
name under the same key is the same content), so a partial folder is as good as a full one and two worktrees that publish at
once add up. Every file arrives by a rename out of a staging folder `.analysis-<id>` next to its destination, so no reader
sees a half-written file. A merge holds the `<key>.lock` of the folder it reads and of the folder it writes, taken in the
order of their paths (two merges that go opposite ways cannot wait for each other). For the facts, `<key>.lock` is the lock the facts extraction holds, so a restore waits for an
extraction that is running. A staging folder an aborted run left is removed an hour later, and a
merge that fails removes its own. A failure of either direction is one line, not a failed check (the checks compute what they
lack); a wait for a lock another process holds is one line of `exclusive`.

The writer of a facts file does not write into the cache first: `sdk.lua` asks `analysis_cache` for
`<store>/backports/<key>/<name>` and writes the text there only if that canonical file is absent, under its own lock, by
a rename out of a staging file; every reader, in this checkout or another, gets an APFS clone of that one file in its
`<cache>/backports/<key>`. `install_names.tsv`, `constant_intros.tsv` and every framework TSV go this way, so a second
run with the same key writes no file at all and two worktrees hold the same physical blocks. `generate.ready` asks for
the canonical files before it calls the extractor, so an already published framework is not computed again; the files
a cache already holds are never replaced.

The key sees clang by the text of `clang --version` and the digester by its size and sha256 (`sdk.lua`), so a clang replaced
in place with one that prints the same version line does not move the key: remove `<store>/backports/<key>` and the folder in
the checkout after such a change, as for the other things "What a key does not see" lists.

### The skeleton's input key

`frameworks/Backports/tools/generate.lua` publishes the skeleton under a versioned folder and keeps `skeleton` as a
pointer to the current version. The input key lives in `.input-key` inside that version, so a reader of the pointer sees
the skeleton and its key in one atomic step. A later generator whose key is the same stops before it reads any facts or
scans `src/`: it prints `skeleton: inputs unchanged (<key>), generation skipped under <path>` and changes nothing. A
changed key runs the full generation and publishes a new version. The key covers the content of every input the
generator reads: all files under `frameworks/Backports/tools/` (including the generated `device-globals.txt`), all files
under `frameworks/Backports/src/`, every file under `toolchain/modules/` that the tools import, the content of
`frameworks/Backports/xmake.lua`, the iOS 6.1.3 device class inventory, the facts cache folder named by
`sdkfiles.cache_key(sdk)` (the SDK's own content key, version, clang, digester and the four facts tools, and the digests
of the TSVs in it), the list of framework names whose facts must be present, and `REVENANT_GEN_SDK` and
`REVENANT_BACKPORTS_LIBRARIES`. A missing input yields no key, which runs the generation. The key is content-addressed:
the folder of a worktree is not an input, so two worktrees with the same content share a verdict. The generated `.m`
files include `revenant_alias.h` by a path relative to the skeleton folder, not by an absolute path of one worktree:
ccache's direct-mode key includes the path of a header named in the source, so an absolute path made every generated
compile of another worktree miss.

```
./xmakew l -P . tools/analysis_cache.lua [sync | restore | publish]
```

does the same by hand, for a test run on its own (`frameworks/Backports/tests/lowered_members_test.lua` in a new worktree
takes about 13 minutes without it). A key that is removed is computed again by the next run; a key moves only when the SDK, the toolchain or one of the four tools changes, and
the first checkout to run after that fills the store for the others. With the store holding the key, a full `prepush --fresh`
in a new worktree takes about 7 minutes; the first run after a key moves computes the facts and `constant_intros.tsv`
itself, about 5 minutes more, and publishes them when its heavy checks end.

The gate's copy (`build/backports-gate/tree`) is not shared in the same way: its `.xmake` records the paths of the checkout
that configured it, and a clone would take the objects of another tree at face value. The compile cache (`ccache` of the
store) already gives a new copy its objects, and what the copy computes itself is the configure step.

## Build each package once

A package's key is its build hash: the platform, the architecture, its configs and the toolchain names.
The large packages put a digest of the files that make their output into a readonly config, so the key
changes exactly when those files do. Regenerate the digests as the last step before a commit: a digest is a
function of its inputs at the time it runs, so an input edited afterwards (a source, a tool, or a generated list
such as `frameworks/Backports/tools/lowered-members.txt`) leaves it stale, and `digest_test` fails. The packages that carry one:

| Package | Digest config | Made from |
| --- | --- | --- |
| `swift-runtime`, `libcxx` | `recipe` | `port/digest.lua` in each recipe folder, which `toolchain/tools/recipe_digests.lua` writes from the recipe and the modules it runs |
| `llvm` | `recipe` | `packages/l/llvm/port/inputs.lua` (the archive's url and sha256, the version, every flag of git and cmake, the cmake targets) and the bytes of the patches it lists; not the recipe text |
| `swift` | `recipe` | the recipe and its patches |
| `dynarmic` | `recipe` | the recipe; its patches are in the build hash, see below |
| `swift-bootstrap` | `recipe` | the recipe; the swift.org package is held by the version's sha256, outside the digest |
| `iphoneos-sdk` | `additions` | what the recipe adds to the SDK |

`llvm`'s digest is of what its build reads, so an edit that only lays the build code out differently keeps the key, and
the one-hour build with it. The recipe's `on_install` takes every value from `port/inputs.lua` and only
expands it, and `toolchain/tests/addon/llvm_inputs_test.lua` fails on a flag or a cmake target written in it, and on a
url or a commit anywhere before `on_test`, so none can change the compiler without moving the key. The test reads the end of that function by
counting `function`, `if`, `do`, `repeat` and `end`, `until` outside strings and comments, so a nested block or another
indent hides nothing, and it fails on a second Lua file in the recipe's folder or on a module the recipe names beyond
`port/inputs.lua` (a flag read from a helper file would not be in the digest). It reads files only: run it alone, without
any package installed, with `./xmakew l -P . toolchain/tests/light_suites.lua llvm_inputs_test` (the one argument names a
light suite; `./xmakew test -P .` configures every requirement of `toolchain/tests/xmake.lua`, `llvm` with `libraries = true`
among them, first). A change to what the build installs that is no flag (a
step added, removed or reordered) raises `procedure` in the table by hand. The values in braces are filled in by the
build: `{build}` (the cmake build folder), `{install}`, `{arch}` (the host's), `{link_jobs}`, `{patch}` (one patch's
file), `{clang}` (the clang just built), `{host_linker}`, `{llvm_cmake_dir}`, `{resource_install}` (where the iOS
builtins go) and `{sysroot}` and `{sdk_version}` (the iPhoneOS SDK).

`llvm_recipe_aliases` in `port/inputs.lua` keeps the installs made before the digest came from the table: an
entry is a statement that the inputs whose digest is the entry's key produced the install whose `recipe` config is its
value, and it is used only when the digest of the inputs is exactly that key. The table is empty today. Delete an
entry, and do not edit its key, in the change that first alters an input: a flag, a patch, the url, the version,
`procedure`. That llvm is a new key then, and the test fails until the entry is gone. The alias does not look at the
`libraries` config: the `recipe` config's default is computed when the recipe is read, before any config is known, so
an entry gives both builds of those inputs the same `recipe`; `libraries` is part of the build hash as well, so they
stay different directories.

`swift-runtime`'s digest does not take the whole member set (`lowered-members.txt`, `device-members.txt`). The runtime
builds against the SDK headers lowered for iOS 6, and most members lower headers it never reads, so a member of an
unrelated framework would rebuild it for nothing. The digest holds what the build reads instead:
`toolchain/src/swift-runtime/reads/lowered-reads.txt` lists every SDK header the runtime build reads, lowered or not (one
SDK-relative path a line), and the digest hashes the lowered text of exactly those headers (and of the lowered
`.apinotes` files) next to the recipe and its modules. A header that is outside the list and lowers at all is replaced in
the runtime's overlay by an `#error` that names it, so a read the list lacks fails the build and cannot go unkeyed. The
Swift overlays (`Foundation`, `AVFoundation`) are lowered from the pinned swift sources by looking names up in the member
set: `toolchain/src/swift-runtime/reads/swift-overlay-reads.txt` lists every lookup the lowering makes (`name <key>` or `type <key>`),
the digest hashes the answers to exactly those, and a lookup outside the list fails the build. A build of the armv7
runtime also fails when a listed lookup was never made (the arm64 build skips `AVFoundation`, so it does not check), so
the list cannot keep a lookup the lowering has dropped. After a change that
adds a read, run the runtime build once with `REVENANT_RUNTIME_READS_RECORD=<folder>` to record the lookups, copy
`swift-overlay-reads.txt` from the folder into `toolchain/src/swift-runtime/reads/`, add the header the `#error` named to `lowered-reads.txt`, and
run `toolchain/tools/recipe_digests.lua`, which needs the SDK package and takes about a minute the first time for a changed member set
(the lowered text of the listed headers is cached under `runtime-reads/` in the cache home, keyed by the SDK's content and
not by its path). The recording switches the lookup check off, so an install made with
`REVENANT_RUNTIME_READS_RECORD` set was not checked: build it again without the variable.

A change to documentation rebuilds nothing.

`swift-runtime` takes `swift` as a host, private dependency (`packages/s/swift-runtime/xmake.lua`). Its recipe digest
includes `swift`'s recipe and patches, so a changed compiler is a different runtime.

The build hash has three more terms, one for the xmake that builds the packages, one for the addons a build runs
under, and one for each package's own patches.

The first covers revenant's xmake patches. Each patch in `packages/x/xmake/patches` declares in its header whether it
can change what a build produces, with `Changes-build-output: yes` or `no`; `xmakew` takes the xmake
commit and the patches that say `yes` and writes the digest to `share/xmake/revenant-patch-set` beside the binary,
and patch `0020` folds it into every variant of the hash. A patch marked `yes` moves every package's key once, so an
unmarked patch moves none. A binary without the file refuses to compute a build hash. One patch is marked: `0025`, which sorts the strings of a
build hash by byte instead of by the locale's collation ([decision 0017](../explanation/decisions/0017-build-hash-sorts-by-byte.md));
it moved every key once. The others are not marked: the
addon patches `0001` to `0003` and `0005` to `0007` change which addon version a build loads, which the second term
keys; the others change locks, job counts, warnings, process waits, file copies, the Lua parser or the keys, and no
build output.

The second term, from patch `0022`, covers the addons a build runs under. A package's recipes run the code of the addon
version the project pins: the installed addons which the process pins are in the hash, by name and version, for
example `revenant@v0.8.10` for a project that locks that release. An addon from a folder of the project, as this
repository's `xmake.lua` declares revenant (`add_addons("revenant", {sourcedir = "toolchain"})`), has no version and
adds nothing, and a process which pins nothing keeps its keys. Two versions of one addon therefore build two installs.
A project which locks an installed addon moves its keys once; a normal build of this repository loads the folder and
moves none.

The third term covers each package's own patches: the sha256 of every patch the package applies at its version, in
order, from patch `0021`. A package with patches moves when one changes, and a package without patches does not.
Without this term, two recipes at one version
with different patches would share one install, and the second project would get the first one's patched files. The source
directory plays no part: a git checkout is reset and its patches are applied again for each install.

At the latest version the packages with patches are `boringssl`, `combine`, `dynarmic`, `farmdec`, `ffmpeg`, `ldid`,
`openssl`, `rellume`, `swiftshader`, `webkit` and `xmake`. `iphoneos-sdk`'s patch applies to 16.4 only. `llvm`, `swift`,
`swift-runtime` and `libcxx` declare no `add_patches`, so the term leaves their keys alone.
`toolchain/tests/addon/patch_set_test.lua` checks the digest against the recipe's marked patches, the moves and the
refusal, the per-package term, including a patch declared without a sha256, and the addon term: a pinned version moves
the key, an installed addon which nothing pins and a folder of the project do not.

Two requests for one package build it once: xmake locks each package's cache folder while it fetches or
installs, and checks again after the lock whether the package is installed (patch `0009` does the same for a
reinstall a changed dependency causes; patch `0010` waits for a lock without stopping the process's other jobs).
An install is written into the package's folder `<hash>`. The hash covers the recipe and its patches, so a changed
recipe installs beside the old one; only a forced or repeated install of one key replaces a folder, in place, and a
reader of the store takes no lock. A store made by an earlier xmake patch set holds `<hash>` as a link to a folder
`<hash>.g<token>`: a build reads such an install through the link, and xmake's clean does not see that it is in use
([How to free disk](#how-to-free-disk)).

The emulator's golden images under `golden.noindex` are published by swapping a link to a generation folder
(`toolchain/modules/generations.lua`): a new image is built beside the old one, the name is swapped to it in one rename,
and the replaced generation stays for `REVENANT_GENERATION_GRACE` seconds (an hour by default) and while something holds
it. A golden image's build lock `<name>.build.lock` goes with its name once nothing of the name is left; a session that
was blocked on the old lock file when it went can build the same golden image once more, and since each build holds its
generation's lock from its start to its publish, a sweep does not remove that build's generation, and the publish stays
atomic, so no reader sees a partial image. A real golden folder from before generations keeps its reader lock,
`<name>.lock`, which moves aside with the folder, so a reader that holds it keeps it.

LLVM and Swift cap their link jobs at one for each 10 GiB of memory (`toolchain/modules/parallel.lua`,
`REVENANT_LINK_JOBS` overrides it).

## The Telegram 13.0.0 chain

Telegram 13.0.0 for iOS 6.1.3 on armv7 (iPhone 4S) is built by the Bazel overlay in telegram-build, and the chain it
rests on runs through this checkout in five links.

1. **The Swift runtime.** `packages/s/swift-runtime` builds the runtime's libraries and overlays from pinned sources:
   the compiler from swiftlang/swift at `b8189d766`, and the overlays of CoreMedia, Photos, AVFoundation, MediaPlayer and
   CoreAudio from the uikit checkout at `swift-5.2.5-RELEASE` (`71d85a7c`), a sparse checkout of those directories. The Photos overlay
   declares `PHChange` at the build's minimum, not at the release the SDK gives it (`build_overlay` in the recipe);
   the armv7 Photos interface copy in `toolchain/modules/apple/lowered.lua` does the same, from the triple.
2. **The lowering.** `toolchain/modules/apple/lowered.lua` writes the armv7 copy of the SDK headers and Swift interfaces
   (the members listed in `frameworks/Backports/tools/lowered-members.txt`), so the code that Telegram compiles sees
   the backported declarations. The lowered VFS is generated per SDK.
3. **The dyld check.** `toolchain/modules/apple/runtime_guards.lua` names, for every symbol a dylib imports that the
   device's iOS 6 cache lacks, the source that provides it. A strong import must resolve in the device cache; a weak
   import needs a guard row. Frameworks the device lacks are linked weak (`-weak_framework`).
4. **The generator.** `tools/bazel-overlay.lua` in telegram-build lowers the SDK from the revenant commit being built:
   the HEAD of the revenant checkout, or the commit `REVENANT_COMMIT` names. That commit must be on a remote branch,
   because the snapshot and the generated files name it; `tools/revenant_commit.lua` refuses an unpushed one. The
   swift-runtime install used is the one whose `references.txt` names the snapshot (`tools/store_reference.lua`), so a
   newer install built from another commit is never picked up.
5. **Bazel.** `tools/bazel-build.lua` builds the targets listed in an absolute file (`BAZEL_TARGETS`); the application is
   `//Telegram:Telegram`. A build succeeded only when the log ends with `bazel exit 0`; the wrapper's own exit code is
   not the result.

Each recipe's `port/digest.lua` is regenerated by `toolchain/tools/recipe_digests.lua`, and `tools/prepush.lua` checks
the digests and the lowered members before a push.

## What prepush prints

Prepush writes each line as it happens and flushes it (`say` in `tools/prepush.lua`), so a run redirected to a log
(`> prepush.log 2>&1 &`) shows each line when it is written and does not depend on how the output is buffered. A check
prints `start <name>` when it begins and `ok <name> <n>s` or `FAIL <name> <n>s` when it ends, and the line is in the file at that
moment. The work before the first check says what it is doing too, so a log is never empty while prepush is only reading:
`prepush: reading the state of the tree` and `prepush: <n> files, <m> of them uncommitted or untracked (<s>s)`, then
`prepush: reading the installed toolchain …` (once, when a key needs it) and `prepush: computing the keys of <n> checks`
and `prepush: keys done in <s>s, <k> of <n> checks have a remembered verdict`; the first line of the log is one of these,
and a `start` line never comes before the keys line. A log that stays at 0 bytes for more than a few seconds means prepush
itself is stuck, not that it is working quietly. The light checks (layout, digests and the like) run first; when one
is red the run stops there, before any heavy check starts, names the check (`prepush: <name> failed; the run stops here, and no
heavy check was started`) and fails; `--keep-going` runs on and says so. When every light check is green it says
`the light checks are green; starting the heavy ones` before the first heavy one.

## Checks that remember their result

`./xmakew l -P . tools/prepush.lua` remembers each check that passed, in the shared store (`<store>/memo/<check>/<key>`, the 40
newest of each check), under the key of what the check reads. Where it is in doubt whether something is an input it goes into the
key, because a rerun costs seconds and a verdict that no longer holds costs a push; what stays out is listed after the key. The key is

- the check's name and version, the xmake that runs it, the host, and the code that runs the checks: `tools/prepush.lua` is
  read by every check, so a change to how a check is run runs it again;
- every `REVENANT_*` variable that is set and not empty, and `XMAKE_GLOBALDIR`, for every check, and the variables a check
  names (`LC_COLLATE` for `layout`). Not part of a key: `REVENANT_CACHE`, which is the folder of one worktree;
- the content of every tracked file and every untracked file git does not ignore that the check reads (its blob id, or its
  content when it differs from the index). The uncommitted files are read with `git status -z` into a file and read back as
  bytes, not through `os.iorunv`: xmake decodes an output that holds NULs as UTF-16, so a list longer than two entries comes
  back as one record without its boundaries, and the content of the uncommitted files would be in no key. The list goes to a file under `.cache/scratch/prepush-lists/` (the
  checkout's cache, not the system temp folder), which is removed on every path, errors included. The list is checked: a git
  that exits non-zero (a corrupt index, a folder it cannot enter, a bad `GIT_*`), a list whose records and boundaries do not
  match, a record longer than a path, a record that is no status line, or digests that do not match the files fail the run at
  once with `could not be read cleanly`, before any key is computed or any remembered verdict is looked at; an empty list is
  believed only when git exited zero.
  The private folders of a worktree (`.cache*`, `build`, `.xmake`, `.claude/worktrees`) are left out of the list by pathspec,
  so a private cache of any name never enters a key (`.gitignore` has `/.cache-*/` for the same reason);
- for `recipe digests`, `lowered members`, `lowered exports`, `light suites`, `backports build`, `backports exports`, `backports device imports`, `backports init order` and `backports device globals`, which run against what is
  installed: the Xcode and SDK probes, where `git`, `rsync`, `cmake`, `ninja`, `xcrun`, `clang`, `cc`, `make` and `sh` resolve and the
  first line of what each prints for `--version`, every install of `llvm`, `swift`, `swift-bootstrap`, `swift-runtime`, `libcxx`, `apple-compat`, `iphoneos-sdk`, `ld64` and
  `ldid` in the store with the digest of its `manifest.txt`, and the content key of the iPhoneOS SDK (every file of it, with
  the Xcode tools, about 6 s once per run);
- for `backports build`, `backports exports`, `backports device imports`, `backports init order` and `backports device globals`, besides the installed facts, the identity of every
  complete device cache under `.cache/dyld`: for each file of each release folder its name, its size and its sha256 (the size
  only from 32 MiB up, the shared cache itself). The generator reads the class inventory of iOS 6.1.3 and the import check reads
  the system libraries of the oldest release the Backports libraries run on, so a build or a verdict is remembered only for the
  caches it saw. The facts are read after prepush has cloned the caches this checkout lacked ("Which cache to clone"); when no
  checkout holds a release, `backports device imports` fails with the command the deb writer's fetch is
  (`./xmakew firmware -P . --arch=armv7 fetch <release>`). These steps key on the project graph the gate builds: the root
  `xmake.lua`, `xmakew`, `.gitattributes`, `.gitignore` and `toolchain/`, `frameworks/`, `packages/`, `addons/`, `emulator/`,
  `recompiler/`, `neon/` and `tools/` (the gate copies documents and other files into its tree, but the build and the three
  checks after it never read them);
  `dyld caches test` reads the tool, its module and `toolchain/modules/*.lua`, and so does `analysis cache test`
  (`tools/analysis_cache.lua`). The shared analysis ("Which analysis to share") is no part of a key: it is a cache of what a
  check computes from the keyed inputs.

What a key does not see, and the remembered `ok` can therefore outlive a change that a fresh run would report: an install replaced in
place with the same name and manifest, and a tool replaced in place with the same version line; the host's own frameworks and tools
that a check calls without naming them in a key (`assets_extract_test` reads the host's CoreUI and runs `plutil` and `assetutil`,
`emulator_source_test` runs `locale -a`); the wall clock (`credentials` reads `os.time()` against a fixture that expires in 2100, so it
cannot change its answer before then); the external `find` that `copied_text` and `credentials` run; a file git ignores inside a
folder a check reads (`agent-skills/tests/data/`: an ignored fixture that changes does not run those two again); the network. A
change of the host's macOS or of any of those is the case for `--fresh`, which runs every check and records the verdicts.

The commit, the folder and the rest of the environment are not part of a key, so a rebase, an amend, another worktree or another
shell with the same files takes the verdict from the store, and a file a check does not read does not run it again. A check that
failed is never remembered, and one that left no verdict (the process that runs the in-process checks died)
fails. A run prints where each verdict came from, `ok layout memo (ran 3 s in xl-source-lock at 4825472b6, 12 min ago)`
when it was remembered and `ok layout 3s` when it ran; `--fresh` runs every check regardless and records the verdicts.

What a check reads is declared on the check in `tools/prepush.lua` (`reads`, a list of files, directories ending in `/`, and globs with
`*` inside a directory and `**` across them, and `skips`, which takes files out). A check that declares nothing reads every file,
so an undeclared check is slower, never stale. The narrow ones: the test of
`tools/ci/log.lua` (its folder), `credentials` and `copied_text` (`agent-skills/tests/`), `negative shape` (the Backports tests and `emulator/`),
`open_gaps` (`tools/open_gaps.lua`, `frameworks/Backports/src/Swift/xmake.lua` and `frameworks/Backports/README.md`),
`dyld caches test` (`tools/dyld_caches.lua`, `toolchain/modules/apple/dyld_caches.lua` and the addon modules), `analysis cache test`
(`tools/analysis_cache.lua` and the addon modules), `skeleton publish test` (`frameworks/Backports/tools/`, its test and the addon modules),
`recipe digests` (the inputs the recipes list in `toolchain/modules/digest.lua`, the digest files and the addon modules), and
`lowered members` and `lowered exports`, which skip `docs/`, Markdown files, `.agents/` and `agent-skills/`.
`docs_commands` keys on the source and config extensions it reads for literals and on every Markdown file it scans;
`layout` still declares nothing, because it checks the names of all tracked files and the local links in every Markdown file.
`host install test`, `isolate test` and `example projects test` key on the project graph, the ReactNative sources, tools, tests
and examples they read, not on documents. The five Backports checks key on the project graph the gate builds and on the
device-cache facts above. The light suites are remembered one by one in `<store>/suite-memo/<suite>/<key>`, with the same key as a prepush check (the manifest of what the suite's declaration reads, the code of the orchestrator and of the memo, the host and xmake, the `REVENANT_*` environment, the versions of the tools the suites run, and the installed toolchain, store packages and SDK through the same facts prepush uses). A suite that starts a child xmake also keys on the root `xmake.lua`, the addon, its rules, includes, toolchains and plugins, so a change a child loads moves its verdict; `light_suites_test` changes such a file and one imported module and checks that only the suites that read them move. A suite's declaration is in `toolchain/tests/suite_reads.lua`: its own source, the modules it imports directly and by closure, and the folders its fixtures and child processes read. A suite with no declaration reads the whole tree. `suite_guard.lua` checks the paths passed to `io.readfile`, `io.open`, the process commands and `os.getenv`; a read outside the declaration, except into the checkout's scratch and build folders, fails the suite instead of silently leaving the verdict stale. It does not intercept every reading interface or the reads of a child process: a suite's declaration must list those inputs, and that is checked by reading the suites and by the key tests in `light_suites_test`. The backstop is the operating system: the orchestrator starts each suite under `sandbox-exec` with a profile that denies `file-read*` throughout the checkout and allows only the paths in that suite's declaration, the store and the checkout's scratch, while directory metadata, system tools, process checks and the network stay allowed. The denial is inherited by every child, so a child `xmake` or `sh` cannot read an undeclared file; `toolchain/tests/addon/sandbox_profile_test.lua` measures that the same profile blocks an undeclared file and allows a declared one. An orchestrator already inside the sandbox does not apply a second one, so a suite that starts a nested orchestrator declares the nested suite's reads in its own profile. All light suites pass under the profiles, and an unchanged tree recalls them all in seconds. Two suites declare the whole tree, so their profiles carry the deny rule and allow the checkout's root as one subpath. The orchestrator reads one manifest for all the suites and starts only the ones with no verdict; a rerun on an unchanged tree starts no suite and takes a few seconds where a full run takes over a minute in four processes, and a change to one suite's own file reruns that suite alone. `backports build` skips
nothing, but declares the graph its configure and build read, and `backports exports`, `backports device imports` and
`backports init order` and `backports device globals` declare the same graph because they read that build (and the baseline data, or the
device caches). A check that starts to read a file outside its declaration, or an ignored file, must say so there; an ignored file is not
part of a key. A verdict stores `at` as a whole second even when the caller passes a fractional time, so the age of a recalled verdict is
always printable.

The checks that run inside xmake (`layout`, `docs_commands`, `recipe digests` and the rest of the cheap ones) and
whose verdict is not remembered run together in one xmake process. The checks that
build or need their own process (`host install test`, `isolate test`, the heavy ones) keep their own.

`backports build` configures the Backports component for iphoneos armv7 and builds every one of its libraries, with the flags
of the package, so a source the `backports` package cannot compile (a `-Werror` of `frameworks/Backports/xmake.lua`, a missing
header, a link error) stops the push and not the build of an application that requires the package. The check works in a copy of
the checkout, `build/backports-gate/tree`, which `rsync -a --delete` brings up to date from the checkout on every run (git, `.xmake`,
`build`, the caches, `.claude/worktrees` and every file git ignores, `build/backports-gate/ignored.txt`, stay out, so that the tree holds
the files the key covers and no others), so the host configuration of the checkout stays what it was and
`./xmakew test -P .` still runs. The copy keeps its own `.xmake` and `build`, so a later run compiles only what changed. A shared
`XMAKE_CONFIGDIR` would not do: the configure starts nested xmake processes that inherit it and wait on the project lock the
configure holds. The check builds `llvm`, `swift` and `ld64` from
source when the store does not hold them. It reads
the package store and the iOS 6.0 shared cache of `REVENANT_CACHE`, which are caches and not part of its key (the installs it builds against are). On
a failure it prints the compiler's errors and the path of the whole log, `build/backports-gate/prepush.log`. The first run builds
all libraries (about six minutes on a 12-core Mac), a later one only what changed, and a run on an unchanged tree is remembered like the
others. To run the checks again, run `./xmakew l -P . tools/prepush.lua --fresh`, after `./xmakew f -P . -c -y` where a fresh configuration is wanted.

Order and flags. The cheap checks run first and the heavy ones (`lowered members`, `lowered exports`, `light suites`,
`backports build`, `backports exports`, `backports device imports`, `backports init order`, `backports device globals`) last, and the run stops at the first check that fails, so a two-second `layout` failure does not wait
behind a build. `--keep-going` runs every check regardless (the old behaviour), `--list` prints the names with the heavy ones
marked, and `--only <check,...>` runs just those (names with a space are quoted: `--only "layout,light suites"`) for iterations;
an unknown name is an error, and a run with `--only` says that a push needs all checks. The full run before a push stays
without flags. `light suites` runs its suites in up to four processes, no more than xmake's number of jobs
(`toolchain/tests/light_suites.lua` splits them into groups of about equal time by the recorded seconds of its slowest suites;
a run with one job runs them one after another): about four minutes one after another, one in four. The suites and the
tools they start use no system temporary folder: each suite works in a folder of its own under the scratch of the checkout,
a suite whose code, or a repository module it calls, calls `os.tmpdir()` or `os.tmpfile()` fails (`toolchain/modules/tmp_guard.lua`:
it looks at the caller, so it is not an interception of every write; xmake's own calls pass), `tmp_use_test` scans the sources
of the suites and of the tests that prepush runs, and the orchestrator of `light suites` runs every suite, named on the command
line or not, in child processes, and `prepush` starts each `lua()` step, with `XMAKE_TMPDIR` and `TMPDIR` set to a folder of its
own in that scratch (one folder per run of the suites, shared by its groups: xmake reads the variables once, so a process
cannot move its own; the same folder holds the scratch of the children, `REVENANT_TASK` naming a task inside it, so the
`tests.<hex>` folders that each suite made and left, 68 after a few runs, are removed at the end of the run), so the writes of
xmake and of the compilers are there too and two prepush runs of two worktrees share no `/tmp` path (the folder path is
about 125 characters in a worktree and 90 in the main checkout, a Unix socket path may not exceed 104 bytes, and no light
suite opens a socket there). Keep the caches
(`.cache`/`REVENANT_CACHE`, `build/backports-gate`) between runs: a cold `backports build`
takes about an hour and a warm one about a minute (a new worktree starts with the facts of the store, "Which analysis to
share"), and a deleted cache leaves references in the checkout's `.xmake`
that make a later check fail, so remove `.xmake` together with a cache it names. The gate's copy stays per checkout: its
own `.xmake` records the cache paths of the run that configured it, so a copy shared between checkouts would point at another
checkout's cache.

The compile cache. A fresh worktree has no `build` folder, so without a shared cache its first `backports build` compiles
every source again (about 3000, from six to thirty minutes with the load) although another worktree compiled the same
files. xmake's builtin cache (the `cache compiling` lines of the log) cannot help: it lives in the tree's own
`build/.build_cache`, and its key is the compiler's flags and the preprocessed text, both of which carry the absolute
path of the tree (`-I<tree>/...`, `-ffile-prefix-map=<tree>=/port`, the `# 1 "<tree>/..."` line markers). So the Backports targets (the rule
`backports.cached` of `frameworks/Backports/xmake.lua`) compile through ccache when it is installed. `toolchain/modules/apple/ccache.lua` gives
each target a generated shim in place of its four compilers, `<store>/ccache/shim/<key>/clang`, which execs `ccache <the clang of the llvm
package>` with its settings in its own environment: `CCACHE_BASEDIR` the parent of the main checkout, so that every worktree under it hashes the
same paths, and the folder xmake builds packages in, whose month and build hash then stay out of a key (a wrapper package reaches the
checkout through the link `revenant` in its build folder, `toolchain/modules/apple/wrapper.lua`, so its sources have one name from every
checkout), `CCACHE_NOHASHDIR`, `CCACHE_COMPILERCHECK=content`, the folder `<store>/ccache/cache`,
and a `CCACHE_CONFIGPATH` of its own, so the user's `ccache.conf` is neither read nor edited and a machine without one behaves the same. The shim also clears every other
`CCACHE_*` variable of the invoking shell, except `CCACHE_LOGFILE`, `CCACHE_DEBUG`, `CCACHE_DEBUGDIR` and `CCACHE_DISABLE`, which only observe or
switch off: an ambient `CCACHE_IGNOREOPTIONS=-D*`, which a user may keep for another project, would otherwise answer a compile with another `-D`
from the cache. It turns
xmake's builtin cache off for the target, so that one cache owns the compile and nothing is wrapped twice. The only sloppiness is
`include_file_ctime,include_file_mtime`, which a fresh checkout needs because its files are younger than the compile: `system_headers` would let
an edit of `neon/include`, which the toolchain passes as `-isystem`, leave a stale hit, and `time_macros` would cache what depends on the clock.
Objects are the same bytes at any tree path and hold no path of the tree: xmake gives the compiler its sources relative to the
project, so an object ccache makes equals one clang makes on its own (a source named by an absolute path would differ, because ccache hands clang
the source relative to its working directory and `__FILE__` then reads differently). The compiles that pass `-ivfsoverlay` (about 5%, the generated `build/generated/backports/overlay-<triple>/vfs.yaml`) are not cached:
ccache refuses them without the `ivfsoverlay` sloppiness, which would make it ignore the overlay's content; the overlay records a digest of its inputs
(`input.digest`), so putting its digest into the key would let them be cached safely, which is not done. A first tree takes about 50 minutes on a loaded
12-core Mac and a second tree, with the cache warm, about 6. With `REVENANT_CCACHE=off` (xmake's builtin cache) the objects differ in
the `sdk` field of the version load command (`n/a` where ccache's reads the SDK version), and the linked dylibs are the same bytes.
`REVENANT_CCACHE=off` compiles without ccache; without ccache installed nothing changes.

A cold `backports build` is mostly packages (`libcxx`, `tessdata` with every language, `openssl-host`, `tesseract`,
`leptonica`, `zxing-cpp`, `ffmpeg-hevc`, `boringssl`, `ld64`) and then the Backports libraries; a machine without the
cache builds all of them from source, which is why a warm cache is kept.

`recipe digests` is remembered like the others, by the files its recipes list, the digest files and the SDK facts, so a second
prepush on the same tree runs no check, and an edit of a document runs only the checks that read documents. `./xmakew l -P . tools/prepush.lua test`
checks the keys and the memo (3, 10, 1,000 and 30,000 untracked files are all in the manifest with git's own digests, a changed
one changes the key of a check that reads everything, a file of a private folder changes none, a list git's output cannot give
cleanly and a git that fails are refused and leave no list file behind, names with a space, a newline, Cyrillic, a leading dash,
quotes and a tab and a staged rename that is edited again keep their own digests, and the ignored list of the Backports gate
keeps every entry): an edit, an untracked file, a deleted file and a named environment variable each change the keys of the
checks that read or name them, restoring them restores the keys, another folder or a new commit with the same files has the same
key, a file a check does not read leaves its key, a failing check runs again, the checks of one process run in one batch, and
`--fresh` runs them all. Its live test starts a real prepush run and checks that a line is in the log file while the process
that wrote it still runs. It finds its own probes by the root of its checkout in the command line and by a random number
(100000 to 9099999), not by the end of the command line and a number made from the pid, which could count and kill the probes of
a test running in another checkout; a probe of an imaginary other checkout with the same number must be neither counted nor
killed. Every probe is removed when a check fails too.
