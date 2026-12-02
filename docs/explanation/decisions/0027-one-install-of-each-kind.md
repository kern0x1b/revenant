# 0027: The store keeps one install of each kind

Status: accepted; supersedes the records of projects, the term of grace and the sweep of
[0026](0026-the-store-keeps-what-a-project-uses.md)

## Context

[0026](0026-the-store-keeps-what-a-project-uses.md) added a layer of records of its own: a file for each project, a
mark of the time an install was found unused, a sweep which ran from `tools/clean.lua` and the daily run of `./xmakew`,
and a term of grace. xmake already has the rule: an install is used while an existing project lists it in its
`cache/references` and the `references.txt` of the install names that project (`xmake require --clean`). The layer
duplicated it, ran apart from the build, and left the store full between two sweeps.

## Decision

- The rule is xmake's. The records of 0026, `unused.txt`, `swept.txt`, `users/` and `toolchain/modules/store_retention.lua`
  are gone, and so are the numbers of days.
- The rule runs inside the require: once a project has resolved its packages and listed them, the installs of the same
  packages that no existing project lists are removed, with their lock files and the links of generations. The build
  caches of past months go in the same step. There is no separate step of cleaning.
- Nothing is removed while a package of the project is not installed yet or its install failed: the project lists
  nothing of it, and the previous install is the one that still works.
- An install whose lock (`<hash>.lock`) a process holds is being installed, and stays.
- `xmake require` holds `unused.lock`, shared, from before it loads the packages until it lists them; the removal takes
  it exclusively and is skipped when it cannot.
- xmake writes the project in the `references.txt` of an install only for what a target links; the require writes it
  into every install the project resolved, so a toolchain or a binary package has its project too.
- `./xmakew` removes the xmake builds that no worktree of the checkout names, once it has built a new one.

## Consequences

- A project which changes its configuration and requires again has one install of the package, not two.
- A project which is configured for another platform replaces, in its `cache/references`, the list of the first one, so
  the installs of the first are removed once nothing else lists them.
- An install of a checkout that never required with this xmake has no `references.txt` entry and is removed by the
  first require of another checkout. It is built again when that checkout needs it.
- `roots/*.txt` are no longer read by any removal.
- The other kinds in the store (`backports`, `lowered`, `memo`, `suite-memo`, `ccache`, `roots`) have no rule yet.

## Enforced by

`toolchain_light/store_install_test` (in a store of its own: one install of a kind after a change of the
configuration, the install of another existing project stays, an install whose lock is held stays, a failed require
removes nothing, a past month goes).
