# Write and install the Backports package

`org.revenant.backports` holds every Backports library of the checkout. It is written by the root project only, and the root project has to be configured as a whole for iPhoneOS armv7: the package carries WebKit's engine (`WebKitBackports` names it, so the writer needs `WebKitEngine`), which it names in `Depends` together with the libc++ package that engine needs. The Backports libraries themselves do not link the Swift runtime, so `org.revenant.swift-runtime-*` is not in its `Depends`. A configuration with `--component=Backports` builds every library but cannot write the package, because it has no `WebKitEngine` target to hold the engine.

An application outside the checkout that includes `frameworks/Backports` is another project. Its plain `xmake deb` writes only the packages whose control file lies under its own folder: the platform's probes and tweaks are not its packages, so they are not written. Its `org.revenant.backports` holds only the Backports libraries its written packages' targets link, directly or through another library, and it depends on the WebKit engine package only when one of them is `WebKitBackports`. `xmake deb <target>` writes that target's package, with the libraries it links.

Run every command from the top of the checkout. A linked worktree needs no setup: its packages are in the shared store ([the machine guide](../machine.md#the-shared-store)).

## What the package holds

In the checkout, `./xmakew deb -P .` writes `org.revenant.backports` with:

- every Backports library built for the configured architecture, each at `/usr/lib/revenant/org.revenant.backports/<library>`, and
  the FFmpeg decoder that a library links, in the same folder;
- when a Vision library is carried, the Vision text models of the `tessdata` package, under `/var/lib/revenant/tessdata/{fast,best}`,
  the folder the loader reads. The models are under `/var` because `/usr` is the system volume and has little room on a device, and
  the models are the bulk of the package;
- the licences, under `/usr/share/doc/org.revenant.backports/licenses/<component>/`: `revenant/`; the licence files of each
  third-party package built into a library (`<package>/`, from the folders its recipe installs); the licences of the models and of
  the FFmpeg decoder; and the Core ML schema's, `coreml-proto/`, from `frameworks/Backports/src/CoreML/proto/LICENSE.txt`.

Rules that the writer applies:

- **Control file.** `Package: org.revenant.backports`, `Architecture: iphoneos-arm`, and the maintainer the other packages of the
  platform name. The `Description` names the Vision models only when they are carried, and the FFmpeg decoder only when a library
  links one.
- **Version.** The highest release that `addons/r/revenant/xmake.lua` names, then `+` and eight characters of a hash. The hash covers
  the sha256 of each library and each model, the destination of each model, and the `Depends` list. A changed library, model or
  dependency is therefore a new version, and an application that depends on the package names that version exactly.
- **Depends.** Only the shared package of each library that names a path outside its own folder (the Swift runtime, libc++, the
  WebKit engine), at that package's exact version. The FFmpeg decoder and the models are carried, not depended on.
- **Signing.** Each library is signed with the `ldid` that the packaging call names.
- **Refusal.** The writer refuses the package, instead of writing it short, when a library is not built, when a library names a path
  that no package holds, when a library keeps a relative install name, when a shared package it names is not resolved by xmake, when a
  third-party package built into a library installs no licence, and when a Vision library is carried without the `tessdata` package.
- **Application targets.** A target that links a Backports library makes the package a `Depends` of its own package, and the package
  is copied into the outputs once.

The writer's tests are `toolchain/tests/addon/backports_package_test.lua`, `toolchain/tests/addon/vision_text_test.lua` and the check of
the built package, `toolchain/tests/addon/deb_check_test.lua`; [the tests reference](../../reference/toolchain/tests.md) says which suite
runs them. Nothing checks that an application packaged with the package installs and runs on a device.

## Sequence

```sh
./xmakew f -P . -c -p iphoneos -a armv7 -y     # the whole project; -c clears a component an earlier configure left stored
./xmakew show -P .                             # plat: iphoneos and arch: armv7
./xmakew deb -P .                              # writes the packages under build/: org.revenant.backports and the Swift runtime
ls build/*.deb                                 # the file names the writer printed, one per package
```

To install on the phone that `device.env` names, copy each package and run `dpkg` on the phone. `./xmakew device install -P .` does the
same for every package the root project writes, which includes the test probes and the tweaks, so it is not the way to install only the
Backports package. Set the claim holder for the shell first, then claim the phone:

```sh
export REVENANT_DEVICE_HOLDER=<name>
./xmakew device -P . --minutes=30 claim
./xmakew l -P . frameworks/SwiftUI/tools/device.lua copy build/<package>.deb /tmp/<package>.deb
./xmakew device -P . run "dpkg --install /tmp/<package>.deb && rm --force /tmp/<package>.deb"
./xmakew device -P . release
```

The version the phone now has is the one `dpkg -l | grep revenant` lists, run on the phone through `device run` with the same claim.
Install the packages a package `Depends` on before it, at the exact versions `dpkg-deb -f build/<package>.deb Depends` prints: the libc++
package, then `org.revenant.webkit-engine-*`, then `org.revenant.backports`. `dpkg --install` does not fetch them, so a missing one leaves
the package unconfigured.

## What not to run

- `deb` and `device install` with `-P packages/b/backports` do not work: the recipe folder is not an xmake project, so `device` and
  `deb` are not tasks there (`invalid task: device`). The package is written by `-P .`.
- Do not configure with `--component=Backports` and then run `deb -P .`: the writer stops at `WebKitBackports` with "the project has no
  WebKitEngine target to hold it". A configure keeps the options of the one before it, so `-c` is what clears a stored `--component`.

## What the sequence produces

The whole configure above completes on this machine, and `./xmakew deb -P .` writes `org.revenant.backports` with the Swift runtime,
libc++ and WebKit engine packages beside it. The probes of `frameworks/Backports/tests/device_probe` link (`BackportsDeviceProbe` and the
others that compile `src/Metal` or `src/MetalPerformanceShaders` into their own executable), and the component configure and build run.
