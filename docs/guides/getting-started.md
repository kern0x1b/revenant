# From a clean clone to a green test run

This guide takes a Mac from a `git clone` to two results: `./xmakew test -P .` ends green, and the Backports
library builds. Every command in it was run from a clean clone, on an empty revenant home, with `-j 2` where a
build takes a job count. The first configure installs the packages the project needs: in the verification run that
was thirteen, most of them built from source (boost and dynarmic among them), and it took about five minutes with
LLVM, Swift and ld64 already in the store. The
Swift component, which CI's `swift` job builds, is not part of these steps.

## What you need

- An Apple silicon Mac with the Command Line Tools: `xcode-select --install`.- Network access to github.com, for the clone and the package sources.
- Disk space: the verification run's package store and build folders took between 4 and 6 GB across two runs of the steps below, with LLVM, Swift and ld64 already in the store.

## 1. Clone

    git clone https://github.com/kern0x1b/revenant.git
    cd revenant

## 2. Read the map

[The README](../../README.md) says what the repository holds. [The architecture](../explanation/architecture.md)
says what the three layers are, and [the decisions](../explanation/decisions/README.md) say which rules are
enforced by a check and which are not. Neither is needed to run the commands below.

## 3. Configure

    ./xmakew f -P . -y --emulator_vulkan=n

The first run of `./xmakew` on a machine builds the pinned xmake into the shared store, `~/.revenant/store/xmake/`, which takes a few
minutes; later runs and other checkouts reuse it. Packages are
built on this machine and kept in the same store: the first configure on a machine builds LLVM, Swift and ld64 from
source, which takes hours (LLVM alone is about 3,200 build steps). `--emulator_vulkan=n` leaves the emulator's Vulkan
backend off, as CI does.

## 4. Run the tests

    ./xmakew test -P . -j 2

The last line reads `100% tests passed, 0 test(s) failed`. A count of expected failures is reported on the same
line, and it does not make the run red.

A test name or pattern that matches no suite prints `nothing to test` and exits 0. That exit status is not a pass: no
test ran. Read the summary line as well, and check that it counts at least one test passed.

To see the cheap checks first, which take seconds:

    ./xmakew test -P . 'repository/*'

[The toolchain's tests](../reference/toolchain/tests.md) say what each suite covers and what needs a device.

## 5. Build the Backports library

    ./xmakew f -P . -p iphoneos -a armv7 --component=Backports -y -v
    ./xmakew l -P . frameworks/Backports/tools/generate.lua
    ./xmakew build -P . -j 2

The first command selects the Backports component, which `frameworks/Backports/xmake.lua` defines. The second
reads the facts of every framework and writes the generated sources under `build/generated/backports`. The third
builds the libraries. They land in `build/iphoneos/armv7/release/`, one `lib<Name>Backports.dylib` per framework, for
example `libFoundationBackports.dylib`. The build took about ten minutes on the re-run of the merged branch, which
also checked the exports report.

This reconfigures the checkout, so step 3 has to be run again before the tests. [The Backports overview](../../frameworks/Backports/README.md)
lists what each library provides.

## When something stops

- `package(<name>) is being accessed by other processes, please wait!` means another install holds that
  package's lock. It goes on when that install finishes. It can also appear within one run, when two installs
  of the same package meet. If it does not clear, look for a stuck xmake with `pgrep -fl xmake`.
- `Building CXX object` lines for LLVM mean the store does not hold this build of it, and it is being built from
  source, which takes hours. A later configure takes it from the store.
- To keep a trial apart from your own cache and packages, export `REVENANT_CACHE` and `REVENANT_STORE` (an absolute path)
  to empty folders before step 3. The trial then builds its own xmake and every package it needs.
- To give the cache back, see [the machine guide](machine.md).
