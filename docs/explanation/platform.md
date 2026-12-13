# What revenant is for

An application written for the current iOS SDK runs on an old device. The first targets are the iPhone 4S and the
iPad 2 on iOS 6.1.3; later ones go lower (iOS 5, 4, 3, less memory). Building Telegram from source is one proof
of it, not the goal.

## The backports

Every public API of the iOS SDK, in Objective-C, C and Swift, has a real implementation. The one exception is
hardware the device does not have.

- Nothing is written per iOS version. A configuration names the oldest iOS a build supports; the library holds
  everything newer than that. A new SDK brings only its difference.
- Where the system has its own implementation, the system's wins when the library loads.
- A generator reads the SDK with clang and swift-api-digester and writes the skeleton into the build folder. It is
  never committed. A member nobody implemented fails with its name, for example
  `not implemented: -[NSUUID UUIDString]`.
- Hand-written code lives in `frameworks/Backports/src/<Framework>`. The generator skips what `src` implements.
  One command reports, per framework, how much of it is implemented.
- Clean room: the generator emits facts only (signatures, types, availability, relations). Behaviour is written
  as specs in our own words, from Apple's documentation and measurements, in `docs/reference/backports/`.
  Implementers read the specs, not the SDK. No text of Apple's headers is copied.
- Each framework's tests are `.m` files (the Swift frameworks' are `.swift`). One driver, `./xmakew test -P .`, runs them in parallel against the real macOS framework.

## Delivery

The delivery is a Debian package per control file, installed through Cydia. The backports are one of them:
`org.revenant.backports`, written by `./xmakew deb -P .` from every Backports library of the checkout, which a target that
links one of them requires. An application outside the checkout that includes `frameworks/Backports` gets a package of its
own: it writes its own packages, and its Backports package holds the libraries those packages link. The Swift runtime and libc++ are packages of their own, which it depends on. The packages the checkout builds include the WebKit port (`space.kern0x1b.rev`), the SwiftUI showcase (`space.kern0x1b.swiftui`), the CallKit tweak
and the test packages. The goal is that after the backports package is installed, any application works as on a newer
iOS, including applications this toolchain did not build. No device run covers this, and the package is not run end to end on a real build.

- An application built by today's Xcode is arm64 only, and these devices are 32-bit ARM. Such a binary runs
  there through the recompiler, which binds its imports to the backports libraries when it translates it.
  An application this toolchain builds links them directly.
- The libraries live in `/private/var/revenant/lib/org.revenant.backports/`, never over a system file, so the same package stays correct on a
  later iOS that has the real framework. Every device path is written by one rule, [`device_layout.lua`](../../toolchain/modules/apple/device_layout.lua):
  the root, the `lib/<name>` folder of a package and the Applications folder. The system's own folders (tweaks, preference bundles,
  launch daemons) are the only ones a package may fill under `/usr`, `/Library` or `/System`, and a deb that puts more than 1 MB there is refused.
  The rest of this bullet follows.
  later iOS that has the real framework. Only an application that links a library loads it.
- Where the system has its own implementation it wins at run time: Objective-C through the class alias, which is built. The
  forwarder for C and Swift is not built yet. How, and what is still to measure: `backports-loading.md`.

## The test of an application

The platform is proven on an application written for the current SDK and run on a device. The application's source is kept outside this repository:

- The application's source is read-only. None of it is committed to the repository, and none of it is pushed.
- Its build runs outside the repository: a driver there calls revenant's generic tools, such as the Bazel toolchain and the `device` task. The repository holds the tools, not the driver and not a checkout of the application.
- A blocker the test hits is fixed in one of revenant's own layers (a component, a package or the addon), as a generic change that any application could use. It is never fixed by editing the application's source. A change that is needed only to build one application shows that the fix belongs in a layer, and the layer stays generic: the repository carries no code for one application.

`repository/layout` (`tools/layout.lua`) refuses any tracked path that contains the application's name, so its sources cannot be committed under that name. The repository cannot check two things: that no copy of the source is committed under another name, and that the driver stays outside the repository.

## What is worked on

The toolchain and the backports. The emulator, the recompiler, SwiftUI, Combine, WebKit and the agent skills are
frozen: their code stays and builds, and only the shared layout is applied to them.
