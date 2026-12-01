# 0025: Bazel builds for iOS 6 through a toolchain repository revenant writes

Status: accepted; supersedes the Bazel part, the acceptance test and issues 8 to 13 of
[0023](0023-sdk-and-toolchain-delivery.md), and the overlay driver clause of [0009](0009-app-under-test.md)

## Context

[0023](0023-sdk-and-toolchain-delivery.md) meant Bazel to take revenant's compilers as an Xcode toolchain through
`xcrun`, with a developer directory given as `--xcode_version=<dir>`, and no Bazel toolchain of revenant's own.

An application has since been built for armv7 iOS 6 with its own Bazel graph, by a driver outside this repository,
and installed and run on a phone. It did not go that way:

- Toolchains of its own need no Xcode at analysis, and Xcode's do: rules_swift's `system_sdk` extension
  calls `xcode-locator`, and its `configure_xcode` tags count only in the root module. A machine needs neither a
  selected Xcode nor a change to `xcode-select`.
- iOS 6 resources are not what Xcode's tools write: an asset catalog becomes loose PNG files, and Metal sources become
  what the Metal backport (`frameworks/Backports/src/air2es/`) runs. The host Xcode's `actool` and `metal` do neither.
- The driver registers a C toolchain built on rules_cc's `unix_cc_toolchain_config.bzl` and a rules_swift
  `swift_toolchain`, both calling the store's `clang`, `ld64` and `swiftc` for `armv7-apple-ios6.0`, with an
  `ios_armv7` platform. apple_support, rules_apple and rules_swift carry patches for armv7, for the iOS 6 resources,
  for the Swift runtime copy and for linking.

What the driver does that is not about the application belongs in revenant. Some of it works around a cause in
revenant instead of fixing it:

- the tools of its actions run through one machine-wide lock on the live checkout's `xmakew`;
- after Bazel, a script moves imports to the libraries iOS 6.1.3 exports them from, and signs and zips;
- Bazel is whatever version Homebrew's `bazelisk` fetches, and the machine's `~/.bazelrc` takes part in the build;
- two renderers for the asset catalog come from Homebrew, unpinned;
- the paths of the store are read from the environment and from the checkout's current `main`, not from a pin.

## Decision

### A toolchain repository

The xmake task `bazel-toolchain`, in `toolchain/plugins/bazel-toolchain/`, writes two things into a folder it is given,
which is outside the application's checkout and outside `.cache/sources/`:

- a Bazel repository with the `ios_armv7` platform and the C, Objective-C and Swift toolchains for
  `armv7-apple-ios6.0`. Its Starlark is in `toolchain/src/bazel/`, and holds no path: the task writes the paths of the
  store's `llvm`, `ld64`, `swift`, `swift-runtime`, `libcxx`, `backports` and `iphoneos-sdk` installs, and of the
  lowered SDK overlay, into one generated file of the repository. It is a repository, not a module of the Bazel
  registry, because it is made from the store of the machine that uses it and is not published, as in 0023. The
  task copies the Lua tools of the actions below into it, so an action reads no checkout of revenant;
- an rc file whose lines all belong to one configuration, `common:revenant`. It gives the repository with
  [`--inject_repository`](https://github.com/bazelbuild/bazel/blob/8.0.0/src/main/java/com/google/devtools/build/lib/bazel/repository/RepositoryOptions.java);
  its toolchains with `--extra_toolchains`, which Bazel tries before those the workspace registers; the patched rule
  sets and modules with `--override_module`, which wins over the workspace's own overrides; `--ios_multi_cpus=armv7`
  and apple_support's `ios_armv7_platform` flag naming the repository's platform, because rules_apple's transition
  derives `--platforms` from them and overwrites any `--platforms` given.

The C and Objective-C toolchain is a rule of revenant's on `cc_common.create_cc_toolchain_config_info`, not rules_cc's
`unix_cc_toolchain_config.bzl`: that file has no action config for an Objective-C compilation, and Bazel 9.2.0 refuses
an `objc_library` under it. The compiler and linker flags the addon gives are in that toolchain, not in the rc file, so
they reach the actions of this toolchain and no other.

The repository also holds the C++ toolchain of the execution platform, for the tools a rule set builds during a build,
such as rules_swift's worker. Exec tools are built by the host's own developer tools and SDK, resolved once when the
repository is written: the task finds `clang`, `libtool`, `strip` and the macOS SDK with `xcrun` and writes their
absolute paths. Bazel's own detection of a C++ and an Apple C++ toolchain is switched off with `--repo_env`. The actions
for `armv7-apple-ios6.0` use the store alone.

`--config=revenant` is the last argument of the command line. Options of the command line win over every rc file,
and a `--config` expands where it stands, so the configuration's values come after any the application passes.

The repository loads rules_cc, and rules_swift when the application uses it, by the names the application's root
module gives them, which the task reads with `bazel mod dump_repo_mapping ""`; it guesses no name and uses no
canonical one. A root module that does not name rules_cc as its own dependency is refused with that message. The Swift
toolchain is written only when the root module names rules_swift. An application without a `MODULE.bazel` is not
served.

The root module must name `platforms` too, and is refused without it. The `ios_armv7` platform takes its constraint
values from that module, and an injected repository sees no repository the root module does not name: with rules_cc
alone, Bazel 9.2.0 answers `@platforms` with an unknown repository.

The application's workspace is not edited and is not mirrored.

Bazel is the package `revenant@bazel`: the release binaries by version and sha256, no `bazelisk`. The version is the
one the application pins; a version the package does not list is added to it by an issue. Bazel is started with
`--nohome_rc`, `--nosystem_rc` and `--bazelrc=<the written rc file>` on its command line, where Bazel takes the first
two only, so no rc file of the machine takes part; the application's own workspace `.bazelrc` is read as the
application ships it. Its `--output_user_root` is a folder beside the application's checkout, not inside its
workspace, so its outputs and downloads go with the worktree. No `--disk_cache` is given. These startup options are
revenant's: a recipe's startup options that name an rc file or an output root are refused.

### Rule sets and modules

apple_support, rules_apple and rules_swift are packages: the commit the application pins, with revenant's patches,
unpacked outside the application's checkout, as in 0023. So is any other module of an application's graph that needs a
change for iOS 6, such as an older abseil-cpp (#75). A patch exists only where an upstream has no setting or hook for
what iOS 6 needs; each names that in its header. rules_rust is not patched until an application's graph compiles
Rust through it.

### Actions

The steps a rule set calls for iOS 6 are tools of the toolchain, named for what they do, never for an application:

- the copy of the Swift runtime and libc++ an image links into the bundle's `Frameworks/`;
- the asset catalog compiler for iOS 6: PDF through the host's CoreGraphics, SVG through a pinned package;
- the Metal compiler step whose output the Metal backport runs;
- the signature with the store's `ldid`, given to rules_apple in place of `codesign`.

There is no shell wrapper ([0003](0003-one-entry-point.md)): an action runs the store's xmake with
`lua <tool>` as its executable and arguments, the xmake installed for a build outside this checkout that 0003 names.
Bazel runs actions in parallel, so a tool takes no lock beyond its own output.

The output of `bazel build` is what is installed: nothing runs after Bazel. An import that binds to a library iOS
6.1.3 lacks is fixed where the binding comes from, the SDK the linker reads, not moved after the link. A validation
action of the link fails the build for an import that iOS 6.1.3 and the linked Backports do not resolve. It is the check
`xmake build` runs, over the linked image or, for an application, over its bundle as it is installed; an aspect the rc
file names adds it.

An xmake build and a Bazel build treat what it finds alike. A strong import nothing resolves fails the build, naming the
image and the symbols. A weak import which would be NULL on the phone is listed in a warning and does not fail it: the
code reaches it only behind a test for it. The weak imports of the Swift runtime which a linked Backports library
exports and which still stay NULL are issue 112.

The framework stubs of the Swift symbols (below) are the one change of the SDK's bindings. Of the other symbols of the
SDK's `.tbd` files which iOS 6.1.3 exports from another library than the SDK names, nearly all are private, so no stub
is written for them here: a strong import which binds to such a library fails the check. Moving the public ones is
issue 111.

The Starlark of the repository and of the patches is the Starlark revenant keeps: Bazel takes a toolchain only as
Starlark. It is an exception to [0005](0005-lua-only.md), which 0023 made for patches and this record widens to the
toolchain repository. The tools are Lua.

### Swift symbols the system frameworks also export

A framework of the SDK declares Swift symbols which on iOS 6 are in a library of the Swift runtime the application
carries, such as `Data` and the bridges of `String` in `Foundation.tbd`. ld64 takes a symbol from the first library of
its line which exports it, and an autolinked overlay stands after the frameworks the link names, so those symbols
bound to the system framework and the application did not start. Apple's `$ld$previous$` markers do not settle it: they
describe the libraries Apple shipped, so they move a symbol only from the release Apple's overlay carried it, iOS 7.0
or later, and name no symbol which only the overlay revenant builds has taken from the framework.

The addon therefore writes framework stubs beside its flat-class ones, from the exports of the installed
`swift-runtime`'s libraries and the SDK's `.tbd` files and from no list of names: a symbol a framework of the SDK and a
library of the runtime both export is moved to that library from the release the library is built for up to the
release at which a marker of Apple's moves it, or else up to iOS 12.2, from which iOS holds the Swift libraries. A
marker of Apple's keeps its effect from its release on. The stubs are written again when the runtime's libraries, the
SDK's `.tbd` files or the generator change. They reach every link through the target's flags, so an xmake target, a
Bazel one and the Swift SDK bundle take them alike, and the `swift` rule no longer names the runtime ahead of the
frameworks. `toolchain/modules/apple/overlay_stubs.lua` is the generator.

Naming every overlay ahead of the frameworks and dropping the unused ones with `-dead_strip_dylibs` was rejected:
revenant issue 58 found that option leaving libraries an application binds nothing of among its load commands.

### The application's source

The xmake task `app-source`, in `toolchain/plugins/app-source/`, fetches an application's repository at a tag and the
commit that tag must name into `.cache/sources/<name>/` of the worktree that builds it, which `.gitignore` covers;
Bazel's `--output_user_root` for it is `.cache/sources/<name>.out/`. A later tag moves that checkout; nothing keeps
the earlier one. The url, tag, commit and name are its arguments: none is in revenant. The issue that adds the task
adds these two folders to `AGENTS.md`.

`tools/layout.lua` refuses, in git, any file under `.cache/sources/`, a submodule, and a tracked file whose blob is
the blob of a file of a checkout `app-source` fetched (`.cache/sources/<name>/`, not `<name>.out/`), except empty
files and the licence texts in `LICENSES/`. The last check is how a source committed under another name is found,
which 0009 left to the owner; it sees the sources fetched on the machine where it runs.

### Device

The `device` task installs an `.ipa` on the phone and checks a launch: the process lives for a given time and the
phone records no crash report for it. After the check it removes the application and its data. How many launches an
application must pass is its recipe's.

### The application's recipe

The recipe of an application lives outside revenant: its url, tag and commit, its Bazel target, its Bazel startup
options and arguments, and any repository it generates for itself. What a build of it needs from Bazel's server, such
as a heap size (`--host_jvm_args`) or `--discard_analysis_cache`, is the recipe's, given on the command line: no rc
file of the machine carries it, and revenant's rc file holds only what targets iOS 6. The arguments are not
reassembled from the application's build script by hand, which would port an upstream's script: they are the line the
script prints before it calls Bazel, or else other output of the script itself. Where the recipe lives is the owner's
decision, taken when the mechanism is in place. It holds no patch of the application's source or of a module of its
graph, and nothing of revenant: what the application needs from revenant is an issue here.

### The acceptance test

A device suite, run with `--tests=device`, takes a recipe, fetches the source with `app-source` into a folder of
`workspace.fresh(name)`, writes the repository and the rc file with `bazel-toolchain`, and runs the pinned Bazel with
revenant's startup options, then the recipe's, on the recipe's target, with the recipe's arguments and
`--config=revenant` last. It installs the `.ipa`, checks its launches, removes it, and stops the Bazel server it
started with `bazel shutdown` under the same output root. It fails naming what is missing, so no application's name or
code enters the repository. Inside revenant the same steps run on a fixture workspace in `toolchain/tests/data/`,
without the device, and a fixture application with its device suite.

## Consequences

- No Xcode, `xcrun` or developer directory is meant to take part in the analysis of a Bazel build or in its actions for
  iOS, so 0023's `--xcode_version` and `xcode_config` patches are not made. The `xcode-toolchain` task of 0023 stays for
  `xcodebuild`.
- For rules_apple the rc file gives `--xcode_version_config` naming an empty `xcode_config`, with `--ios_sdk_version`
  of the store's SDK. Left to its default, Bazel configures the build for an Xcode of the machine, and for each action
  whose environment names an Xcode or an SDK version it runs `xcode-locator` and `xcrun` itself, which `aquery` does not
  list. apple_support is patched to name no SDK version in a build with no Xcode, so no action's environment holds
  `XCODE_VERSION_OVERRIDE`, `APPLE_SDK_VERSION_OVERRIDE` or `DEVELOPER_DIR`.
- The environment `Info.plist` rules_apple merges into a bundle depends on the SDK alone, so no action reads it from
  Xcode: the task writes it from the store's SDK when it writes the repository, and a patch of rules_apple lets a build
  give that file. It holds no `DTXcode`, `DTXcodeBuild` or `BuildMachineOSBuild`.
- The actions of rules_apple run `plutil`, `bash`, `zip`, `unzip` and `ditto`, which are macOS's and not Xcode's: they
  are taken from the host, by name from its `PATH` or by their paths in `/bin` and `/usr/bin`.
- A build with no `provisioning_profile` bundles no `embedded.mobileprovision`, which a jailbroken iOS 6 does not need.
  rules_apple signs with Xcode's `codesign` and an identity or a profile, and leaves a device bundle without a profile
  unsigned. A patch of it lets a build give the command instead, and the rc file gives revenant's, which signs with the
  store's `ldid`.
- rules_apple thins an imported dynamic framework and takes its bitcode out with `xcrun lipo` and `xcrun bitcode_strip`,
  from inside its processing tool, where `aquery` does not see them. A patch of it lets a build give both, and the rc
  file gives those of the `cctools-lipo` package. A second patch leaves the framework unsigned there when a build gives
  its own signer, which signs all of `Frameworks/` with the bundle.
- The check of the imports reads the libraries of iOS 6.1.3 from a firmware in revenant's cache folder, so a Bazel
  build needs them there. Without them the check fails; nothing is fetched by a build.
- rules_apple copies the Swift runtime into a bundle with Xcode's `swift-stdlib-tool`. A patch of it lets a build give
  the command instead, and the rc file gives revenant's: the store's xmake and a Lua tool, which copies from the
  `swift-runtime` and `libcxx` installs what the load commands of the application's executables name, and then of what
  it copied. The names under the phone's `/usr/lib/` and `/System/Library/`, the installed Backports among them, are not
  copied. Every image the toolchain links, with Swift or without, links the Backports and revenant's libc++, which alone
  exports emulated TLS; which Backports libraries is an option of the task. A link takes the same flags whatever its
  language, so the two libraries of `revenant@libcxx` are marked `MH_DEAD_STRIPPABLE_DYLIB`: an image records the one it
  binds a symbol of, and C and Objective-C which take nothing from them load neither.
- An exec action names the host's tools and macOS SDK by the paths the task wrote, which may lie inside an Xcode.app; it
  calls no `xcrun` and sets no developer directory. The repository is written again when the host's tools change.
- `--inject_repository` came with Bazel 8, so an application that pins an earlier Bazel is not served.
- Run with Bazel 9.3.3, the version the host tests pin (9.2.0 before), on the C and Objective-C fixture: an injected repository sees the repositories the root module
  names (`ModuleFileFunction.injectRepos` declares it through the root module's `use_repo_rule`); and with
  apple_support in the module graph and revenant's toolchain, `local_config_xcode` and `local_config_apple_cc` are not
  loaded, and the one apple_support extension that runs needs no Xcode. rules_apple is not part of that run.
- Read from Bazel's source, not yet run: that the macOS sandbox lets an action's xmake run. The issues below prove each
  part, and a part that fails gets a new decision.
- Every patch the out-of-repository driver applies to an application's source or to a module of its graph, and every
  flag it adds for iOS 6, marks a gap of revenant, and becomes an issue here before the acceptance can pass without it.
- The rule set and module patches follow the commits an application pins; a new pin is a new package version.
- When the acceptance passes, the out-of-repository driver is retired.

## Enforced by

Each suite arrives with its issue: the fixture workspace in `toolchain/tests/`, the device suite, and the
`repository/layout` check of fetched sources, which sees only the sources fetched on its machine.

## Not enforced

That a patch of a rule set names what it lacks. That an action tool takes no lock.

## Issues, in order

1. `revenant@bazel` installs Bazel by version and sha256 and runs it with no machine rc file
2. `bazel-toolchain` builds a C and Objective-C library for armv7 iOS 6 in a fixture workspace
3. `bazel-toolchain` builds a Swift library for armv7 iOS 6 in the fixture workspace
4. rules_apple builds an armv7 iOS 6 application from the unchanged fixture workspace
5. The application carries the Swift runtime and libc++ it links, and links the Backports installed on the phone
6. The asset catalog compiles for iOS 6 without the host Xcode and without unpinned tools
7. Metal sources compile to what the Metal backport runs
8. An import binds to a library iOS 6.1.3 has at the link, a validation action refuses one that does not resolve, and
   `ldid` signs the application inside the build
9. The `device` task installs an `.ipa` and checks its launch
10. `app-source` fetches an application at a tag and commit, and `tools/layout.lua` refuses its files in git
11. The acceptance suite builds an application with its own Bazel graph and launches it on iOS 6
12. The acceptance suite replaces the out-of-repository driver

All are `component:toolchain`; issue 10's layout check serves the repository. A missing backport that one of them
finds is its own `component:frameworks` issue. #74 (emulated TLS in explicit module builds) and #75 (abseil-cpp) came
out of the same driver and stand beside them.
