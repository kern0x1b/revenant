# Build, run and test SwiftUI

## Requirements

- macOS and the revenant checkout this folder is in, configured for iOS at its top (revenant's README, "One xmake
  project"): the module is the `SwiftUI` target, Combine is the package `combine`, and
  `swift-runtime`, `libcxx`, the iOS SDK and the tools are packages the project requires. The `frameworks/Backports`
  targets are the project's own. An app outside revenant takes the packages that `xmake package` writes for our targets; see
  [the architecture](../../explanation/architecture.md).
- To run the tests and rendered scenarios: revenant's emulator, which `xmake emulate -P .` drives once the project is
  configured with `--emulate=y`. `frameworks/SwiftUI/tools/emulate.lua` does that configure itself; use the emulator the way the
  repository's skill `emulator-session` says.
- To measure on hardware: an iPhone 4S or an iPad 2 on iOS 6.1.3, reached through the device plugin,
  `xmake device -P . <action>` (skill `device-session`).

Run output (logs, pictures, API dumps, the copy of Apple's framework) goes under `build/scratch/swiftui/`,
never into the tree; `toolchain:modules/revenant/workspace.lua` places it, and the SDK the tools read is the folder
that `REVENANT_GEN_SDK` names.

## Build

From the top of revenant:

```bash
xmake f -P . -p iphoneos -a armv7 -y
xmake build -P . SwiftUI SwiftUIDemo SwiftUISnapshots SwiftUITests
xmake test -P . SwiftUITypeChecks/*                 # the Table and TabContent builders accept and refuse what Apple's do
```

The build does not check the ledger (`docs/reference/swiftui/ledger.md`); the counts in it are kept by hand. The count of
invented names is read from the `invented.txt` that `frameworks/SwiftUI/tools/api_surface.lua` makes from the module the
build produces. Everything is compiled with availability checking **on**, against the same Swift runtime the app
carries.

## Usage

From the top of revenant, each a `xmake l -P . frameworks/SwiftUI/tools/<script>`:

```bash
emulate.lua tests                        # the engine tests, in the emulator
emulate.lua snapshots [--accept] [--only=NAME]   # rendered scenarios against frameworks/SwiftUI/tests/data/snapshots/
emulate.lua perf                         # in-app timings of deeply nested layouts
emulate.lua package                      # the platform and demo packages installed, the demo launched and checked to draw
api_surface.lua                          # the typed API diff against Apple's interface
api_surface.lua apple                    # Apple's 26.2 surface, which the invented-name gate reads
device.lua shots SCENARIO...             # scenarios rendered on the phone
```

`xmake emulate launch` starts the application the way SpringBoard does, so it reaches
`application:didFinishLaunchingWithOptions:`; the engine tests are a console binary and go through `xmake emulate run`.

The package path installs the platform package `org.revenant.backports` and the demo's package into an iPhone 4S on iOS
6.1.3, the way dpkg installs them, launches the demo through SpringBoard and checks that it started, drew a settled frame
and did not crash:

```bash
xmake l -P . frameworks/SwiftUI/tools/emulate.lua package
```

It reconfigures the project with the emulator and the demo component, and restores its options afterwards. It is a tool
rather than a test target: a launch started from inside a running test does not begin its boot, while the same launch from
the command line does. The first configure builds the emulator packages, and the boot takes minutes, so the tool is not part
of the CI checks.


