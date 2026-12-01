# 0019: One package store per machine, at a fixed path

Status: accepted; the trimming of the store is superseded by [0026](0026-the-store-keeps-what-a-project-uses.md)

## Context

Each worktree had a cache of its own with a package store inside, made by cloning another cache
and rewriting every absolute path in the clone. On one machine that was 75 stores, the same
package keys built two to four times (libcxx three times in one morning), 16 million files that every create and delete
passed through the file-system event daemon, and, when a cache was made by hand instead of cloned, a cold build of every
package (63 minutes on 2026-11-16). A clone was only as warm as the cache it came from, and a path that the rewrite did
not know about (a text file that named the source cache) kept pointing at the other cache.

The clone existed because an install records absolute paths (a CMake cache, a manifest, a `.pc` file, a response file), so
a store could not be moved or shared between two places. A store that never moves needs no rewrite.

## Decision

- There is one store per machine, a folder at a fixed absolute path: `REVENANT_STORE`, default `~/.revenant/store`.
  It holds the pinned xmake (`<store>/xmake/<key>`, one build per machine) and the package store
  (`<store>/xmake-global`, `XMAKE_GLOBALDIR`).
- The xmake of a key is built under a lock on `<store>/xmake/<key>.lock` (`flock` or `lockf`), re-checked under the lock, so
  launchers that ask at once wait for one build and use it; the build works in a folder of its own and is moved into place
  once, and it leaves its log only when it fails. The wait is the plain blocking lock, with no limit of its own; the launcher
  names the build log before it takes the lock, so a hung build is found from it.
- `./xmakew` links `xmake` and `xmake-global` of the cache to those folders and runs xmake with
  `XMAKE_GLOBALDIR=<store>/xmake-global`. A worktree's cache holds only what is the worktree's own: the
  scratch of its tasks, `dyld` and `firmware` when a task needs them. A relative `REVENANT_STORE` is refused.
- The lowered SDK overlay is not in the store. It is built in the folder of the build that uses it
  (`build/generated/backports/overlay-<triple>` under the apple-ios rule) and rebuilt there, in place, when its inputs change;
  `input.digest` in the folder says which inputs it was made from. A build folder that has no overlay yet makes its own. An
  overlay's `vfs.yaml` names its files by absolute path, and an installed package does not read it again.
- The key in `input.digest` takes the content of the SDK files the lowering reads, not the SDK's path: a header edited
  under the same path rebuilds the overlay. The stamp also records the path, because `vfs.yaml` names it, so the same SDK
  installed elsewhere rebuilds the folder under the same key. Hashing the headers costs far more than a `stat` of them, so
  `sdk.fingerprint` beside the stamp keeps the content hash with the inode, size, mtime and ctime it was taken from, and
  the hash is taken again only when those differ.
- A cache with a package store of its own, made before the store, is refused before `./xmakew` makes anything (no store, no
  link): remove its `xmake` and `xmake-global`. A real `xmake-global` beside the store's would be read by the tools that
  read it, and it is not the store's.
- Two installs of one package key never run at once (the install, download included, is locked per folder, `<installdir>.lock`),
  and the long
  builds that patch their sources unpack into a folder of their own for each recipe and configs
  ([ADR 0018](0018-source-folder-per-build.md), which names what remains shared), so one store serves several processes.

## Consequences

- A key is built once per machine, whatever worktree asks for it. A new worktree has all the packages at once.
- Nothing is rewritten, so nothing can be left pointing at another cache.
- `xmakew` changes, so its key changes: every machine builds xmake once more, into the store.
- A task that must not share packages (a trial) sets `REVENANT_STORE` and `REVENANT_CACHE` to empty folders and builds
  its own xmake and packages.
- The store is shared by every project that runs `xmakew` on the machine.

## Enforced by

`toolchain_light/shared_store_test`: the launcher takes the store from `REVENANT_STORE`, links the cache to it, runs xmake
with `XMAKE_GLOBALDIR` in it, takes a linked worktree's own `.cache` or any folder `REVENANT_CACHE` names, refuses a cache
that has a package store of its own, and refuses a relative store.
