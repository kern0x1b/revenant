# Making the build inputs of the React Native host

The host build reads a folder of inputs, `build/`. `frameworks/ReactNative/tools/inputs.lua` makes them from the revenant packages
`react-native`, `react-native-codegen`, `react-native-nitro-modules`, `expo-*` and the application's `node_modules`. One command makes all of
them.

## Make inputs

```sh
xmake l -P . frameworks/ReactNative/tools/inputs.lua make <project> --only codegen,rn-codegen
```

`<project>` is the folder whose `build/` receives the inputs. The application is read from `build/ref/app`, a link to the
application's checkout (a workspace root with the application in its app package), which is read only. Options:

- `--only a,b` makes the named inputs. Without it, `make` makes every input in the order of `INPUTS`, where `expo-jsi` and
  `expo-pods` come before `expo-core`, whose Swift header imports them.
- `--build DIR` names the output folder, `--app DIR` the application (default `build/ref/app`), `--react-native DIR` a
  `react-native` source tree in place of the revenant package.
- `--real p,q` replaces the default Expo packages with the named ones, on top of the base that is always built (the
  parity list, `RN_EXPO_REAL`, described below).
- The `expo-core` input takes the curated `react.modulemap` list of the React headers from `frameworks/ReactNative/tools/data/expo-core-react-headers.txt`.

The Expo inputs (`expo-pods`, `expo-src`, `expo-core`) take one list of packages, in two modes:

- Without `--real`, the packages are `expo` and the Expo SDK packages that `frameworks/ReactNative/src/coverage.json` marks
  `real` or `partial` and that have native code. `expo-modules-core` is left out, because `expo-core` builds it. Stubs, missing
  packages and js-only packages are not in the list. This is the default.
  The default path builds `expo-clipboard` from its patched recipe (`packages/e/expo-clipboard`, through `RN_PKG_DIRS`) whenever the
  application has the package: the sources in its node_modules call an iOS 11 API (`loadObject(ofClass:)`) and do not compile for iOS 6.
  The other packages come from node_modules.
- With `--real`, the list is `RN_EXPO_REAL` on top of its base:

```sh
xmake l -P . frameworks/ReactNative/tools/inputs.lua make <project> --real expo-audio,expo-camera,expo-clipboard,expo-document-picker,expo-file-system,expo-font,expo-haptics,expo-image,expo-image-manipulator,expo-image-picker,expo-router,expo-sharing,expo-splash-screen,expo-sqlite,expo-symbols
```

The first run installs the packages into the cache: `REVENANT_CACHE` when it is set, otherwise `.cache` of the checkout the tool
runs in. In a linked worktree `REVENANT_CACHE` must be set; the tool does not fall back to the main checkout's cache. Each input folder is emptied
before it is written, so a run replaces the previous output of that input only.

The Swift headers are made by the tool through `swift_header`, which compiles the Swift targets with the host's flags in a probe
project under the private cache. The probe includes the checkout's `toolchain` folder (`frameworks/ReactNative/tools/preamble.lua`), which gives it the
revenant repository and the apple-ios toolchain.

The `app-assets` input is made from the application's Expo configuration (`npx expo config --type public --json`) and the images
it names. The icon sizes (57, 114), the launch image canvases (320×480, 640×960) and the iOS 6 keys of `Info.plist`
(`MinimumOSVersion` 6.0, `armv7`) are fixed in the tool. `CFBundleName` is the host `RNHost`; `CFBundleDisplayName` is the
configuration's `name`.

Every sort in the tool is byte order (`byte_less`), not the locale's.

## Compare two builds

```sh
xmake l -P . frameworks/ReactNative/tools/inputs.lua compare <reference build> <built build> --only codegen
```

`compare` lists the entries of each input in both folders and reports the entries present on one side only, the entries of
different kinds, the files whose content differs and the links whose targets differ. The built path of a file is replaced by
the reference path before the hash is taken, so a folder made elsewhere is comparable. `--rewrite BUILT=REFERENCE` replaces one
more string on the built side; it is repeatable, and each pair maps a path that differs only by where a build was made.

A worktree's build reads its packages from its private cache, while the reference build reads the shared cache of the checkout.
The store paths in `expo-jsi` (`jsi.rsp`) then name different folders, so they are rewritten before the comparison:

```sh
xmake l -P . frameworks/ReactNative/tools/inputs.lua compare <reference build> <project>/build --only expo-jsi \
    --rewrite "<worktree>/.cache-private=<checkout>/.cache"
```

`<reference build>` is a folder of inputs made for the same application. The comparison exits with an error when an input
differs, and prints `same (N entries)` for each input that does not.
