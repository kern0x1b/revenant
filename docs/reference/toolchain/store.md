# The package store

What the store keeps, and when an install goes. The decision is
[ADR 0027](../../explanation/decisions/0027-one-install-of-each-kind.md); the folders of the store are in
[the machine guide](../../guides/machine.md#what-lives-where). The paths below are relative to
`<store>/xmake-global/.xmake` unless they say otherwise.

## What is kept

| What | Where | How long |
| --- | --- | --- |
| an install | `packages/<letter>/<package>/<version>/<hash>` | while an existing project lists it |
| the cache folder of a build | `cache/packages/<yymm>/.../<hash>` | removed once the install has passed its test; after a failed install, to the end of the month |
| a download with a sha256 | `cache/downloads/<sha256>` | one copy, kept |

A package with the policy `package.keeps_cache` keeps its cache folder after the install. A git clone is inside that
folder and goes with it. No limit of size or free space exists, and no count of days.

## When an install is used

The rule is xmake's own, the one of `xmake require --clean`. An install is used while

- its `references.txt` names a project folder which exists, and
- that project lists the install in `.xmake/<host>/<arch>/cache/references`, which every configure of the project writes
  whole: it holds what the project resolved last for that platform and architecture.

So a project which changes its configuration lists the new install only, and the previous one is no longer used. Another
project which lists an install keeps it.

xmake writes the project in `references.txt` only for what a target links. The require writes it into every install the
project resolved, a toolchain or a binary package too.

## When it runs

Inside `xmake require` and `xmake f` of a whole project, once the packages are resolved and listed, and never in the
middle of an install. It removes

- the installs of the packages the project resolved which no existing project lists, with the lock file beside each, and
  with the folder `<hash>.g<token>` of a link `<hash>` and the link (a link is used when either is listed);
- the empty folders of the version and of the package;
- the folders of the past months in `cache/packages`.

It removes nothing while a package of the project is not installed yet, or its install failed: the project lists nothing
of it, and the install it had is the one that works. An install whose `<hash>.lock` a process holds is being installed,
and stays.

A require holds `unused.lock`, shared, from before it loads the packages until it lists them. The removal takes it
exclusively, and is skipped when another require holds it; the next require removes what was left.

An install which no project has noted, one that a checkout on an older xmake wrote, is removed by the first require of
another checkout, and built again when it is needed.

## The xmake builds

`./xmakew` builds a new xmake when the pin or a patch changes. Once the new one is in place it removes the folders of
`<store>/xmake` which no worktree of the checkout names, with their `.lock` and `.log`. When it cannot list the
worktrees it removes nothing.

## roots

`<store>/roots/<name>.txt` names the installs a tool uses by path, without being an xmake project. No removal reads
these files now.
