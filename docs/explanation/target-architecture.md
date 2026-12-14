# Target architecture

This document is the architecture revenant is rebuilt to. It replaces the model in [architecture](architecture.md),
which describes the tree as it is before the rebuild. Each section states the rule, what in the tree breaks it today,
and what replaces it. The rebuild is one pull request; the steps at the end are its order of work.

## The problem in one paragraph

Our own code is built as xmake packages. Thirty recipes under `packages/` have no url: each writes a nested xmake
project at install time, runs `xmake f`, `xmake build` and `xmake install` in it, and copies the result out
(`toolchain/modules/apple/wrapper.lua`, `package_recipes.lua`). A package with no url has no source hash, so its
buildhash does not change when our sources change. To make it change, every such recipe carries a digest of the
files it builds (`packages/*/port/digest.lua`, 30 files, written by `toolchain/tools/recipe_digests.lua` and
`toolchain/modules/digest.lua`) as a read-only `sources` or `recipe` config, and the toolchain's name carries a
`flags=<hash>`. Upstream packages depend on these (libcxx and swift-runtime on apple-compat), so nearly every commit
gives the whole dependency tree a new buildhash: a new install and a new build folder of llvm, libcxx and the Swift
runtime per revision, hours per check, tens of gigabytes in the shared store, and parallel builds that fight over the
same packages. Everything else that is not standard grew around this: an xmake fork with 26 patches built by `xmakew`
(addon pinning, package locks, build generations, hash tweaks, store records), a store of our own under
`~/.revenant/store`, generations, memos, analysis caches, tree clones, retention and cleaning tools, a lock check of
our own, and a pre-push runner.

## Rules of the target

1. **Stock tools as their authors ship them.** xmake is the released xmake (3.1.3 today, `set_xmakever`), installed
   the way the user installs xmake. There is no `xmakew`, no fork, no patch of xmake. Where xmake lacks something we
   need, the change goes upstream to xmake; the tree never carries it.
2. **Our code is targets.** Every piece of our code (the toolchain's sources, apple-compat, Backports with its
   Objective-C libraries and its Swift modules, SwiftUI, Combine's tests, the WebKit port's own code, React Native's
   own code, the emulator, the recompiler, the firmware tools, render-png, air2es, swift-embedded) is an ordinary
   target of the one project, and a target that uses another names it with `add_deps`. xmake tracks the files of a
   target itself; there is no digest, stamp or memo of ours anywhere.
3. **Packages are upstream code only.** A recipe under `packages/` has an url pinned by version and commit or
   checksum, and its upstream's own build system run as shipped. **A package never depends on our code**: no recipe
   reads a path of the checkout, and no recipe requires a recipe of our code. That is what keeps a commit to our code
   from rebuilding a package. A package is at its upstream's latest release (Swift at its latest release, WebKit at
   the latest commit that can be made to work); what upstream removed and iOS 6 needs is carried from upstream's git
   history onto that version, never kept by staying on an old one.
4. **A patch of upstream is deployment-target support, and nothing else.** A `git format-patch` file under a
   recipe's `patches/` is allowed in one case only: the upstream cannot build or run for armv7 and iOS 6 as a
   deployment target (a target triple, an architecture case, a minimum version check, a build option it lacks). Such
   a patch is general and could go upstream as support for that deployment target. A patch never implements an API
   that iOS 6 lacks: that is the Backports, which every image links. The criterion is the question "would this change
   still be needed if iOS 6 had every API the upstream calls?"; if not, it is a backport and not a patch. Upstream
   code that applications build from source (React Native and its community modules, the libraries they use) has no
   patches at all: its recipe is an url, a tag and its stock build, and whatever it lacks on iOS 6 is provided by the
   platform (Backports, the toolchain, the rules).
5. **The toolchain is part of the project inside the checkout, and an addon outside it.** Inside the checkout the
   root `xmake.lua` takes the toolchain, rules, modules and plugins from `toolchain/` with the stock interfaces:
   `includes`, `add_moduledirs`, `add_plugindirs`. Outside, an application takes the same folder as the stock xmake
   addon `revenant` at a release tag (`addons/r/revenant`), with no patch to how xmake installs or pins an addon.
6. **Applications take revenant at a release tag.** An application outside names this repository as a package
   repository and requires what it uses. The recipes of what we publish (the toolchain addon, the Backports, SwiftUI,
   the runtimes) fetch this repository at a tag with `add_urls` and `add_versions` and build it with
   `package.tools.xmake`, as any xmake-repo recipe builds an upstream that uses xmake. Inside the checkout these
   recipes are never used.
7. **Generated things are built, not committed, and are made by reading.** What is derived from the SDK, the
   firmware or our sources (the lowered overlay, the member lists, shadowed and re-exported classes, framework stubs)
   is the output of a build rule with its inputs declared, so xmake rebuilds it when they change. A rule reads its
   input through a parser of the format (clang's own AST and ExtractAPI output for headers, the Mach-O and `.tbd`
   readers for binaries), never by matching lines of text. No generated file is in git.
8. **Nothing of ours around xmake.** No lock, queue, cache layer, index, store, retention, cleaning step, generation,
   tree clone or scratch manager of our own. Concurrency is xmake's own package and project locks; disk is xmake's
   own store, cleaned with `xmake require --clean` and `xmake clean`; tests are `add_tests` run by `xmake test`;
   pins of the packages a build resolves are xmake's `xmake-requires.lock`. Growth is fixed at its cause.
9. **The mechanism names no application.** No path, name, code, test or document of the toolchain, the frameworks or
   the emulator names an application (Telegram, Classicgram or any other). What one application needs is an issue
   here, and the result is a general capability; the application's own surveys and recipes live in its own
   repository.
10. **Backports implement what iOS 6 lacks.** A missing API is implemented. An error, a constant, a no-op or a log is
   the answer only where the hardware is missing, and then it is the answer Apple's API gives on such hardware.
11. **Nothing is hard-coded.** Code holds no path, version, address, host, magic number or list of names. Each comes
   from where it is defined: the SDK (its headers, `.tbd` stubs and settings), a package (its install folder, its
   version, its exports), the xmake configuration (options, `xmake-requires.lock`) or the parse of a file (a Mach-O
   image, a shared cache, a header). There is no special case for one application, one device or one test: a
   behaviour that holds for one holds for all.

## The layers after the rebuild

```
  application (outside)       add_addons("revenant <tag>")  add_repositories("revenant <url> <tag>")
        |                     add_requires("backports", "swiftui", ...)
        v
  published recipes           packages/r/revenant-*: this repository at a tag, built by package.tools.xmake
        |
  one xmake project           xmake.lua -> includes(component/xmake.lua)
  (this checkout)             toolchain/   toolchain, rules, plugins, modules; its own tool targets
                              frameworks/  Backports, SwiftUI, Combine, WebKit, ReactNative: targets
                              emulator/ recompiler/ neon/: targets, host or device
        |  add_requires (upstream only)
        v
  package repository          packages/<l>/<name>: url + pin, patches/, upstream build as shipped
                              llvm, swift, ld64, ldid, iphoneos-sdk, libcxx, swift-runtime, boringssl, webkit, ...
                              iphoneos-dyld-cache, iphoneos-rootfs, iphoneos-kernelcache: Apple's firmware by url
```

## What changes, part by part

### xmake and the wrapper

Removed: `xmakew`, `packages/x/xmake` and its 26 patches, the store under `~/.revenant/store`, `REVENANT_CACHE`,
`REVENANT_STORE`, the links from `.cache` into the store, the lock check of `revenant@` entries, the scratch sweep,
`toolchain/tools/pin_repository.lua`, `toolchain/modules/generations.lua`. Every patch of the fork serves one of
three needs: pinning an addon taken from a folder (gone: inside the checkout the toolchain is included, not an
addon), sharing installs of our own packages between processes and generations (gone: our code is not a package),
and keying a buildhash by our recipes (gone: no digests). The commands are `xmake f`, `xmake build`, `xmake test`.
Packages install into xmake's own global folder, or wherever the user's `XMAKE_GLOBALDIR` points; the repository
does not choose it.

### Our code as targets

Removed: the 30 recipes with no url (`activitykit`, `air2es`, `appintents`, `apple-compat`, `authenticationservices`,
`backports`, `cloudkit`, `createml`, `cryptokit`, `emulator-guest`, `emulator`, `firmware-tools`, `iosurface`,
`musickit`, `network`, `realityfoundation`, `realitykit`, `render-png`, `spatial`, `storekit`, `swift-data`,
`swift-embedded`, `swiftui`, `tipkit`, `translation`, `uniformtypeidentifiers`, `weatherkit`, `webkit-engine`,
`widgetkit`, `metal-toolchain`), `wrapper.lua`, `package_recipes.lua`, `digest.lua`, every `port/digest.lua`,
`recipe_digests.lua`, the `sources` and `recipe` configs, and the `flags=` digest in the toolchain's name. Each
becomes the target it wraps, consumed with `add_deps`. A host tool the rules run (the emulator, firmware-tools,
render-png, air2es) is a target built for the host in the same project, and the rule that needs it depends on it.
`metal-toolchain`, which installs a file the user supplies, becomes a configuration option naming that file, read by
the rule that compiles Metal.

### Packages that depended on our code

- `libcxx` and `swift-runtime` stop depending on `apple-compat`. Each is built by its upstream's own build for the
  armv7 iOS 6 deployment target; a patch exists only where that build cannot target armv7 or iOS 6 (rule 4). A
  function of the system that the runtime calls and iOS 6 lacks is not a patch of the runtime: it is implemented
  in the Backports, and the image that links the runtime links the Backports library that defines it. Each
  definition exists once.
- `swift` and `swift-runtime` are at Swift's latest release. What a newer Swift removed that iOS 6 needs is carried
  from Swift's git history onto that release, as deployment-target support.
- The Foundation overlays in `toolchain/src/swift-runtime/overlay`, which the `swift-runtime` recipe reads by path,
  become a target built against the installed runtime.
- `webkit-engine`, which reads `frameworks/WebKit` by path, becomes the upstream `webkit` package at the latest
  commit that can be made to work. Its patches are deployment-target support only (the 32-bit armv7 build, the
  iOS 6 minimum, code upstream removed and carried back from its history); a system function WebKit calls and iOS 6
  lacks is in the Backports. The port's own code (the loader, the Settings pane) is targets of `frameworks/WebKit`
  that link it.
- No recipe sets a config read from a file of ours, and `add_requireconfs` gives no package a config that changes
  with our sources.

### Firmware and the SDK

Apple's firmware is three packages, `iphoneos-dyld-cache`, `iphoneos-rootfs` and `iphoneos-kernelcache`, by Apple's
url and sha256, read through `package:installdir()`. The firmware module stops keeping folders of its own and stops
cloning between checkouts (`heavy.lua`, `dyld_caches.lua`, `tools/dyld_caches.lua`, `tree_clone`).

### Generation by reading

`toolchain/modules/apple/lowered.lua` (3,499 lines) lowers the SDK's headers and lists members by scanning lines;
`BACKPORT_IMPL` is found by a line scan; the member and class lists are committed. In the target, the lowered
overlay and every list are outputs of build rules whose inputs are declared, so `xmake build` makes them and xmake
rebuilds them when an input changes. The headers are read through clang (`-extract-api` symbol graphs and
`-ast-dump=json`), which knows availability, declarations and macros as the compiler does; the result memos
(`sdk_fingerprint`, `input_digest`, `lowering_key`) and `memo.lua` go.

### Infrastructure of our own

Removed: `memo.lua`, `cache.lua`, `analysis_cache.lua`, `heavy.lua`, `retention.lua`, `store_retention.lua`,
`cleaning.lua`, the scratch helpers of `workspace.lua`, `toolchain/tools/cache_index`, `toolchain/tools/tree_clone`
and its root target, `tools/prepush.lua`, `tools/clean.lua`, `tools/analysis_cache.lua`, `tools/dyld_caches.lua`,
`tools/publish.lua`, and the device claim folders under `~/.revenant/devices` (a lock of our own). The checks a
component has are its `add_tests`; `xmake test` runs them, with groups for the ones that need a device, an emulator
image or firmware. Every remaining tool of `tools/` lives in the component it serves, or becomes a plugin when it is
a repository-wide command.

### Pins

Per-recipe version pins of host tools (`cmake 4.1.4` written into each recipe) are not used. The versions a build
resolves are in `xmake-requires.lock`, written and read by xmake with `package.requires_lock`; the monthly update of
every pin refreshes that file and the recipes' own `add_versions`.

### React Native

The environment inputs (`RN_INPUTS`, `RN_SRC`, `RN_DEPS_REPO`) and the tools that copy, isolate or rewrite module
sources (`tools/isolate.lua`, `tools/host_install.lua`, `tools/inputs.lua`) go. React Native and each community
module are packages: an url, an upstream tag and the module's stock build, with no patch, no rewrite, no copied or
skipped source and no list of what is built. Whatever React Native or a module lacks on iOS 6 is provided by the
platform: an API by the Backports, a build need by the toolchain and the rules. The framework's own code is
targets.

### Names of applications

Telegram-specific documents and tests (the surface surveys under `docs/explanation/backports/`, the TLS probes that
name an application's hosts) leave the tree. What they found stays as tests of the general capability.

## What stays

The `apple-ios` toolchain and its rules, the checks at link time against the device's own libraries, the `deb`,
`emulate`, `device`, `firmware`, `swift-sdk` and `bazel-toolchain` plugins, the emulator, the recompiler, the
frameworks' sources, and every upstream package with its patches. The delivery to SwiftPM and Bazel described in
[delivery](toolchain/delivery.md) is built on top of this and is the next direction after the rebuild.

## How the result is checked

- With stock xmake 3.1.3 and no `xmakew`, `xmake f -p iphoneos -a armv7 && xmake build` builds every component,
  and `xmake test` on the host is green.
- A commit that changes one source file of Backports rebuilds the objects of that target and its dependents only:
  `xmake require --list` shows the same buildhash for every package before and after, and no folder appears in the
  package store or its build cache.
- No recipe has a config whose value comes from a file of this repository; no recipe without an url exists; no file
  of the tree names `~/.revenant`.
- An application outside builds against a release tag with `add_addons` and `add_requires` alone.
- The lines of code on `main` before and after, by component.
- Three counters of the goals, each read from the tree and reported with every step:
  - React Native modules built from source with no change: the number of React Native and community module
    recipes, and the number of them with any patch (the target is zero);
  - Swift modules with no workaround: the number of Swift targets and packages that build and pass their tests with
    no skip list, no disabled availability check and no fixed answer, out of all of them;
  - the WebKit version: the commit the `webkit` package builds, and how far it is behind upstream's main.

## Order of work in the one pull request

1. This document.
2. Stock xmake: the toolchain included from `toolchain/`; `xmakew`, the fork and the store go.
3. Our code as targets: the 30 recipes, the wrapper and every digest go; host tools as host targets.
4. Packages depend on packages only: libcxx, swift-runtime and webkit without our code.
5. Firmware as packages; the firmware folders and clones go.
6. Infrastructure of our own goes; checks become `add_tests`; `AGENTS.md` and the docs say the new commands.
7. Generation by reading: the lowering and the lists as build rules over clang's output; generated files leave git.
8. Names of applications and React Native's environment inputs go.
9. A release tag and the published recipes; an outside project builds against it.
