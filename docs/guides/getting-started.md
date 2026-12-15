# From a clean clone to a green test run

This guide takes a Mac from a `git clone` to two results: `xmake test -P .` ends green, and the Backports
library builds. The first configure installs the packages the project needs, most of them built from source (boost and
dynarmic among them). The Swift component (`--component=Swift`) is not part of these steps.

## What you need

- An Apple silicon Mac with the Command Line Tools: `xcode-select --install`.
- Network access to github.com, for the clone and the package sources.
- Free disk space for the packages (xmake's global folder) and the build folders, which grow with each package built and each build.

## 1. Clone

    git clone https://github.com/revenant-ios/revenant.git
    cd revenant

## 2. Read the map

[The README](../../README.md) says what the repository holds. [The architecture](../explanation/architecture.md)
says what the three layers are and which placement rules hold. Neither is needed to run the commands below.

## 3. Configure

    xmake f -P . -y

`xmake` is the release that `set_xmakever` names in `xmake.lua`, installed the usual way. Packages are built on the host
and kept in xmake's global folder, `~/.xmake` or `XMAKE_GLOBALDIR`: the first configure on a machine downloads LLVM and
builds Swift and ld64 from source, which takes hours.

## 4. Run the tests

Before the host tests, `xmake show -P .` must print `plat: macosx`. If it does not, run `xmake f -P . -c` first.

    xmake test -P . -j 2

The last line reads `100% tests passed, 0 test(s) failed`. A count of expected failures is reported on the same
line, and it does not make the run red.

A test name or pattern that matches no suite prints `nothing to test` and exits 0. That exit status is not a pass: no
test ran. Read the summary line as well, and check that it counts at least one test passed.

To see the cheap checks first, which take seconds:

    xmake test -P . 'toolchain_light/*'

[The toolchain's tests](https://github.com/revenant-ios/toolchain/blob/main/docs/reference/toolchain/tests.md) say what each suite covers and what needs a device.

## 5. Build the Backports library

    xmake f -P . -p iphoneos -a armv7 --component=Backports -y -v
    xmake l -P . frameworks/Backports/tools/generate.lua
    xmake build -P . -j 2

The first command selects the Backports component, which `frameworks/Backports/xmake.lua` defines. The second
reads the facts of every framework and writes the generated sources under `build/generated/backports`. The third
builds the libraries. They land in `build/iphoneos/armv7/release/`, one `lib<Name>Backports.dylib` per framework, for
example `libFoundationBackports.dylib`.

This reconfigures the checkout, so step 3 has to be run again before the tests. [The Backports overview](../../frameworks/Backports/README.md)
lists what each library provides.

## When something stops

- `package(<name>) is being accessed by other processes, please wait!` means another install holds that
  package's lock. It goes on when that install finishes. It can also appear within one run, when two installs
  of the same package meet. If it does not clear, look for a stuck xmake with `pgrep -fl xmake`.
- `llvm` is downloaded as one archive, so the first configure needs the network for it. No LLVM compile line appears, since LLVM is not built here.
- To keep a trial apart from your own cache and packages, export `REVENANT_CACHE` and `REVENANT_STORE` (an absolute path)
  and `XMAKE_GLOBALDIR` to empty folders before step 3. The trial then builds every package it needs.
- To give the cache back, see [the machine guide](machine.md).
