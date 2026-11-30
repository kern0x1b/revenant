# 0022: Packages come from the local store only

Status: accepted. Supersedes [0007](0007-prebuilt-packages.md).

## Context

Decision 0007 fetched slow packages from the releases of a repository. There is no CI to make those releases, so a
package whose inputs changed was built locally anyway, and the fetch path was code and settings to keep.

## Decision

A package is built on the machine and reused from its local xmake store only. The module that fetched and packed
release archives, the settings that drove it and the tool that printed the release keys are removed. xmake builds a
package that is missing from the store. There is no replacement mechanism.

## Consequences

- The first build on a machine compiles LLVM, Swift and ld64 from source, which takes hours.
- A package's key is xmake's build hash; see [0017](0017-build-hash-sorts-by-byte.md).
- The releases are deleted, so an older revision that asks for them builds from source.

## Enforced by

`digest_test` (`toolchain/tests/addon/digest_test.lua`) keeps each recipe's `port/digest.lua` equal to what its
sources give, so a changed input is a new key.

## Not enforced

Nothing in the build or the checks rejects a new fetch path.
