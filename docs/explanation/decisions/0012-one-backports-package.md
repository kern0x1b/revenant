# 0012: One package for every Backports library

Status: accepted

## Context

A program built by this toolchain links the Backports libraries of `frameworks/Backports`, and an application
built elsewhere binds to them when it runs on a device. Their install folder is `/usr/lib/revenant/org.revenant.backports/`,
which the libraries name in their install names. When the apple-backports package was deleted, nothing wrote the
package that installs them, so a target that linked one was refused at packaging, and an application outside this
repository had no package to require.

## Decision

The Backports libraries of a checkout are one Debian package, `org.revenant.backports`, written by `./xmakew deb -P .`.
An application outside the checkout that includes `frameworks/Backports` writes its own package with the libraries it links:

- in the checkout it holds every Backports library built for the configured architecture, each at
  `/usr/lib/revenant/org.revenant.backports/<library>`, with the FFmpeg HEVC libraries those libraries link, in the same
  folder; and the Vision text models of the tessdata package, under `/var/lib/revenant/tessdata/{fast,best}`, when a
  Vision library is carried; and the licences, under `/usr/share/doc/org.revenant.backports/licenses/<component>/`: revenant's
  own (`revenant/`), the licence files of every third-party package built into a library (`<package>/`, its files kept in
  the folders its recipe installs), the tessdata models' and the FFmpeg decoder's, and the Core ML schema's
  (`coreml-proto/`, from `frameworks/Backports/src/CoreML/proto/LICENSE.txt`, which no package holds);
- its control file names `Maintainer: kern0x1b`, as the other packages of the platform do, and its `Description` names
  what it holds: the Vision models only when they are carried, and the FFmpeg decoder only when a library links one;
- its version is the addon's release and a hash of the libraries, the models and what they depend on, so a changed
  library or model is a new version, and an application that depends on it names that version exactly;
- its `Depends` names the shared package of each library it names outside its own folder (the Swift runtime, libc++),
  at that package's exact version, and no other package: the FFmpeg decoder and the models are carried, not depended on;
- the libraries are signed with the `ldid` of the application that is packaged with them;
- a target that links a Backports library gets the package as a `Depends` of its own package, and the package is
  copied into the outputs once.

The package is refused rather than written short when a library is not built, when a library names a path no
package holds, and when a library keeps a relative install name the package cannot resolve.

## Consequences

- In the checkout, `./xmakew deb -P .` builds every Backports library, not only the ones an application links: the package is one
  unit, and a library added to `frameworks/Backports/xmake.lua` joins it without another change.
- The shared packages keep their own folders and their own packages; the Backports package depends on them and does
  not carry them.
- The models are about 330 MB unpacked, and `/usr` is the system volume with about 25 MB free on the iPad, so the models
  are under `/var`, where the device has about 13 GB. The loader reads that folder.
- The package is written by the toolchain's packaging module (`modules/apple/backports_package.lua`), not by a
  recipe, so it has no package key and is built from the current sources each time.

## Enforced by

`toolchain_packages/backports_package_test` (`toolchain/tests/addon/backports_package_test.lua`) builds a package
from two libraries and a shared package, and checks its file list, its control file (name, version, `Depends`,
installed size), that its libraries are signed and name their shared library by its folder, and that a library
naming an unheld package or an unresolved `@rpath` is refused. It also builds a library that names a carried FFmpeg
decoder by another folder, with a model and a licence, and checks that the decoder is named in the package's folder,
that the model and the licence sit in their folders, and that no `Depends` is written for them. It checks that the
`Maintainer` is named, that the revenant licence and each component's licence sit in their folders, that the
`Description` names no Vision model or FFmpeg decoder the package does not carry, and that a third-party package built
into a library which installs no licence is refused by name.
`toolchain_light/backports_selection_test` (`toolchain/tests/addon/backports_selection_test.lua`) checks that a checkout is the
project whose Backports libraries lie under it, that another project's plain write takes only the packages under its own folder,
that its Backports package holds the libraries those packages link (transitively, WebKit only when reached), that a named
target writes its own package, and that the Vision models are required only when a Vision library is carried.
`toolchain_packages/vision_text_test` checks the model paths of the tessdata package, an unknown model, and a missing licence.
The CI check of the built package, `toolchain/tools/deb_check.lua`, is enforced by `toolchain_light/deb_check_test`
(`toolchain/tests/addon/deb_check_test.lua`): a package with the files of the list above passes, and a package
that adds a model the vision text list does not name, a model at another level, another FFmpeg library, a file in the
documents that is not a component's licence, or any other file is refused by name; so are one without the FFmpeg decoder
and one without the revenant licence.

## Not enforced

That an application packaged with the package installs and runs on a device, and that the whole iOS graph
configures so that `./xmakew deb -P .` can write it on a host: both need the runtime packages, and are
checked when someone runs them.
