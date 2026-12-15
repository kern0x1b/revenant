# revenant

The platform for running current iOS software on old iOS releases (iOS 26.2 surface on iOS 6.1.3, iPhone 4S,
armv7), in one repository. Every component has the same layout (`xmake.lua`, a one-screen `README.md`, and its `src/`,
`include/`, `tests/`, `examples/` and `tools/` as it needs them), all documentation is in `docs/`, and `AGENTS.md` at the
top is the only agent file; the layout is spelled out there:

| Folder | What it is |
| --- | --- |
| [`toolchain`](https://github.com/revenant-ios/toolchain) | the `apple-ios` toolchain, the rules and plugins that build an app, and the sources of the tools they use: an xmake addon in its own repository, pinned here by commit |
| [`emulator`](https://github.com/revenant-ios/emulator) | Revenant's emulator, in its own repository, as the package `emulator`: boots a firmware's own userland on macOS arm64 |
| `frameworks/SwiftUI/` | SwiftUI for iOS 6, implemented on UIKit for armv7 (module `SwiftUI`) |
| `frameworks/Combine/` | Combine down to iOS 6, armv7 (module `Combine`) |
| `frameworks/Backports/` | newer Apple frameworks backported to iOS 6: Objective-C and Swift libraries, each built by its target |
| [`recompiler`](https://github.com/revenant-ios/recompiler) | static recompiler of arm64 iOS applications into armv7 binaries for iOS 6, in its own repository; the package `packages/r/recompiler` builds it |
| `frameworks/WebKit/` | a current WebKit built for armv7 (the engine is `packages/w/webkit`: upstream at a commit plus the port's patches) |

Names: the repository and the platform are revenant; a folder is named for what it holds (`docs/`); a group of products is named by its role (`frameworks/`); a member that implements
an Apple framework is named after that framework (`frameworks/SwiftUI`, `frameworks/Combine`, `frameworks/WebKit`).

Applications built on the platform are not members and are not named here: they live outside it and consume the
toolchain as an xmake repository.

## Build and test

On macOS arm64:

```
xmake f -P . -y
xmake show -P .
xmake test -P .
```

`xmake show -P .` must print `plat: macosx` before the host tests run. Packages are built on this machine and kept in
xmake's global folder. The first configure on a machine downloads LLVM and builds Swift and ld64 from source, which takes hours. `xmake test -P .` runs every host test. The light toolchain suites need no package builds. The suites and what runs where:
[the toolchain's tests](https://github.com/revenant-ios/toolchain/blob/main/docs/reference/toolchain/tests.md). The same steps, from a clean clone to a built Backports library, are in [the getting-started guide](docs/guides/getting-started.md).

## One xmake project

`xmake.lua` at the top is the project: it includes every member's own `xmake.lua`, so all targets are one graph and
a member uses another's target with `add_deps`. `xmake f -P . -y && xmake` at the top builds everything, `xmake
build -P . <target>` one target, `xmake test -P .` the tests.

The project needs the released xmake named by `set_xmakever` in `xmake.lua`, installed the usual way. Packages
install into xmake's own global folder (`~/.xmake`, or `XMAKE_GLOBALDIR`).

| Path | What it is |
| --- | --- |
| `packages/<letter>/<name>/` | an xmake package: third-party code as the upstream by url and commit or checksum, our changes in `patches/` applied in order by `add_patches`, and the build files of an upstream that has none in `port/` |

The three layers (components, the package repository, the toolchain), what each folder is, and how an app
built outside this checkout gets our libraries: [docs/explanation/architecture.md](docs/explanation/architecture.md).

Third-party code is never a copy here: `dynarmic` is a revenant-ios fork at a commit, `boost` the 1.81.0 release
archive by its checksum, and `combine` is a revenant-ios fork of OpenCombine at a commit (`packages/c/combine`).

### The members for iOS

`SwiftUI`, the SwiftUI demo, snapshot bundle, engine tests, probe and typechecks are targets of the graph for iphoneos,
and Combine is the package `combine` they take; Revenant's other packages are third-party code to them (the Swift
runtime, libc++, the SDK and the tools). The components' targets are described in [the architecture](docs/explanation/architecture.md). They are built with `xmake f -P . -p iphoneos -a armv7`. A configure of the whole iOS graph also requires `swift-runtime` and `libcxx`, and builds them from source when xmake's package folder does not hold them. To build less, configure one component at a time (`--component=Backports`, `--component=Swift`); see [the packages reference](https://github.com/revenant-ios/toolchain/blob/main/docs/reference/toolchain/packages.md). The option
`--emulate=y` also requires the emulator, so that `xmake emulate -P .` installs their packages into an emulated
device and runs them there.

The toolchain is [revenant-ios/toolchain](https://github.com/revenant-ios/toolchain), an xmake addon. The root `pin.lua`, which
`xmake.lua` includes, adds it by its commit (`add_addons("toolchain <commit>")`), includes its entry (`includes("@addon/toolchain/toolchain")`)
and so registers the package repository `toolchain`; its modules, plugins and rules come under the namespace `revenant`
(`revenant::app`, `revenant::apple-ios`). Requests of toolchain packages are `toolchain@<name>`, and the checkout's own
packages are `revenant@<name>`. `REVENANT_TOOLCHAIN` names a local checkout of the toolchain instead of the addon. `pin.lua`
also declares the checkout's root as the package repository, `revenant`.

`REVENANT_REPO` names the checkout that some tests and the WebKit port read; it defaults to this checkout.
`revenant@combine` is the package of OpenCombine with our patches, the one member that is third-party code. Combine's
test targets take the upstream tree from the same package, in its `src/`.

## Licences and policies

The licence of each file is set in `REUSE.toml`, and the licence texts are in `LICENSES/`: MIT is the default, and the
files that carry another licence are named there. The emulator, in [its own repository](https://github.com/revenant-ios/emulator),
is under MPL-2.0 (with [its notice](https://github.com/revenant-ios/emulator/blob/main/docs/reference/notice.md)). A member that builds on third-party code lists it in its third-party notice, `docs/reference/<member>/third-party.md`; the code itself comes in as a package
of the package repository (`packages/`) or of the toolchain. [CONTRIBUTING.md](CONTRIBUTING.md) and [SECURITY.md](SECURITY.md) hold for all members.
