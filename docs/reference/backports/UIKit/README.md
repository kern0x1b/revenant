# The UIKit Swift overlay: the surface's Swift constants and cases

The UIKit overlay is the part of UIKit's API that exists only in Swift: constants and cases that no Objective-C file can
declare. It is a series of patches in `packages/s/swift-runtime/patches/uikit/`, applied in name order to the `uikit` tree that
`packages/s/swift-runtime/xmake.lua` fetches (version 6.4.0, commit `71d85a7c28eed8f46241649a723ddf23989139c6`) before the
UIKit overlay is built.

**Where it goes.** The first patch, `a-uikit-surface-constants-and-cases.patch`, appends the constants and cases to
`stdlib/public/Darwin/UIKit/UIKit.swift`. The overlay of the fetched tree declares none of these types, so nothing collides with
what it already has.

**Two shapes.** The SDK's overlay gives a nested Swift name to a type whose Objective-C spelling is a top-level enum: the
Objective-C enum `UIButtonConfigurationCornerStyle` is `UIButton.Configuration.CornerStyle` in Swift. The port's overlay follows
the same shape:

- where the port's headers declare the enclosing Objective-C class, the overlay carries a namespace type of its own and a
  typealias on the class, which is what makes the nested name resolve
  (`extension UIButton { public typealias Configuration = RevenantUIButton.Configuration }`);
- where the headers declare no such class at all (the type is native Swift in UIKitCore and has no Objective-C spelling),
  the namespace is declared outright.

A typealias on a class that the headers do not carry does not compile, so the overlay declares only the names whose
enclosing class the port's headers provide.

**What is not claimed.** Only the cases the patch names. A type's `==`, its `hash(into:)` and its `init(rawValue:)` are
not part of it, and neither are the types its payloads point at (`UITextFormattingViewController.TextList`, `Highlight`,
`TextAlignment`, `UITab`).

**Source.** The case names and their payloads are the SDK's own, read from the SDK's
`UIKit.framework/Modules/UIKit.swiftmodule/arm64e-apple-ios.swiftinterface`, not typed by hand. Each patch is generated with
`git diff` against the file the recipe fetches, because the series applies in order, and a diff taken against a base the
recipe has already patched would apply at an offset.

**Availability of `UIPointerEffect`.** The Swift declarations in `toolchain/src/swift-runtime/overlay/UIKit/UIKitPointer.swift`
carry `@available(iOS 13.4, *)`. The Objective-C header of the SDK marks the type `API_AVAILABLE(ios(13.0))`, and the
Objective-C side is rewritten by the header rules in `toolchain/modules/revenant/apple/lowered.lua` (the `UIPointerEffect` entries add
the `automatic`, `highlight`, `lift` and `hover` constructors and drop the availability mark on the enum). Without that rewrite a
program built for iOS 6 cannot name the type.

**Classes the overlay reaches at run time.** `UICornerRadius`, `UISliderTick` and `UISliderTrackConfiguration` are
implemented by the backports, and the lowered headers carry no release mark for them, so the Swift files name their
types freely. They never name the classes themselves: a message to the class, an array of its instances or a cast to its
type makes Swift emit a strong reference to `_OBJC_CLASS_$_<name>`, and iOS 6's UIKit does not export it, so the overlay
library would not load in a program that does not link the backports. `toolchain/src/swift-runtime/overlay/UIKit/RevenantUIKitOverlayShims.h`
looks each class up with `NSClassFromString`; the slider's ticks cross as untyped objects with accessor functions. A program
that builds one of them without the backports stops with a message that says so. `apple.runtime_guards` records no row for
them, because the library imports no such symbol, weak or strong. To check a change to these files, compile them with
`swiftc -wmo` against the lowered headers and read `nm -m` of the object: no `_OBJC_CLASS_$_UICornerRadius`, `_UISliderTick` or
`_UISliderTrackConfiguration` may be undefined in it.
