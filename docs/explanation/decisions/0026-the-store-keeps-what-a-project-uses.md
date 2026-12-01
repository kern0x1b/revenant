# 0026: The store keeps what a project uses

Status: accepted; supersedes [0024](0024-no-own-store-trimming.md), and the shared cache folder and the missing cleanup
step of [0018](0018-source-folder-per-build.md)

## Context

The store of one machine grew by things nothing reads. An install stayed when the recipe or the configs which made it
had changed and no project resolved its key any more. A build left its downloads, unpacked sources and build tree in a
cache folder which every build of one version shared, so none of it could be removed while another build might use it.
xmake's own clean does not know which projects use an install: it notes in an install only the projects whose targets
link it, and nothing for a toolchain or a binary package.

A size cap would not fix the cause: it removes what is used as readily as what is not
([0024](0024-no-own-store-trimming.md) removed such a layer).

## Decision

- Nothing which is not needed stays after an install. Each build has a cache folder of its own, named by its build hash,
  and removes it once the package is installed and tested. A failed install keeps it. A download with a known sha256 is
  kept once, in `cache/downloads`. A recipe whose install needs its cache folder afterwards sets the policy
  `package.keeps_cache` and says why; no recipe does.
- An install says who uses it. Every require records, before it installs, what it resolved for its project, platform
  and architecture.
- An install is removed because nothing uses it, never because the store is large. There is no threshold of size or of
  free space.
- The seven days before an unused install goes are only a term of grace for a project which disappears for a while (a
  worktree between two tasks, a disk which is not attached). They do not remove anything a project uses.
- The rules are in [The package store](../../reference/toolchain/store.md).
- Removal from the machine's store is not switched on: `tools/clean.lua --dry-run` reports what the rules would remove,
  and the sweep removes only in a store a test makes. Switching it on is a change of its own.

## Consequences

- A project is a user only after it has required with an xmake which records. Until then an install which a project
  links is kept by the note xmake leaves in the install, but a toolchain or a binary package it uses has no such note.
  Every live checkout requires again before removal is switched on.
- A tool which links installs by path, with no xmake project, names them in `roots/<name>.txt`.
- A require of a whole project replaces what its platform and architecture resolved, so an option which resolves other
  packages releases the previous ones to the term of grace.
- A resumed or repeated build clones and unpacks anew; a download with a sha256 is not fetched again.
- What the cache held before this decision stays until someone removes it.

## Enforced by

`toolchain_light/store_install_test` (what a require records and what an install leaves),
`toolchain_light/store_retention_test` (two checkouts with two builds of one package: the install of the one which is
gone is removed after the term, the other stays), `toolchain_light/source_lock_test` (builds of one version at once).
