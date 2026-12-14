# Build and test the port

## Requirements

**Device:** a jailbroken armv7 device on iOS 6.1.3, with MobileSubstrate or CydiaSubstrate
and OpenSSH. The port's TLS layer is installed on the device with the root package (see
[network.md](../../explanation/webkit/network.md)).

**Build host (macOS):** the Command Line Tools. The **iPhoneOS SDK** is the toolchain's
`iphoneos-sdk` package: iOS 26.2 by default, or iOS 16.4 from [theos/sdks](https://github.com/theos/sdks)
when the `apple_sdk` option is `16.4`. Each archive is checked against its sha256 in
`packages/i/iphoneos-sdk/xmake.lua`. Xcode and Theos are not needed.
revenant's `xmake` fetches `cmake`, `ninja`, `ldid` and the linker as packages.

Everything targets **armv7 with a 6.0 deployment target**. Current clang compiles C++23 for
the device, and the parts of C++23 that iOS 6 lacks come from the `libcxx` package.

The engine build runs WebKit's own Python and Perl generators as WebKit ships them. The
engine takes the `python3` on the PATH and passes it to CMake as `Python_EXECUTABLE`, and
configure fails when there is none.

## Commands

```sh
xmake f -P . -p iphoneos -a armv7
xmake -P .                                                # the engine packages, the tweaks and the Settings bundle
xmake deb -P .                                            # the root package: compat, TLS and Settings
xmake f -P frameworks/WebKit/src/platform/safari -p iphoneos -a armv7
xmake deb -P frameworks/WebKit/src/platform/safari        # the loader package: the loader and the engine
xmake device install -P .                                 # the root package, installed on the phone
xmake device install -P frameworks/WebKit/src/platform/safari   # the loader package, after the root one
```

The loader and the engine are the second package, `space.kern0x1b.rev-safari`. Its target
is `RevSafari`, in its own project `frameworks/WebKit/src/platform/safari/xmake.lua`. The
package takes the control file in `frameworks/WebKit/src/packaging/safari/control`, and
installs the engine package's `stage/` tree beside `RevSafari.dylib` and its MobileSubstrate
filter. It depends on `space.kern0x1b.rev`, which the root project builds with
`rev-safari-compat.dylib`, `rev-TLS.dylib` and `RevPrefs.bundle`. The two versions are kept
equal by hand, in `frameworks/WebKit/xmake.lua` and in the loader's `xmake.lua`. Install the
root package first.

Two settings on the `rev-safari-compat` target are fixed. The compat dylib is built with
`-U_FORTIFY_SOURCE -D_FORTIFY_SOURCE=0` and with `-nostdlib++`, because the `__*_chk`
symbols are not in this release and the engine carries its own C++ runtime.

## 1. The engine source

The engine is upstream WebKit at one commit of `main` with this port as an ordered series of
commits on branch `patched/2026.09.14` of `revenant-ios/WebKit`. The `webkit` package in `packages/w/webkit/xmake.lua`
pins that branch's head commit and fetches, from the fork at that commit, the folders the build reads. Nothing of the
engine is vendored.

Changing the engine means changing a commit on the branch, and the recipe's pin with it. Moving the base
to a newer upstream commit is described in [maintaining.md](maintaining.md).

## 2. The libraries iOS 6 cannot supply

Each is an xmake package in `packages/`, built for armv7 and iOS 6 by its recipe:

| Package | Version |
| --- | --- |
| `libcxx` | 21.1.6 |
| `icu` | 78.3 |
| `openssl` | 4.0.2 |
| `libpsl` | 0.23.3 |
| `libwebp` | 1.6.0 |
| `libxml2` | 2.15.4 |
| `libxslt` | 1.1.45 |
| `woff2` | 2026.06.29 |
| `brotli` | 1.2.0 |
| `wasm3` | 0.9.1-beta.1 |

ICU is built with its data trimmed to the languages listed in `toolchain/modules/revenant/icu_data.lua`, which the
install step of `packages/i/icu/xmake.lua` runs.

`libios6compat.a` holds the port's own compatibility code from `frameworks/WebKit/src/compat/`,
built by the engine package before the engine itself. The shims are listed in
[compatibility.md](../../reference/webkit/compatibility.md). The engine links OpenSSL and libpsl
from their packages.

`frameworks/WebKit/tools/check_cacert.lua` builds nothing. It verifies the trust store that the
standalone application carries against the hash this project reviewed. The check is `xmake check -P . webkit-cacert`.

## 3. The engine

`packages/w/webkit-engine/xmake.lua` is the `webkit-engine` package. `frameworks/WebKit/src/modules/engine.lua`
holds the CMake options and tuning flags of each variant, and the steps, in the order that
fails cheapest first:

1. `frameworks/WebKit/src/modules/carry.lua`: the patched tree still holds what this port
   needs, as listed in `frameworks/WebKit/tests/data/carry-manifest.txt`.
2. `libios6compat.a`, then the engine through CMake and Ninja. Configure checks that it took
   every path it was given and the project include.
3. WebKitLegacy exports exactly the symbols its export list names.
4. No compat stub shadows a definition WebKit has.
5. `frameworks/WebKit/src/modules/symbols.lua`: the symbol surface matches
   `frameworks/WebKit/tests/data/carry-symbols.txt`.
6. `frameworks/WebKit/src/modules/stage.lua`: the frameworks are laid out as the iOS 6 system
   frameworks they replace, beside the C++ runtime, as the device filesystem tree in the
   package's `stage/`. Their plists are binary and checked. A `batteries/` folder holds `jsc`
   for the tests.

The tweaks and the Settings bundle are xmake targets in `frameworks/WebKit/xmake.lua`, built
with the toolchain's `tweak` rule, which checks every binary as it links. The CMake settings
are explained in [engine-configuration.md](../../explanation/webkit/engine-configuration.md).

A change to the recipe, the `webkit` recipe it builds from, the modules, `src/compat/` or `carry-symbols.txt` does not change
the package's identity, which is its pin and its configs; the engine is built again only when those change, so rebuild it after such a change.

Rules of this build:

- **The unprefixed engine is the default.** When a process loads the frameworks through
  `DYLD_FRAMEWORK_PATH`, the system engine is never loaded. UIKit then needs the classes under
  their real names, for example `_OBJC_CLASS_$_WebView`. The package's `variant=prefixed`
  config builds the prefixed engine for the standalone application (see
  [architecture.md](../../explanation/webkit/architecture.md#class-prefix-for-builds-that-share-a-process-with-the-system-engine)).
- **The package arranges the build as the system frameworks a process expects**, in
  `stage/private/var/revenant/lib/rev-fw`, not in an application bundle. `WebKitLegacy` becomes
  `WebKit.framework`, and every framework takes the install name of the iOS 6 framework it
  replaces. `JavaScriptCore` is a private framework on this release. The C++ runtime is named
  `librev-c++`, and nothing depends on `@rpath`.
- **No compatibility stub may define a symbol that WebKit itself defines.** A stub that
  shadows a real definition links, and then fails at runtime. The build checks for this each
  time it stages the engine.
- **Every import has to exist on the phone.** The SDK is newer than the system, so a call can
  link against a function that iOS 6 does not have. The import is bound lazily, so the process
  dies only when the call is made. The toolchain's rules compare every non-weak import with the
  shared cache of the phone's firmware, from its `iphoneos-firmware` package.
- **A change to a WebCore header needs a full engine build.** A partial build leaves WebKit and
  WebKitLegacy compiled against the old class layout. The result loads and then misbehaves. The
  package builds the engine whole every time its identity changes.

The prefixed variant has three folders:

- `deb/` holds the frameworks that the `org.revenant.webkit-engine` package is built from. When the package
  is written, their install names are rewritten to `/private/var/revenant/lib/webkit-engine/`, where it
  installs them. The WKWebView backport loads them at runtime.
- `bundle/` holds the same frameworks as an application's `Frameworks` folder, with install names
  `@executable_path/Frameworks/<F>.framework/<F>`. A standalone application that carries its own
  engine embeds this folder.
- `frameworks/` holds the framework directories that a link step names with `-F`.

`carried=jsc` builds JavaScriptCore alone, and the bundle and `frameworks/` then hold that one
framework.

An application that embeds `bundle/` must not also load the `deb/` engine in the same process,
because both register the same `Rev*` classes.

### Consuming JavaScriptCore from an application

A React Native host takes the prefixed engine as its own package, configured `carried=jsc`, and
links JavaScriptCore from it. The application's `xmake.lua`, with the Revenant addon loaded as
the SwiftUI generator loads it, contains:

```lua
add_requires("revenant@webkit-engine", {alias = "webkit-engine-prefixed", configs = {variant = "prefixed", carried = "jsc"}})
add_requires("revenant@libcxx", {alias = "libcxx"})

target("App")
    add_rules("revenant::app")
    add_packages("webkit-engine-prefixed", "libcxx")
    add_frameworks("JavaScriptCore")
    add_ldflags("-Wl,-rpath,@executable_path/Frameworks", {force = true})
    on_load(function (target)
        local engine = target:pkg("webkit-engine-prefixed"):installdir()
        target:add("frameworkdirs", path.join(engine, "frameworks"))
        target:add("values", "app.resources", path.relative(path.join(engine, "bundle"), target:scriptdir()))
    end)
    after_build(function (target)
        -- The link records the build's own install name, the system's: the binary must name the copy in Frameworks.
        os.vrunv("xcrun", {"install_name_tool", "-change", "/System/Library/Frameworks/JavaScriptCore.framework/JavaScriptCore",
                           "@executable_path/Frameworks/JavaScriptCore.framework/JavaScriptCore", target:targetfile()})
    end)
```

The link takes JavaScriptCore from `frameworks/`, whose framework is the build's own and so records
the system's install name. The `after_build` step names the copy in the application's `Frameworks`
folder, which `bundle/` supplies, and the rpath lets dyld find it there.

The `on_test` of the prefixed variant checks the package: each framework is in the bundle and
linkable, its JavaScriptCore exports the JSC C API, it imports no `xpc_*` symbol, and JavaScriptCore
is installed as `@executable_path/Frameworks/JavaScriptCore.framework/JavaScriptCore`. The test runs
when the package is installed. The application-bundle form of the snippet above is not yet checked.

`RevWebViewHost` takes the whole engine, with `carried` at its default `all`.

## 4. Onto the device

Copy `frameworks/WebKit/tests/data/device.env.example` to `device.env` at the top of the revenant
checkout, and fill in `DEVICE_HOST` and `DEVICE_PORT`. `device.env` is not in the repository; `device.env.example`
is. The password is not in the repository either.

```sh
cp frameworks/WebKit/tests/data/device.env.example device.env
xmake device install -P .
xmake device install -P frameworks/WebKit/src/platform/safari
```

The root package goes first, because the loader's package depends on it. Both can be removed
again. Iterating on the Settings pane does not need a respring: redeploy `RevPrefs.bundle`, then
`killall Preferences` and reopen it.

### Verifying the install

The user agent is the check. A page that echoes it, or the on-device engine log at
`/tmp/rev-safari-stderr.log`, shows `AppleWebKit/605`, not `536`.

Then run the numeric device suite, which reads pixels and glyph widths rather than screenshots:
`xmake l -P . frameworks/WebKit/tests/device/run.lua`. The suite is described in
[device-suite.md](../../reference/webkit/device-suite.md). The host and browser batteries are in
[tests.md](../../reference/webkit/tests.md).

Screenshots from the device are written by `/usr/bin/shot` to `/tmp/screenshot.png`, which the
harness fetches with `scp`.

## The engine without Safari

`frameworks/WebKit/examples/webview-host/rev-webview-host.m` is a UIKit view controller around one
`WebView`, with no tabs, no chrome and one URL. It is a harness: it links the engine and
`ModernTLSURLProtocol` and nothing else, so it runs without MobileSubstrate or Safari, and a crash
is a crash of one process, with its own log at `/tmp/rev-webview-host.log`. The window and the
layer are built by the file itself.

```sh
xmake build -P . RevWebViewHost
xmake device -P . run "uiopen revwebviewhost:"
xmake device -P . log
```

`RevWebViewHost` is an app target built with the toolchain's `app` rule, against the
`webkit-engine` package's prefixed variant. Its version is `version` in `xmake.lua`. It opens
through its `revwebviewhost:` scheme and needs the device address in `device.env`.

An application that embeds the engine uses the `WKWebView` backport in `frameworks/Backports/src/WebKit`,
which hosts the engine through `RevenantEngineHost` and loads it from the `webkit-engine` root. The
backport's hosting has not yet run on a device.

### Hosting the engine by hand

- **A root-layer handler must exist.** `WebKitUIKitDelegate` calls `-attachRootLayer:` without a
  `respondsToSelector:` guard. Without the handler, the first promoted layer (`position: fixed`
  content, by default) ends the process with an unrecognized selector. The host layer is in
  document coordinates, so the root layer is parented without extra geometry.
- **Touches are posted by the host.** WebKitLegacy takes them as `WebEvent`s sent to the
  `WAKWindow`. Nothing forwards UIKit touches automatically. A drag uses a pan recognizer, not raw
  `touchesMoved:` forwarding.
- **The keyboard follows WebKit's focus.** `WebFormDelegate` reports a text field taking and losing
  focus. That signal raises a hidden `UIKeyInput` view. Only that view becomes first responder: the
  `WebView` as first responder blurs the focused field. Resigning is debounced, because a tap that
  moves focus between fields sends end and begin.
- **The host layer is resized to the document**, so that a page taller than the viewport scrolls.

## Verifying an injected dylib will load

A dylib can compile clean and still be refused by dyld, without a message. The build's imports
check does not see two things, which can be read from the staged tree:

```sh
otool -L <stage>/private/var/revenant/lib/rev-safari/rev-safari-compat.dylib
otool -l <stage>/Library/MobileSubstrate/DynamicLibraries/RevSafari.dylib | grep LC_ENCRYPTION_INFO
```

The second must print nothing. Apple's linker of the current SDK writes that load command into
armv7 dylibs, and iOS 6 then does not start the application the tweak is injected into. The tweak
dylibs therefore link through ld64.

- The loader links only `libSystem` and `CoreFoundation`, with install name
  `/Library/MobileSubstrate/DynamicLibraries/RevSafari.dylib`.
- The compat dylib framework-links Foundation, CoreFoundation, objc and sqlite3, with install name
  `/private/var/revenant/lib/rev-safari/rev-safari-compat.dylib`.

Never link a dylib that is eligible for the shared cache with `-undefined dynamic_lookup`, and
never change a dylib's install name away from where it is deployed.

## Reading a crash

The engine installs a fault handler that prints, for each thread, the program counter and the address
that the access was for. The backtrace below it is a chain of return addresses. Its innermost frame is
the caller of the function that faulted, not the fault itself. `backtrace_symbols_fd` names the
nearest exported symbol, which in a library this size is usually the wrong one for the same reason.

A frame is exact with the load slide, which the handler prints for every engine image:

```sh
atos -o WebCore -l <slide> <address>
```

The handler runs on a stack of its own, so that a stack overflow, which faults on the guard page,
still prints.

## The toolchain this port needs

The engine is linked with the `ld64` package of the toolchain: ld64 956.6, built from `cctools-port`.
It supports armv7, reads `.tbd` stubs through `apple-libtapi`, and does LTO through the same LLVM.
The compiler is any recent LLVM with the `armv7-apple-ios6.0` target. The SDK is the toolchain's
`iphoneos-sdk` package, iOS 26.2 by default (see above). No Xcode is used.

- **OpenSSL's ARM assembly.** The toolchain's `openssl` package changes the ios32 branch of `$comm` in
  `crypto/perlasm/arm-xlate.pl` so that the capability word is emitted as a plain data word. A named
  atom in a `__nl_symbol_ptr` section makes the linker assert, and the generator's output is the only
  source of one.
- **Branch reach.** WebCore's `__text` is about 25 MB, and a Thumb branch reaches 16 MB. The call stubs
  are placed after all text. ld64 956.6 inserts branch islands for the distance. `-mlong-calls` is not
  used: it creates text relocations, which make `__TEXT` pages dirty at load.
- **The `ld64` recipe.** `apple-libtapi` calls `get_darwin_linker_version`, which the vendored LLVM does
  not ship. The call is guarded, and `HOST_LINK_VERSION` is set by hand. cctools' `llvm-c/lto.h` is
  configured against the LLVM headers of the `llvm-config` that the recipe finds (`LLVM_PREFIX`, or Homebrew's).
