# Architecture

revenant has three layers. Every top-level folder belongs to one of them, and every piece of code belongs to exactly one.

## The three layers

**Components** are our code. Each component is a folder with its own `xmake.lua`, which defines its targets and its tests: `frameworks/<Framework>` (Backports, Combine, SwiftUI, WebKit), and the `src/` of `toolchain/`. The emulator, the recompiler and the firmware tools are components of the same kind in their own repositories, [revenant-ios/emulator](https://github.com/revenant-ios/emulator), [revenant-ios/recompiler](https://github.com/revenant-ios/recompiler) and [revenant-ios/firmware-tools](https://github.com/revenant-ios/firmware-tools): revenant takes each as a package pinned to one of its commits. `agent-skills/` is a component of another shape: it holds skills and their tests, and no target of its own. A component builds its own sources and uses another component only through the build graph: `add_deps` for a target of the same checkout, or `add_packages` for a package. It never reaches into another component's folder by a path.

**The package repository** holds external code and nothing else. A package is `packages/<letter>/<name>/`: the upstream by url and version or commit, our changes as `patches/` applied in order, and the build glue of an upstream that has no build files of its own (`port/`). The toolchain's inputs are packages too: llvm, swift, the iPhoneOS SDK, ld64 and the rest. `addons/<letter>/<name>/` is the one recipe that installs the addon itself.

**The addon and the toolchain** are `toolchain/`, the xmake addon `revenant`. It holds the `apple-ios` toolchain, the rules that build an app, a daemon, a tweak, a library or Swift code, the checks that run against a built binary, and the `deb` and `emulate` plugins. Stock xmake installs it from `addons/r/revenant/xmake.lua`, which pins a commit; inside the checkout `xmake` takes it from `toolchain/` directly.

## What each top-level folder is

| Folder | Layer | What it holds |
| --- | --- | --- |
| `AGENTS.md`, `README.md`, `CONTRIBUTING.md`, `SECURITY.md` | | the documents of the repository |
| `LICENSES/`, `REUSE.toml` | | every licence text once, and which paths each covers |
| `xmake.lua`, `xmakew` | | the one build graph, and the pinned xmake that runs it |
| `tools/` | | the repository's Lua tools: layout, keys, clean, publish |
| `docs/` | | all documentation, by kind and then by component |
| `frameworks/`, `agent-skills/` | components | our code |
| `toolchain/` | addon | the addon `revenant`, and the `src/` of the tools and shims it builds |
| `packages/` | package repository | external code, by letter and name |
| `addons/` | package repository | the recipe that installs the addon |

## How it fits together

```
  components (our code)     frameworks/*  toolchain/src/*
        |                   each folder: xmake.lua defines its targets
        |  add_deps (a target of this checkout)
        |  add_packages (a package, by name)
        v
  package repository        packages/<l>/<name>/   url + commit, patches/, port/
  (external code)           addons/<l>/<name>/     the addon's recipe
        |
        |  add_requires("revenant@<name>")
        v
  addon and toolchain       toolchain/: apple-ios toolchain, rules, checks, plugins
```

## How an outside project gets our libraries

An app built by a project outside this checkout takes our libraries in two ways, and each one is standard xmake.

1. **The addon**, which supplies the toolchain and the rules (`includes("@addon/revenant/apple-ios")`, `add_rules("revenant::app")`). It is stock xmake's `add_addons("revenant ...")`, from the pinned commit in `addons/r/revenant/xmake.lua`.
2. **The packages of our components**, which the checkout writes with `xmake package`. The package action builds each target and writes a package per target into `<dir>/packages/<letter>/<name>/`, with an `xmake.lua` whose `on_fetch` returns the libraries, the link directories and the include directories. The outside project names that directory as a repository and requires the package. This is the shape; the package names are the target names in lower case:

```lua
add_repositories("revenant <checkout>")
add_repositories("built <dir>")
add_addons("revenant ...")
add_requires("swiftui")
add_packages("swiftui")
```

`<checkout>` supplies the external packages the outside project also needs (the Swift runtime, libc++, the SDK), and `<dir>` supplies the packages generated from our targets. A package generated with `xmake package -P . -o <dir>` is consumed by naming `<dir>` as a repository. On iOS, the route is used for the Backports only, through `revenant@backports` below.

The Backports libraries come as one package, `org.revenant.backports`, which `xmake deb -P .` writes; [the package guide](../guides/backports/package.md#what-the-package-holds) says what it holds.

An app built outside the checkout gets the Backports through `revenant@backports` (alias `backports`), which the apple-ios include requires for every project that is not compat-only, except one that sets `REVENANT_BACKPORTS_LIBRARIES` and one configured with `--component=Backports` (it builds the libraries itself, so a package keyed by their sources would be a second build of the same code). A Swift target that imports Foundation, and is not one of the Backports' own targets, takes that package (`toolchain/modules/revenant/apple/backports.lua`), so it links `libFoundationBackports` from the package's links and link directories. The package is a shared package: packaging writes `org.revenant.backports` as a `Depends` of the app's deb when the binary records the library's path. The package builds only the libraries named by `REVENANT_BACKPORTS_LIBRARIES`, with the libraries they link from the same package. Packaging does not refuse the flat-namespace `NSURLComponents` and `NSURLQueryItem` references of the Swift Foundation overlay, so on iOS 6 an app that uses them needs FoundationBackports loaded at launch.

## Targets and packages



Our code is a target of its component, and the component's `xmake.lua` defines it:

- `frameworks/SwiftUI`: the `SwiftUI` target, which takes Combine from the package, and its demo, snapshot, test, probe and typecheck targets.
- `frameworks/Combine`: the test targets only. The module is the package `combine`.
- `frameworks/Backports`: the Objective-C libraries, `RevenantCoding`, the `RevenantCKWebAuth` library and the tweak `revenant-callkit-screen`.

External code stays a package: `combine` (OpenCombine with our patches in `patches/`), `micro-ecc` (the upstream library, unmodified), and the rest of `packages/`.

A package of our own code is allowed only as a **thin wrapper**: a recipe with no url, whose `on_install` generates a project that includes one component and installs that component's targets, and that holds no sources and no build logic of its own. `emulator-guest` is a wrapper of this kind, and the addon's rules and plugins take it by name, as they take any package. `emulator`, `recompiler` and `firmware-tools` are the other kind: a package whose url is the component's own repository, pinned to a commit, which builds that repository as a root project. The layout check (`tools/layout.lua`) enforces it: a recipe with no url must be a wrapper, or be listed in `FROM_THE_USER` (it installs from a file the user names and checks that file's checksum) or in `UNCONVERTED`.

The rules behind this layout, and the check that enforces each, are in [placement rules](#placement-rules) below.

## Placement rules

No tool checks these rules; review holds a change to them.

- **Top-level folders.** Only the folders the repository already has are allowed at the top. A new one is a deliberate change, visible in review.
- **Recipes.** `packages/<letter>/<name>/` holds `xmake.lua`, `patches/` (`.patch` files only) and `port/` (build files only: `project.lua`, `config.h`, Lua files and `.exp` lists, no folders). `addons/<letter>/<name>/` holds `xmake.lua` only.
- **Scripts.** No tracked file ends in `.py`, and there is no shell script or `Makefile`. Apart from `xmakew`, a file that starts with `#!` is refused; a maintainer script under a `DEBIAN/` folder is exempt.
- **Tools and tests** are Lua, run as `xmake l -P . <script>` and `xmake test -P .`. A script that needs a system program calls it with `os.iorunv` or `os.execv`. No check reads this rule.
- **Addon modules.** Outside `toolchain/`, a file imports an addon module as `import("revenant.<module>")`. Code inside `toolchain/` imports its own modules by path.
- **Member helpers.** `toolchain/modules/revenant/member.lua`, imported as `revenant.member`, holds `root(folder, ...)`, `checkout(member_root, ...)` and `arguments(argv, flags)`. Each `frameworks/<Framework>/tools/lib/tree.lua` imports it as `shared`, keeps its own bindings (`root` or `member`, and `revenant`) and its member-specific functions, and delegates `arguments` to it. The helpers take the calling tool's folder as an argument, because a module under `toolchain/modules` cannot tell which member imported it. Every member uses these names, so they stay stable.

## Upstream builds

A package builds an upstream with what the upstream ships for its own build: its build system (meson, autotools, cmake), its scripts in any language (Python, shell, perl) and the helper tools it documents. The package runs them through xmake's package tools, with the interpreters they need. `packages/d/dav1d` is a meson build (`package.tools.meson`), and Swift's `.gyb` templates are expanded by Swift's own `utils/gyb.py`, which `toolchain/modules/revenant/apple/gyb.lua` runs with python3.

The placement rules above still hold for what this repository writes itself: its tools, tests, build logic and local overlays are Lua, with no shell script and no Python of its own. A script of an upstream is not ported to Lua. An upstream that needs Python, perl or a shell needs it on the build machine, as it needs its other build tools.
## What is not converted yet

- `webkit-engine` is the one recipe with no url that is not a thin wrapper of a component. Every other such recipe is one: `apple-compat`, the Swift backports, `swift-embedded` (its Swift module and Unicode tables are built by a target of `toolchain/src/swift-embedded`). The `webkit-engine` recipe in `packages/w/webkit-engine` builds the engine with CMake and reads `frameworks/WebKit/src/modules` and `src/compat` by path. It stays so until WebKit owns the engine build as a target and the recipe becomes a thin wrapper of it.
- `metal-toolchain` installs Apple's `metal` and `metallib` from the exported toolchain image that `REVENANT_METAL_TOOLCHAIN_DMG` names, a file the user supplies.
- `swift-runtime` is the one recipe that reaches into a component folder: it reads the Foundation overlays in `toolchain/src/swift-runtime/overlay` by a relative path. No other recipe does. The RealityFoundation, RealityKit, Spatial, CloudKit, WeatherKit, UniformTypeIdentifiers, CryptoKit and Network overlays are Swift targets of the Backports component, shared libraries built against the runtime with the runtime's own resource dir, and each has a thin wrapper package. The SceneKit apinotes merge the overlays need lives in `frameworks/Backports/tools/apinotes.lua`, and the Spatial `Float` twins are generated by the component's target from the Double sources.


The swift rule installs the `.swiftmodule` of a static or a shared Swift target into `lib/swift/iphoneos`, so a wrapper of a Swift target hands its module to a consumer.
