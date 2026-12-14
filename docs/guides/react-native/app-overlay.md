# An application and its overlay

The React Native host builds any Expo application. The application is a read-only checkout; what revenant changes for it
is an overlay folder that the application's own project keeps, outside revenant:

```
xmake.lua     the project's root: it includes the host from the revenant checkout (`REVENANT_PATH`)
host.json     the manifest: bundleId, pods, modules, optionalComponents (the --manifest of inputs.lua)
packaging/    the project's Info.plist, control-rnhost and brand files
overlay/      files that replace the same path in the application's tree
```

`overlay.lua update` brings the checkout to the newest upstream (run it before a build; no build step does), and `overlay.lua apply` clones the application with APFS clones (`cp -cR`, so no copy of `node_modules` is made) and copies
`overlay/` over the clone. The checkout is never written. A file in `overlay/` that the application does not have stops the
command: the overlay is for another version.

After the overlay, `apply` runs the application's own `scripts/postinstall-patches.mjs` in the clone, with the clone's `node_modules/.bin` first on PATH, as npm does after an install. The application is installed with `npm ci --ignore-scripts`, which skips it, so the script is needed: without its patches the bundle is not the application. The script leaves a patch that is already applied alone, and a patch that does not apply stops `apply`.
```sh
xmake l -P . frameworks/ReactNative/tools/overlay.lua apply <checkout> <overlay folder> <project>/build/ref/app
xmake l -P . frameworks/ReactNative/tools/inputs.lua make <project> --manifest <overlay folder>/host.json
```

`<project>` is a folder with `xmake.lua` and `packaging/` copied from the overlay folder and the `build/ref/app` link above.

## The upstream checkout

- Checkout: `<checkout>`, a folder outside revenant that holds the application's open-source repository, shallow, read only:
  nothing is committed or pushed there and its push url is unset. Before each build run

  ```sh
  xmake l -P . frameworks/ReactNative/tools/overlay.lua update <checkout> <repository url> [--main]
  ```

  which fetches, checks out the newest release tag detached (`--main`: the head of the default branch) and prints the tag and
  commit, which the build's report records. No build step calls it and no daemon or schedule keeps the checkout fresh.
- A newer upstream that breaks the overlay (a patched file is gone, React Native or Expo changed) is a finding: the overlay folder
  is corrected, never the checkout. `apply` stops when an overlay file has no counterpart.
- `npm ci` runs in a clone of the checkout, never in the checkout.
- `host.json` carries the bundle id, the community pods the application needs and its own
  Expo modules (`modules`: packages of its workspace or `node_modules`, or folders of its own in the application's app package (`modules` folder), that are not part of the Expo SDK
  and carry an `expo-module.config.json`). Those are built from the application's sources, with no recipe and no change to them: `inputs.lua`
  adds them to the Expo inputs and `isolate.lua` passes them to the build as `RN_APP_MODULES`. `@getpaseo/expo-two-way-audio` is
  an example; its iOS 13 voice-processing audio engine is the Backports' (`AVAudioEngine` on a
  VoiceProcessingIO unit, crutch C12), not a change to the module.

## The application names its Backports libraries

The libraries of the `revenant@backports` requirement are the application's: the `backports` array of its `host.json` lists them, and the host takes that list as it stands, with none of its own and no override. An application's `xmake.lua` holds two literals, `HOST_PROJECT` and `HOST_BACKPORTS`, and includes `frameworks/ReactNative/examples/host.lua`, the project file they share (xmake reads a project file without `import()` or `io`, so it cannot read `host.json`); The two literals must match `project` and `backports` of `host.json`, so a library is added to both. An application whose own `xmake.lua` has a literal list (`configs = {libraries = "..."}`) is read from there first. A module that needs another framework on the phone (for example the audio engine of `@getpaseo/expo-two-way-audio`) adds that library to the application's list only. The host's `on_load` checks the list against the libraries the host itself links (`frameworks/ReactNative/tools/backports_libraries.lua`, `HOST_REQUIRED`) and refuses a build whose list lacks one, naming it; a project that gives no list, in `xmake.lua` or in `host.json`, is refused too.

The Expo provider reads the `apple` block of a package's `expo-module.config.json` and, when there is none, the `ios` block, as Expo's own `getAppleConfig` does (`apple` wins when both are present). It does not read the `platforms` array: a package the application lists is one the application means to build for iOS, and a module whose `platforms` omit iOS has no Apple block to read.
