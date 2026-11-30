# Hermes as a React Native engine on iOS 6

React Native 0.86.3 runs JavaScriptCore by default. This guide covers Hermes beside it: the package, the host build that selects it, the bytecode bundle, and how the two engines are measured on an iPhone 4S (iOS 6.1.3, armv7). The probe alone is in `hermes-probe.md`.

## What is selected where

- The package is `packages/h/hermes`, Hermes 250829098.0.17, the line React Native 0.86.3 ships. Its `hermesvm` is linked; JSI is react-native's own, which the host already links.
- `RN_HERMES=1` makes the host Hermes-only. It adds `RCTHermesInstance` and `HermesInstance`, the runtime factory React Native's bridgeless path uses, and the inspector chrome sources the target delegate needs. It removes everything JavaScriptCore: no `rn-jsc` dependency (so no `librn-jsc.a`, not even through `-all_load`), no JavaScriptCore framework, no `rn-jsc-engine` package, and the JSC-only sources (`RCTJscInstance`, the JSC sampler, `makeJSCRuntime`) are compiled out with `#ifndef RN_HERMES`.
- The engine of a Hermes-only host is fixed at build time. Its configuration file may say `engine=hermes` or leave the key out; `engine=jsc`, or any other value, makes the app fail at start with an error that names the build. `RNHostAppDelegate` raises it in `createJSRuntimeFactory`, and `RNHostRuntime` returns it from `evaluateBundleAtPath`.
- A host built without `RN_HERMES` is the JavaScriptCore build. It has no Hermes instance, so its `engine=` key cannot select Hermes.
- Worklets and Expo follow the same switch. Under `RN_HERMES` the Worklets package is built from its unpatched sources, whose UI runtime is `makeHermesRuntime`, and `expo-jsi-probe` creates its runtime with `makeHermesRuntime`. Without the flag they keep the JavaScriptCore patch.
- The bundle is Hermes bytecode made by the `hermesc` of the same package (`build_host_hermesc/bin/hermesc`), so the bytecode version matches the engine. The JavaScriptCore build reads the source bundle.

## Hermes-only build

`RN_HERMES=1` decides the engine of the whole host binary at build time. The two builds differ in these parts:

| Part | `RN_HERMES=1` (Hermes-only) | no flag (JavaScriptCore build) |
|---|---|---|
| Engine library | `hermesvm`, package `hermes` | `rn-jsc` (`librn-jsc.a`), the JavaScriptCore framework or the `rn-jsc-engine` package |
| Worklets runtime (`WorkletRuntime.cpp`) | `makeHermesRuntime`, unpatched sources | `makeJSCRuntime`, from `worklets-jsc.patch` |
| Expo runtime (`expo/JSIUtils.cpp`) | `makeHermesRuntime` | `makeJSCRuntime` |
| Host runtime factory | `RNHostHermesFactory`, a `RCTHermesInstance` | `RCTJscInstance` |
| JSC sampler (`RNHostInstallSampler`) | not compiled | compiled |
| `engine=` in the host's configuration | `hermes` or absent; any other value fails at start | not read: the runtime is JavaScriptCore |

`isolate.lua build` sets `RN_LINK_ALL=1` for the full app stack (`rn-core`, `rn-appdelegate`, the Pods, `-all_load`). That flag is not the JSC switch: under `RN_HERMES` it still links the same stack, minus `rn-jsc`.

With `RN_HERMES=1`, `isolate.lua` sets no `RN_JSC_ENGINE`, and it adds the `react-native-worklets` recipe install to `RN_PKG_DIRS`, so the copy builds the unpatched Worklets sources (recipe revision `1-hermes`).

A Hermes-only `RNHost` has no undefined C JavaScriptCore symbol (`_JS*`, `nm -u`) and no `facebook::jsc` or `makeJSCRuntime`
reference, and its linkmap has no `rn-jsc` input and no JavaScriptCore framework: `makeHermesRuntime` comes from `libhermesvm.a`.

## Build

```sh
REVENANT_CACHE=$PWD/.cache-private ./xmakew f -P . -p iphoneos -a armv7 --component=packages -y
REVENANT_CACHE=$PWD/.cache-private ./xmakew require -P . -y revenant@hermes
RN_HERMES=1 REVENANT_CACHE=$PWD/.cache-private ./xmakew l -P . frameworks/ReactNative/tools/isolate.lua build <folder> --cache $PWD/.cache-private --target RNHost --log <file>
```

`isolate.lua build` links the copy's `build/rn-src` to the react-native install of the cache on every run. A link left to an install that xmake replaced dangles, and the build then fails on the React Native headers (the archive step reports `ar: no archive members specified`).

The host sources that select the engine are in `frameworks/ReactNative/src/host`: `RNHostRuntime` checks `engine=` (`engineRefusal`) and loads the bytecode, `RNHostAppDelegate` returns the Hermes runtime factory (`RNHostHermesFactory`, a subclass of `RCTHermesInstance`) under `RN_HERMES` and `RCTJscInstance` otherwise, and `RNHostTouch` logs the time each injected touch begins. The package is declared at file scope (`add_requires("revenant@hermes", {alias = "hermes"})`) and used by the targets that need it (`add_packages("hermes")` in the host, in `expo-jsi-probe` and in the core Pods target); xmake drops a package name that is only used by the target without that declaration.

## Bytecode

```sh
hermesc -O -emit-binary -out bundle.hbc bundle.js
```

The magic of a Hermes bytecode file is `c6 1f bc 03 c1 03 19 1f`. The host reads the bytecode in place, without a copy.

An Expo application is exported as Hermes bytecode with `frameworks/ReactNative/tools/export_bundle.lua --hermes --hermesc <hermesc> APP_DIR`: the babel profile is `hermes-stable`, no JavaScriptCore prelude is added, and `bundle.js` and `bundle.hbc` are both written to the output folder. The Paseo application's bytecode is 31.3 MB.

## Promise and HermesInternal

React Native keeps the engine's own `Promise` only when `HermesInternal.hasPromise()` says the engine provides one; otherwise it installs its polyfill. Hermes answers true, so the engine's `Promise` is kept and an async function returns an instance of it. This is checked through the direct JSI path, not the bridgeless path of the full app, which reads the same flag.

## Engine benchmark

`frameworks/ReactNative/tests/bench` is a self-contained bench app: a 500-row list, a counter with `setState`, a looping animation, Promise and async chains, a JSON round trip, and an FPS log every second. `build.js` builds it with Metro (`node frameworks/ReactNative/tests/bench/build.js <work folder> <bundle.js> [default|hermes-stable]`); the Hermes bundle is `hermesc -O -emit-binary`. `./xmakew l -P . frameworks/ReactNative/tests/bench/measure.lua prepare BUNDLE_ID bundle.js bundle.hbc` copies the two bundles into the application folder of the host BUNDLE_ID, root-owned: the JavaScript bundle for JavaScriptCore and the Hermes bytecode of `hermesc`. `./xmakew l -P . frameworks/ReactNative/tests/bench/measure.lua run ENGINE RUN BUNDLE_ID [WAIT]` then runs one configuration on the claimed phone: it stops the host by its bundle id, selects the engine in the host's `rnhost.conf`, relaunches it, makes five taps on the counter and one swipe on the list, and writes the screenshot, the host log and the injector's answers to `.cache/scratch/rn-bench/runs/ENGINE-RUN`. `... measure.lua summarize RUNFOLDER...` prints the metrics of the runs. The taps go to the touch injector of the host (`RNHostTouch.m`, see [driving a host by touch](touch.md)); no `killall` is used, so other hosts on the phone keep running.

A Hermes-only host runs the Hermes configuration only. On an iPhone 4S, from react start to the bench app mounted, Hermes bytecode takes about 0.7 s and JavaScriptCore from source about 2.6 s; Hermes holds about 17 MB less memory and its lowest one-second frame rate is higher, and the tap latency does not separate the engines.

- The tap latency runs from the injected touch (`rn-host: touch began`, epoch milliseconds) to the `bench commit` log, which is written in the effect after the count update commits. It does not include the paint.
- The startup is read from the syslog timestamps of the two lines.
- The lowest fps window of each run includes the swipe; the mean covers the whole run.
- A Hermes launch made right after `killall` of the previous instance can abort in `startSurface` (`Global was not installed`) before the bench mounts; the cause is not identified.
- `frameworks/ReactNative/tools/touch.lua` is the tool for a single manual touch; its contract is in [driving a host by touch](touch.md).
