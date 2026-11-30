# 0019: One package store per machine, at a fixed path

Status: accepted; the trimming of the store is superseded by [0024](0024-no-own-store-trimming.md)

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
  once, and it leaves its log only when it fails. The wait is bounded: the launcher says every 30 seconds who holds the lock
  (the builder writes its process, its start and the start time of that process to `<store>/xmake/<key>.holder` by a temp file
  and a rename, so a reader never sees half a record, and a process number that another process has taken is told from the
  builder by that start time) and for how long, and stops with an error after
  1800 seconds (`REVENANT_XMAKE_BUILD_WAIT`, `REVENANT_XMAKE_BUILD_POLL`, both at least 1), because a build that hangs under a lock
  with no limit blocks every launcher of its key and says nothing.
- `./xmakew` links `xmake` and `xmake-global` of the cache to those folders and runs xmake with
  `XMAKE_GLOBALDIR=<store>/xmake-global`. A worktree's cache holds only what is the worktree's own: the
  scratch of its tasks, `dyld` and `firmware` when a task needs them. A relative `REVENANT_STORE` is refused.
- The lowered SDK overlays are in the store too (`<store>/lowered/<digest>`, `lowered.shared_overlay_folder`), not in the
  cache of a checkout. An overlay's `vfs.yaml` names its files by absolute path and the packages that were built against it
  link to the folder, so an overlay in a cache per checkout was one overlay per checkout and a link that no other
  checkout's packages could share. Each overlay is locked by `lowered/<digest>.lock` while it is built. An installed package does not read its overlay again; a missing one is built again by the next
  call that asks for that digest.
- A cache with a package store of its own, made before the store, is refused before `./xmakew` makes anything (no store, no
  link): remove its `xmake` and `xmake-global`. A real `xmake-global` beside the store's would be read by the tools that
  read it, and it is not the store's.
- Two installs of one package key never run at once (the install, download included, is locked per folder, `<installdir>.lock`),
  and two keys
  of one package build in their own copies of the sources ([ADR 0018](0018-source-folder-per-build.md)), so one store
  serves any number of processes.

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
