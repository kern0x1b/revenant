# 0024: The store is trimmed with xmake's own command

Status: superseded by [0026](0026-the-store-keeps-what-a-project-uses.md); superseded the trimming of
[0019](0019-one-package-store-per-machine.md)

## Context

revenant kept a second layer over the package store: a size cap, an order of eviction, roots files, a record of each
build's size, and a second xmake process before and after every build command to run them. xmake can already remove
packages from its store (`xmake require --clean`). The layer was code to keep correct on every start, and it removed
installs without anyone asking for it.

## Decision

- Nothing trims the store by itself, and `./xmakew` runs no other command around the one it is given.
- Packages are removed by a person, when no build runs, from the list that
  `./xmakew require -P . --clean --clean_modes=package` gives
  ([the machine guide](../../guides/machine.md#how-to-free-disk)). Without `--clean_modes=package` xmake also removes
  the sources of the current month without asking.
- What xmake's command does not reach, the old source folders by month, is removed by hand
  ([the machine guide](../../guides/machine.md#how-to-free-disk)).

## Consequences

- The store grows until someone frees it.
- xmake knows nothing of what other tools build against, so whoever removes packages reads the list first.

## Enforced by

Not enforced.
