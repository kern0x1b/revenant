# revenant

The platform for running current iOS software on old iOS releases (iOS 26.2 surface on iOS 6.1.3, iPhone 4S,
armv7), in one repository. Every component has the same layout (`xmake.lua`, a one-screen `README.md`, and its `src/`,
`include/`, `tests/`, `examples/` and `tools/` as it needs them), all documentation is in `docs/`, and `AGENTS.md` at the
top is the only agent file; the layout is spelled out there:

| Folder | What it is |
| --- | --- |
| `toolchain/` | the `apple-ios` toolchain, the rules and plugins that build an app, and the sources of the tools they use |
| [`emulator`](https://github.com/revenant-ios/emulator) | Revenant's emulator, in its own repository, as the package `emulator`: boots a firmware's own userland on macOS arm64 |
| `frameworks/SwiftUI/` | SwiftUI for iOS 6, implemented on UIKit for armv7 (module `SwiftUI`) |
| `frameworks/Combine/` | Combine down to iOS 6, armv7 (module `Combine`) |
| `frameworks/Backports/` | newer Apple frameworks backported to iOS 6: Objective-C and Swift libraries, each built by its target |
| [`recompiler`](https://github.com/revenant-ios/recompiler) | static recompiler of arm64 iOS applications into armv7 binaries for iOS 6, in its own repository; the package `packages/r/recompiler` builds it |
| `agent-skills/` | skills for coding agents that build modern apps for old iOS |
| `frameworks/WebKit/` | a current WebKit built for armv7 (the engine is `packages/w/webkit`: upstream at a commit plus the port's patches) |

Names: the repository and the platform are revenant; a folder is named for what it holds (`toolchain/`,
`agent-skills/`); a group of products is named by its role (`frameworks/`); a member that implements
an Apple framework is named after that framework (`frameworks/SwiftUI`, `frameworks/Combine`, `frameworks/WebKit`).

Applications built on the platform are not members and are not named here: they live outside it and consume the
toolchain as an xmake repository.

## Build and test

On macOS arm64 with Xcode 26.6 selected:

```
xmake f -P . -y
xmake test -P .
```

Packages are built on this machine and reused from the shared store. The first configure on a machine downloads LLVM and builds
Swift and ld64 from source, which takes hours. `xmake test -P .` runs every host test. The repository checks run in
seconds; the light toolchain suites need no package builds. `xmake test -P . 'repository/*'` runs the
copied-text and credential checks. The suites and what runs where:
[the toolchain's tests](docs/reference/toolchain/tests.md). The same steps, from a clean clone to a built Backports library, are in [the getting-started guide](docs/guides/getting-started.md).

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

Third-party code is never a copy here: `dynarmic` is MC-XiaoXiao's dynarmic at a commit plus our arm64 backend as
patches, `boost` the 1.81.0 release archive by its checksum, and the module `Combine`
OpenCombine at a commit plus the patches of `revenant@combine`.

### The members for iOS

`SwiftUI`, the SwiftUI demo, snapshot bundle, engine tests, probe and typechecks are targets of the graph for iphoneos,
and Combine is the package `combine` they take; Revenant's other packages are third-party code to them (the Swift
runtime, libc++, the SDK and the tools). The components' targets are described in [the architecture](docs/explanation/architecture.md). They are built with `xmake f -P . -p iphoneos -a armv7`. A configure of the whole iOS graph also requires `swift-runtime` and `libcxx`, and builds them from source when the store does not hold them. To build less, configure one component at a time (`--component=Backports`, `--component=Swift`); see [the packages reference](docs/reference/toolchain/packages.md). The option
`--emulate=y` also requires the emulator, so that `xmake emulate -P .` installs their packages into an emulated
device and runs them there.

The toolchain is the `toolchain/` folder, an ordinary part of the project: the top `xmake.lua` includes it with
`includes("toolchain")`, which adds its modules (`add_moduledirs`), its plugins (`add_plugindirs`) and its rules and
toolchain under the namespace `revenant` (`revenant::app`, `revenant::apple-ios`). Modules are imported as
`revenant.<module>`. The package repository is the checkout's root, declared with `add_repositories("revenant .")`.

`REVENANT_REPO` names another checkout of revenant for the packages (a released tree whose packages are installed already).
`revenant@combine` is the package of OpenCombine with our patches, the one member that is third-party code. Combine's
test targets take the upstream tree from the same package, in its `src/`.

## Licences and policies

Each member is under the licence in its own folder: the emulator, in [its own repository](https://github.com/revenant-ios/emulator), under MPL-2.0 (with [its notice](https://github.com/revenant-ios/emulator/blob/main/docs/reference/notice.md)), every other member under
MIT. A member that builds on third-party code lists it in its third-party notice, `docs/reference/<member>/third-party.md`; the code itself comes in as a package
of the package repository (`packages/`) or of the toolchain. [CONTRIBUTING.md](CONTRIBUTING.md) and [SECURITY.md](SECURITY.md) hold for all members.
