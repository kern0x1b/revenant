# Commands

The xmake verbs the toolchain adds, their options and defaults, the verdicts and files of an emulated run, and the environment variables the toolchain reads. The verbs are plugins under `toolchain/plugins/`. Run them from a port's folder, with `xmake`; the revenant checkout itself is built with `./xmakew`.

## Build and package

| Command | What it does |
| --- | --- |
| `xmake` | Builds. Every binary is checked as it links. |
| `xmake deb` | Stages the package, strips, signs, and writes `build/<Package>_<Version>_<Architecture>.deb`. A target with several `apple.architectures` is built for each slice and the bundles are merged by the toolchain: the Mach-O binaries are merged into one fat file, and every file but a `.plist` has to be the same in every slice. |
| `xmake where PACKAGE` | Prints the folder a required package is installed in. |
| `xmake compile-commands [-o FILE] [TARGETS]` | Writes `compile_commands.json` for the named targets. |
| `xmake check [--staged \| --changed] [NAMES]` | Runs the project's checks. `--staged` and `--changed` limit them to the staged or changed files. |
| `xmake check --install-hook` | Makes the git pre-commit hook run the staged checks. |
| `xmake swift-sdk DIRECTORY` | Writes `DIRECTORY/revenant-ios.artifactbundle`, a Swift SDK for `armv7-apple-ios6.0`. |
| `xmake bazel-toolchain [--backports=NAMES] DIRECTORY WORKSPACE` | Writes into `DIRECTORY` a Bazel repository and `revenant.bazelrc`, with which the Bazel workspace `WORKSPACE` builds C, Objective-C and Swift for `armv7-apple-ios6.0`, and with `rules_apple` an application of them. |

## bazel-toolchain

The project it runs in needs `add_repositories` and `add_addons` for revenant, with a repository that holds `toolchain/`.
`WORKSPACE` has a `MODULE.bazel` whose root module names `rules_cc` and `platforms` with `bazel_dep`, under any
`repo_name`; the task refuses one without them. The Swift toolchain is written only when it names `rules_swift` too,
at the commit of the `rules-swift` package ([packages](packages.md)). `DIRECTORY` is outside `WORKSPACE`, which is not written to, and outside
`.cache/sources/`.

The task configures two projects in `DIRECTORY`, `bazel.project` and `project`, which installs the packages, and writes
`repository/`, with the `ios_armv7` platform, the C and Objective-C toolchain and, in `repository/swift/`, the Swift
toolchain, for a workspace that names `rules_apple` the Xcode configuration and the environment `Info.plist` in
`repository/apple/`, and `revenant.bazelrc`. The compilers, the archiver, `strip`, the SDK, the Swift runtime and the
lowered overlay are named by their paths in the package store and in `DIRECTORY`, so both have to stay in place; the
task is run again after either changes.

The tools a rule set builds during a build, such as rules_swift's worker, are built for the build machine by its own
developer tools and macOS SDK, resolved once when the repository is written: `repository/exec/` holds the absolute paths
of `clang`, `libtool`, `strip` and the SDK. The rc file switches off Bazel's detection of a C++ and an Apple C++
toolchain, and, for a workspace that has the Swift toolchain, gives the `rules-swift` package with `--override_module`. To read the names the root module gives its modules
it runs the `bazel` package in `WORKSPACE` with the output root `WORKSPACE.out`, and shuts that server down.

Every image the toolchain links, for Swift or not, names the C++ runtime of the `libcxx` package to the linker. Its two
libraries are marked `MH_DEAD_STRIPPABLE_DYLIB`, so an image loads by `@rpath` only the one it binds a symbol of: C and
Objective-C which take nothing from them neither. The link names `libc++` first, which re-exports `libc++abi`, so an
image which takes a symbol of `libc++abi`, as a thread-local variable does, loads `libc++`, and that loads `libc++abi`.
An image also links the
Backports libraries `--backports` names, comma separated, `FoundationBackports` without it: they are the config
`libraries` of `revenant@backports`, and an image loads them where the phone has them installed, under
`/usr/lib/revenant/org.revenant.backports/`.

When the root module names `rules_apple`, it has to name `apple_support` with `bazel_dep` too. The rc file then gives
both packages `apple-support` and `rules-apple` with `--override_module`, and:

- `--ios_multi_cpus=armv7` and apple_support's `ios_armv7_platform` flag naming the repository's platform, from which
  rules_apple's transition derives `--platforms`;
- `--xcode_version_config` naming a configuration with no Xcode, and `--ios_sdk_version` of the store's SDK. For an
  action whose environment names an Xcode or an SDK version, Bazel itself runs `xcode-locator` and `xcrun`, which
  `aquery` does not show;
- `environment_plist_ios` of rules_apple naming `repository/apple/environment.plist`, the versions of the store's SDK
  an `Info.plist` takes, with no `DTXcode`, `DTXcodeBuild` or `BuildMachineOSBuild`;
- `signing_command` of rules_apple naming `repository/apple:sign_bundle`, with which rules_apple runs the store's xmake
  on `repository/apple/tools/apple/sign_bundle.lua` where it would run Xcode's `codesign`. It signs with the store's
  `ldid`, as `xmake build` does: each library and framework of `Frameworks/`, then the bundle's executable, with the
  entitlements rules_apple gives it when there are any. There is no identity and no provisioning profile;
- `--aspects` naming `repository/apple:imports.bzl%bundled_imports`, which checks the imports of every `.app` a command
  builds (below);
- `swift_runtime_copy` of rules_apple naming `repository/apple:runtime_copy`, with which rules_apple runs the store's
  xmake on `repository/apple/tools/apple/runtime_copy.lua` where it would run Xcode's `swift-stdlib-tool`. The action
  reads the load commands of the application's executables, and of each library it copies, and copies into
  `Frameworks/` what they name by `@rpath` from the `libcxx` and `swift-runtime` installs. Names under `/usr/lib/` and
  `/System/Library/` are the phone's and are not copied; a name which is neither is an error;
- `slice_tools` of rules_apple naming `repository/apple:slice_tools`, the `lipo` and `bitcode_strip` of the
  `cctools-lipo` package, with which rules_apple thins an imported dynamic framework and takes its bitcode out where it
  would ask `xcrun` for Xcode's. Such a framework is not signed on its own: `sign_bundle` signs it with the bundle;
- `asset_catalog_command` of rules_apple naming `repository/apple:compile_asset_catalog`, with which rules_apple runs
  the store's xmake on `repository/apple/tools/apple/compile_asset_catalog.lua` where it would run Xcode's `actool`
  ([asset catalogs](#asset-catalogs));
- `png_command` of rules_apple naming `repository/apple:copy_png`, with which rules_apple runs the store's xmake on
  `repository/apple/tools/apple/copy_png.lua` where it would run Xcode's `pngcrush` for each plain PNG file of a bundle.
  The script copies the file unchanged and refuses a file which is no PNG. The copy needs no Xcode: iOS 6 reads a plain
  PNG file as it is, and the `-iphone` rewrite of pngcrush, which Xcode makes to compress a PNG file, is not needed for
  that;
- `metal_command` of rules_apple naming `repository/apple:compile_metal`, with which rules_apple runs the store's xmake
  on `repository/apple/tools/apple/compile_metal.lua` where it would run Xcode's `metal` and `metallib`
  ([Metal libraries](#metal-libraries)).

An `ios_application` then builds a signed `.ipa` with no Xcode. It needs no `provisioning_profile`, and without one
holds no `embedded.mobileprovision`. The actions of rules_apple run macOS's `plutil`, `bash`, `zip`, `unzip` and
`ditto` of the machine.

### Metal libraries

A Metal library of an application, the `default.metallib` of its `.metal` resources or an `apple_metal_library`, is
compiled and linked by Apple's `metal` and `metallib`, then translated by `air2es` into the folder
`<library>.metallib.es2/` of GLSL ES 1.00 beside it, which the Metal port loads. One action, `MetalCompile`, does all
three, with no `xcrun` and no Metal of an Xcode.

Apple's tools come from the package `revenant@metal-toolchain`, which downloads nothing: `REVENANT_METAL_TOOLCHAIN_DMG`
names the toolchain image exported from Xcode (`xcodebuild -downloadComponent MetalToolchain -exportPath FOLDER`), and
the package takes only the image of the checksum it pins. The task installs it and `air2es` only when the variable is
set. Without it the toolchain is written all the same, and a build which compiles Metal fails, naming the variable.

- The target is `air64-apple-ios12.0` for every application, whatever its `minimum_os_version`. No device runs the AIR:
  it is only what `air2es` reads, so the toolchain chooses its form. ios12.0 is the earliest target whose sampler records
  (MDSZ) `air2es` reads, the one its sampler table and its corpus were measured with; it refuses what ios6.0 and ios8.0
  write. `-target` and `-m...-version-min` in `copts` are refused.
- The compiler takes `-ffast-math`, as rules_apple gives it for the resources of a bundle, or the `copts` of an
  `apple_metal_library`. Its module cache and temporary files stay inside the action.
- A function which `air2es` refuses fails the build, which names each one and why: the port could not run it.
- An `apple_metal_library` names in `expected_refusals` the functions whose refusal its build expects, for an
  application which takes a path without Metal when a function is missing. The action prints each such refusal with the
  name and the reason of `air2es`, passes, and writes no file for the function in `<library>.metallib.es2/`. A refusal
  of a function outside the list fails it as above. So does a listed function which `air2es` translates, or which the
  library does not have, so the list cannot go stale. The default library of `.metal` resources has no list: an
  application which needs one makes it an `apple_metal_library` with `out = "default.metallib"` and gives that as the
  resource.

  ```starlark
  apple_metal_library(
      name = "shaders",
      srcs = ["Shaders.metal"],
      expected_refusals = ["mirroredFragment"],
  )
  ```

### Asset catalogs

iOS 6 has no compiled asset catalog, so the `.xcassets` folders of an application become loose files of its bundle and
keys of its `Info.plist`. PNG files are copied as they are. PDF pages and other bitmaps are drawn by the `render-png`
package through the host's CoreGraphics and ImageIO, SVG files by the `resvg` package, with no fonts of the machine; an
SVG file which resvg reports it cannot draw whole fails the build, `<text>` among them since there is no font to draw it
with. `NAME` below is the name of the set.

| In the catalog | In the bundle |
| --- | --- |
| an image set | `NAME[@2x][~iphone\|~ipad].png`, under the names of the groups which provide a namespace. A PDF or SVG file of no scale is drawn at 1x and 2x |
| the app icon set of `app_icons`, and those of alternate icons | `NAME<W>x<H>[@2x][~ipad].png`, named in `CFBundleIcons` and `CFBundleIcons~ipad`, with `UIPrerenderedIcon` for a pre-rendered one. A set of one 1024x1024 icon is drawn at 57 and 29 points for iPhone and 72, 50 and 29 for iPad |
| the launch image set of `launch_images` | `Default[-568h][@2x].png` and `Default-Portrait\|Landscape[@2x]~ipad.png` |
| a `.alticon` folder of `alternate_icons` | its PNG files, named in `CFBundleAlternateIcons` by their names without `@2x` and `~ipad` |

Left out, since no device of iOS 6 reads them: images at 3x, for other appearances, for Display P3 and of the idioms of
other platforms and the App Store; launch images for iOS 7 and later and for the screens of later iPhones, and sets
which are no icon or launch image of the application, each with a warning. Colour sets and data sets are not compiled
yet (revenant issue 119): each is left out with a warning which names it.

Refused, with the name of the file or set: an image with cap insets or alignment insets, which are not compiled yet
(revenant issue 120), or with another choice a file name cannot say; every other kind of set; two images which become
one file; an icon whose pixels are not those of its size; and a PDF or SVG file of another shape than the size it is
drawn at.

### The check of the imports

Every build with `--config=revenant` checks what it links against iOS 6.1.3, with the check `xmake build` runs
(`toolchain/modules/apple/dyld.lua`). It is a validation action, `CheckImports`, which an aspect the rc file names adds
to the targets the command builds: for a `cc_binary`, `cc_shared_library`, `cc_test`, `swift_binary` or `swift_test` the
linked image, with the libraries of its runfiles and what the C++ and Swift runtimes it links would put beside it; for
an `ios_application` every image of its bundle, and the installed Backports. A non-weak import nothing of those exports
fails the build, which names the image and the symbols. A weak import which is NULL there is listed in a warning and
does not fail it, as in `xmake build`. An application is not checked again for the targets inside it.
`--norun_validations` builds without the check.

The libraries of iOS 6.1.3 are `dyld/6.1.3/dyld_shared_cache_armv7` of revenant's cache folder, which
`xmake firmware --arch=armv7 fetch 6.1.3` makes. The task warns when it is not there, and the check then fails naming
the file and the command.

Bazel is the `bazel` package ([packages](packages.md)), started with no rc file of the machine, and `--config=revenant`
is the last argument:

    bazel --nohome_rc --nosystem_rc --bazelrc=DIRECTORY/revenant.bazelrc --output_user_root=WORKSPACE.out build TARGET --config=revenant

The workspace's own `.bazelrc` still takes part. No action calls `xcrun` or sets a developer directory, and the actions
which compile and link for `armv7-apple-ios6.0` use the package store alone. A `.stripped` target of `cc_binary` is
stripped by the `cctools-strip` package, which signs nothing. What they do not do:

- put beside a `cc_binary` the Swift runtime and libc++ it links by `@rpath`: that is done for a bundle;
- turn Swift's C++ interoperability on, which the addon's `swift` rule does for an xmake target;
- build the Clang modules a Swift target imports explicitly: rules_swift's default, implicit modules, is what is built
  (revenant issue 97);
- strip object files: `strip` takes linked images only.

## swift-sdk

The project it runs in needs `add_repositories` and `add_addons` for revenant, with a repository that holds `toolchain/`.
The task writes `DIRECTORY/revenant-ios.project`, configures it for iphoneos armv7, which installs the packages, and
writes the bundle with the flags the addon gives that project. The bundle links the compilers and the linker of the
package store, names the SDK in the store and the lowered overlay and the framework stubs in
`DIRECTORY/revenant-ios.project`, so the store and that folder have to stay in place. It holds a copy of revenant's NEON
headers, which it adds through `includeSearchPaths`: they come as `-I`, not `-isystem`, and Swift sees them too. It is
made for this machine's copy of Apple's SDK and is not for publishing.

A package is built with the swift.org toolchain of the version of revenant's compiler as the host:

    swift sdk install DIRECTORY/revenant-ios.artifactbundle
    swift build --swift-sdk revenant-ios --build-system native

The bundle sets the deployment target 6.0, whatever the manifest declares, and no availability floor. It links the
backport packages that the project running `xmake swift-sdk` requires with `add_requires`, with the flags the addon
gives an xmake target for them. It finds them by the package's name, under any alias, and stops when the project
requires one of them twice. The program names those libraries by their install names under
`/usr/lib/revenant/<package>/`, so the phone must have the packages installed; nothing copies them beside the program.

The program links the Swift runtime, libc++ and libc++abi as shared libraries by `@rpath`, and a debug build
`libswiftSwiftOnoneSupport.dylib` too. The toolset names the runtime with explicit `-l`, after the Backports and ahead
of the system frameworks, because `Foundation.tbd` of a current SDK declares the overlay's Swift symbols and iOS 6 has
none of them. It names every runtime library, as a copy marked `MH_DEAD_STRIPPABLE_DYLIB`, which `ld` records only when
the program takes a symbol from it; the copies, `liblinkonly_*.dylib` in the bundle's `link-only/`, are for linking
only and never go into the product. The program's `LC_RPATH` entries are `/usr/lib/swift`, SwiftPM's `@loader_path` and
the bundle's `@loader_path/`. Of the last two, the dyld of iOS 6 expands only the form with the slash, to the folder of
the program. The build does not put the libraries there: whoever packages the product does, as `swift_sdk_test` does
([the toolchain's tests](tests.md)).

## device

`xmake device [-d NAME] [-s SECONDS] [--holder=NAME] [--minutes=N] [--keep] ACTION [ARGUMENTS]`

| Action | What it does |
| --- | --- |
| `install` | Builds and packages as `xmake deb` does, then installs the packages on the phone with `dpkg -i`. Refuses an application over one with another bundle identifier. |
| `uninstall [--keep]` | Removes the packages named. `--keep` leaves the shared runtime packages no program needs any more. |
| `log [TEXT]` | Reads the phone's log for `-s` seconds (default 15), filtered by `TEXT`. |
| `run COMMAND` | Runs a command on the phone for `-s` seconds. |
| `where` | Prints the phone the bound `device.env` names. |
| `list` | Lists the attached devices, with their UDID, product, iOS release, tunnel and lease. |
| `claim`, `release` | Holds the device for `--holder` for `--minutes` (default 30), so every other holder's command is refused until the release or the expiry. The claims are kept in `~/.revenant/devices` (`REVENANT_DEVICE_LEASES`), the same for every checkout, worktree and private cache. |

`-d NAME` picks `device.NAME.env`. The phone is named in that file by `DEVICE_HOST`, `DEVICE_PORT`, `DEVICE_UDID` and `DEVICE_PASSWORD`.

## emulate

`xmake emulate [-d DEVICE] [-r RELEASE] [-s SECONDS] [-t SECONDS] [-n NETWORK] [--scale N] [-k] [--prune-hours N] ACTION [ARGUMENTS]`

| Option | Default | Meaning |
| --- | --- | --- |
| `-d`, `--device` | the first device of the configured architecture the emulator has a profile for, and that runs the release | the device to emulate, for example `iPhone3,1` |
| `-r`, `--release` | `apple_minimum` | the release; the earliest firmware not older than it is emulated |
| `-s`, `--seconds` | 60 | how long a run may take to start; with `launch`, how long SpringBoard may take to accept the launch, and with `until-exit`, how long the application may run |
| `-t`, `--timeout` | 900 | the wall-clock limit of a whole boot; after it the emulator is told to quit, then killed |
| `-n`, `--network` | the target's `emulate.network`, else `isolated` | `isolated`, `loopback` or `host` |
| `--scale` | 10 | host seconds per guest second; see [the scale](../../explanation/toolchain/design.md#the-guest-clock) |
| `-k`, `--keep` | off | keeps the root filesystem a run booted, beside its log |
| `-a`, `--all` | off | with `clean`: every port's images and every golden image |
| `--prune-hours` | 24 | how long an unused image may sit before the next `xmake emulate` removes it |

| Action | What it does |
| --- | --- |
| `install` | Puts the packages of the port, and the Backports targets if it is used, into the image of the emulated device, and runs their maintainer scripts against it. |
| `run COMMAND` | Starts `COMMAND` in a fresh clone of the image and reports a verdict. |
| `launch BUNDLE-ID [STEP ...]` | Installs, registers the application with SpringBoard, has SpringBoard launch it, and keeps its output and a snapshot. Steps follow the identifier: `tap X Y`, `drag X1 Y1 X2 Y2` (in points), `home`, `until-exit`. |
| `debug COMMAND` | Starts `COMMAND` as the guest's first process under the emulator's debugger, and prints where it stopped. |
| `log [TEXT]` | Prints what the last run wrote, filtered by `TEXT`. |
| `shot [FILE]` | Copies the last frame. |
| `clean` | Removes this port's images, or every image and golden image with `-a`. |

`until-exit` holds the guest until the application has ended, so an application that produces a result over time is given the time to produce it. The verdict then says in `held` whether the application's own end (`exited`) or the run's budget (`deadline`) came first. An application that ends with status 0 is a success, whether it ends during the steps or before them. Any other end makes the command exit with the application's status, or with 128 plus the signal that ended it.

### Verdicts

`xmake emulate run` ends with one of:

- `pass`
- `fail(exit N)`
- `timeout`
- `crash(signal N)`: the program counter and the last frame are printed too.
- `boot-blocked(...)`: the boot stopped before the command ran, and the verdict names where: the emulator, a process that keeps crashing, SpringBoard, or the data migration.

The verdict also carries `guest_seconds` (the guest's own clock, measured by the runner), `host_seconds` (the wall-clock length of the boot), and `daemons` (how many of the firmware's LaunchDaemons registered their services, and how long that took).

### Files of a run

Each run keeps its files in the image's `run` folder:

| File | Holds |
| --- | --- |
| `verdict` | the verdict above |
| `results` | the guest's own results, written under `/private/var/revenant` |
| `emulator.log` | the emulator's log |
| `frame.png` | the last frame |
| `debug.json` | with `debug`: the registers and the images the guest had loaded |
| `app-0.png`, `app.stdout`, `app.stderr` | with `launch`: the snapshot after the screen settled, and the application's output |

A boot that never ran the command, whose reports show a daemon was killed, is explained from the CrashReporter reports the guest wrote, which are copied beside the verdict.

## firmware

`xmake firmware [-a ARCH] [-d DEVICE] [-o OUTPUT] [-l LIBRARY] ACTION [RELEASE]`

| Action | What it does |
| --- | --- |
| `fetch RELEASE` | Fetches the system libraries of the release for the import check: the shared cache, or the library folder before iOS 3.1. |
| `rootfs RELEASE` | With `-d`: unpacks the whole root filesystem of the device's earliest firmware not older than the release, into `.cache/firmware/rootfs/<device>/<version>_<build>/`. From iOS 16 the SystemOS cryptex is included. |
| `classes RELEASE` | Writes the release's Objective-C inventory as JSON beside its cache, with `-o` to choose the path. |
| `extract RELEASE` | With `-l`: takes one library out of the shared cache as a Mach-O of its own, to be read, not run. |
| `kernelcache RELEASE` | With `-d`: decodes the kernelcache of the device's earliest firmware not older than the release into `.cache/firmware/kernelcache/<device>/<version>_<build>/kernel.macho`, beside the kernelcache it came from (see below). |
| `list` | Lists what is held. |

`-a` is one of `armv6`, `armv7`, `armv7s`, `arm64` and `arm64e`; the default is the configured architecture. Firmware and caches are downloaded from Apple's servers and from the catalogue kept in `.cache/firmware/catalog.json`. Only the system image is downloaded.

Only this command downloads them: a build whose imports need a release's libraries stops with the command, and does not fetch them itself. A member of the firmware archive is streamed to disk in pieces of 64 MB, never held whole in memory. A member that does not inflate is downloaded once more, and then the command stops naming the file, the step (inflate) and gzip's cause.

### kernelcache

The firmware archive holds one `kernelcache.release.*` member. An existing `kernel.macho` is returned as it is, and a `kernelcache.release.*` already held beside it is decoded without a download. Otherwise the member is read out of the archive by its range, and decoded in four steps, each checked before the next:

1. The IMG3 container. Its header is 20 bytes: `3gmI`, the total size, the data size and an identifier, all little-endian. Elements follow it. An element is a four-byte tag stored reversed, a total size and a data size, then the payload. The total size counts the 12-byte element header and the padding that rounds the payload up to 16 bytes. The `ATAD` element (DATA) is the one decoded.
2. The DATA payload is decrypted with AES-CBC by the system `openssl`, with the key and IV that the Keys page of the Apple Wiki publishes for the build's kernelcache. The page is found by its build and device, and must name that kernelcache file. A 128-bit key is 32 hex digits and a 256-bit key is 64.
3. The decrypted bytes must be a `complzss` container. Its header is 24 bytes: the magic `complzss`, then the Adler-32 of the plain bytes, the plain size, the packed size and the version, which is 1, all big-endian. Zero padding follows, and the packed stream ends at the end of the file. The stream is LZSS with a 4096-byte window, first written at offset 4078 and filled with spaces. Flag bytes are read least significant bit first: a set bit is a literal byte, a clear bit is a two-byte match whose low twelve bits are the window offset and whose high nibble plus three is the length. The plain size and the Adler-32 must match the header.
4. The plain bytes must be a Mach-O file. They are written to `kernel.macho` only then; a failure at any step removes the partial output.

The catalogue lookup, the archive range reads and the Keys page need the network. The decryption, the decompression and the Mach-O check do not, and `./xmakew test -P . 'toolchain_light/kernelcache_test'` runs them on constructed containers, including a refusal for a wrong key.

## clean

`./xmakew l -P . tools/clean.lua [--all | --scratch] [--dry-run]` frees disk. It is not a plugin; the code is
`tools/clean.lua`, `toolchain/modules/cleaning.lua` and `toolchain/modules/retention.lua`. `--dry-run` lists what each
level would remove and what it keeps, and removes nothing. It is the only form to run while work is going on.

Every level asks one question of a folder it may remove, `busy` in `retention.lua`, and keeps the folder when the answer
is yes, printing `kept <folder>: <reason>`:

- a process has a file of it open (a working directory and a lock a process holds are open files);
- a process names it in its command line;
- something in it was written lately: in the last seven days for a scratch folder of `--scratch`, in the last hour in
  the `build/`, `.xmake/` and scratch folder that the other levels remove.

A worktree is in use when it is itself, or the scratch folder named after it is, by that test. Then its `build/`,
`.xmake/` and scratch folder all stay. What is open in a worktree nested in a checkout, or in the cache root inside it,
belongs to that one, not to the checkout. The run that started the command and its parents do not count. When `lsof` or
`pgrep` cannot list what runs, nothing is removed, and the command exits with status 1 and prints why: the tool that
failed (`lsof` or `pgrep`) and its error. That holds at every level, with `--dry-run` too, and for the store sweep and
the `--scratch` sweep that run before it; the daily sweep that `./xmakew` runs says that it did not finish.

| Level | Removes | Keeps |
| --- | --- | --- |
| default | the `build/` and `.xmake/` folders of the checkout and of every worktree, and every folder of `.cache/scratch/` | what is in use, as above; the xmake binaries, the package store and the rest of the cache root |
| `--all` | the same, the links of the cache root to the shared xmake, and the rest of the cache root | what is in use, as above (also a folder of the cache root a process has open, such as a firmware folder being used), and the package store, which `--all` refuses to run beside |
| `--scratch` | the scratch folders no live worktree is named after, that nothing wrote in for seven days and no process uses; and the firmware the kept releases do not need | what is in use, as above; every scratch folder named after a live worktree; every build output |

`--scratch` is also the daily sweep that `./xmakew` runs before a command. The store has its own rules, in
[store](store.md).

## Environment

| Variable | Read by | Meaning |
| --- | --- | --- |
| `REVENANT_CACHE` | `toolchain/modules/cache.lua`, and `./xmakew` for the xmake folders | the one folder of everything revenant keeps outside its sources, default `.cache` of the main checkout; see `docs/guides/machine.md` |
| `REVENANT_CCACHE` | `toolchain/modules/apple/ccache.lua` | `off` compiles the Backports libraries without ccache, the compile cache of the Backports build; any other value, or none, uses ccache when it is installed |
| `REVENANT_RELEASE` | the import check | pins the release, so weak imports the release lacks are refused |
| `REVENANT_DEVICE` | `xmake device` | the `device.NAME.env` of the whole shell |
| `REVENANT_DEVICE_HOLDER` | `xmake device` | the holder the whole shell claims as |
| `REVENANT_DEVICE_LEASES` | `xmake device`, `toolchain/modules/device.lua` | the folder with the claims of the phones, default `~/.revenant/devices`; it does not depend on `REVENANT_CACHE`, so sessions with private caches see each other's claims |
| `REVENANT_SWIFT_MODULES` | the `swift` rule | folders of the Swift modules a package installs, set by the package with `package:setenv` |
| `REVENANT_ASSETS_EXTRACT_CACHE` | `tools/assets_extract` | where the tool builds itself |
| `LLVM_PREFIX` | the `ld64` package | the prefix of the `llvm` package, from which `llvm-config` finds `libLTO` |
| `XMAKE_GLOBALDIR` | `./xmakew` | the package store, set by `./xmakew` to `xmake-global` in the cache |
