# What the lowering takes as implemented

The lowering removes the availability of an SDK declaration only for a name that Backports implement. A name that is
missing from `frameworks/Backports/tools/lowered-members.txt` keeps its SDK availability, so a use of it fails to compile
at the iOS 6 floor, even when `frameworks/Backports/src/` implements it.

`lowered-members.txt` is read by `toolchain/modules/apple/lowered.lua`. The `MEMBERS` table in that file names exact
header text to change for C functions, which have no inventory entry.

## Marked C names

A C function or global that `src/` implements is written `BACKPORT_IMPL(name)`. `lowered.lua` reads the marker in every
`.m`, `.mm` and `.c` file: a name followed by `(` is a function, any other name is a global. The marker is the contract,
so the shape of the definition does not matter.

The older line scan, which reads a definition by the way its line begins, runs for the names that are not marked (for
example the C functions of `frameworks/Backports/src/IOSurface/IOSurfaceCPU.m`). It does not read a definition that starts
with `__attribute__`, a global typed without `const`, a global with a multi-line initialiser, or a function between
`@implementation` and `@end`. Such a name must be marked.

`frameworks/Backports/tests/lowered_members_test.lua` fails for any marked name that is not in the list.
`frameworks/Backports/tests/lowering_test.lua` compiles probes at armv7 iOS 6.0 against the lowered headers with
`-Werror=unguarded-availability`.

## Class names

A class whose source gives it the run-time name of an SDK class, `__attribute__((objc_runtime_name("...")))` on an
`@interface` of the port's own, is recorded under the SDK's name, because the lowering looks the class up by that name.
The scan reads the attribute in every `.m`, `.mm` and `.h` of the framework's source folder, so the attribute and the
`@implementation` need not be in one file. The compiled class carries the SDK's name in its `_OBJC_CLASS_$_` and
`_OBJC_METACLASS_$_` symbols, so the library exports it under that name.

`frameworks/Backports/tests/lowered_exports_test.lua` counts such a class under the SDK's name (`classes_implemented_in`).
It runs in `tools/prepush.lua` as the step `lowered exports`.

## Enum types and their cases

A case that `src/` implements is an `enum` line, and Swift sees the case only when the enum type is nameable too. The type
of an Objective-C error enum (`WKError`, `CKError`, `CNError`) carries the availability of the release that introduced it.

The `enum_type` lines of `lowered-members.txt` name the enum types that have a lowered case. For those types the lowering
removes the availability that follows the closing brace of the typedef, and nothing of the cases. A case that `src/` does
not implement keeps its own availability, or takes the one of the enclosing `API_AVAILABLE_BEGIN` region, which the
lowering writes onto the case before it takes the typedef out of the region. A typedef with no availability after its brace
is left alone.

A case whose initialiser is only the name of another case of the same enum is lowered with that case. `enumerator_alias`
reads the initialiser, and the lowering repeats until no case names a lowered case. For example `PHImageContentModeDefault`
is `PHImageContentModeAspectFit`, so it loses the availability of `AspectFit`. A case that names nothing lowered keeps its own.
`toolchain/tests/addon/lowered_device_macros_test.lua` and `frameworks/Backports/tests/lowering_test.lua` cover these rules.

## A class that a macro implements

A `#define` whose body holds `@implementation CLASS` followed by its own parameter is expanded before the scan
(`expanded_class_macros`). The macro definition is dropped, and each line that is only a use of the macro is replaced with
the body, so the members belong to the class that each use names. A macro whose body has no implementation of its parameter
is left alone. `UITextInputTraits11.m` uses this form for `UITextField`, `UITextView` and `UISearchBar`.

## Synthesized properties

Each name of an `@synthesize a, b, c;` list is a property the lowering records, with or without `= ivar`. A property that the
SDK declares with its own availability needs a `@synthesize` or an accessor in `src/`. Relying on the compiler's automatic
synthesis leaves it out, which is why `PHFetchOptions` names `includeAssetSourceTypes` and `fetchLimit` in a list.

## Protocols

A protocol's members are lowered when a class that `src/` implements conforms to the protocol and implements the member.
`protocol_status` reads conformance from the `@interface` declarations of the SDK headers and of `src/`, through the
superclasses of the class and the parent protocols, so `UITextField` conforms to `UITextInputTraits` through the protocol it
adopts. Such a protocol is a candidate even when no file of `src/` names it.

A member is lowered when a conforming class implements it and either the protocol is one that `src/` names (adopts, uses as
a type or defines it), or the SDK marks the member later than the floor. A member that the release already declares
is not touched through a protocol that `src/` never names.

A protocol named in the signature of a lowered statement is lowered with it. `signature_types` runs this pass over header
texts. An annotated protocol, by its own macro or through an availability region, that a lowered statement names is lowered
with it. The methods of such a protocol keep their own availability, so naming the protocol does not make its unimplemented
methods callable. `frameworks/Backports/tests/lowering_test.lua` probes this without the SDK.

## Names that only the SDK's Swift interface declares

Some Swift members of the SDK exist only in its `.swiftinterface` files. Two of these are taken from the SDK, not written by hand:

- The `Notification.Name` members of AVFoundation are declared in the SDK's `AVFoundation.swiftinterface`. The `swift-runtime`
  package copies those extensions into the AVFoundation overlay, so a new SDK brings its names without a change here.
- The `attachments` of `CMSampleBuffer`, `CMBlockBuffer` and `CVBuffer` (`CMAttachmentBearerProtocol`) are written in
  `toolchain/src/swift-runtime/overlay/CoreMedia/CMAttachmentBearer.swift`, over the CoreMedia attachment functions that exist
  since iOS 4. `propagated` and `nonPropagated` are the two modes of `CMCopyDictionaryOfAttachments`, which returns only the
  attachments of the mode it is asked for.

## Swift overlays that are modules the consumer imports

Some names have no Objective-C or C answer, and their Swift side is a module of its own. The `UniformTypeIdentifiers` overlay
declares the `UTType` struct and its constants. The `IOSurface` overlay declares `IOSurface` as an alias of `IOSurfaceRef`.
At armv7 the SDK has no Swift interface for either framework, so a Swift compile needs these modules on its search path.

A consumer builds the targets `UniformTypeIdentifiers` and `IOSurface` of the `Swift` component, as it builds `AppIntents`,
and passes their module folders with `-I`.

### `UTType` is bridged to the Objective-C class

The SDK's `UniformTypeIdentifiers.apinotes` names the Objective-C class `UTType` `UTTypeReference` in Swift and gives it
`SwiftBridge: UTType`. A header's `NSArray<UTType *>` is therefore imported as `[UTType]` of the struct, and Swift hands it to
Objective-C only through the struct's `_ObjectiveCBridgeable` conformance.

`frameworks/Backports/src/UniformTypeIdentifiers/Bridging.swift` adds that conformance over `UTTypeReference`, which is the
Backports' own class (`frameworks/Backports/src/UIKit/UTType.m`). The reference is made with `+typeWithIdentifier:`, which
returns `nil` for the empty identifier only, so `UTType(importedAs: "")` stops at the `!` of the bridge.

The overlay is built with `-import-underlying-module`, as the `SceneKit`, `Vision` and `CoreML` modules are. The dylib overlay
`swiftUniformTypeIdentifiers` refers to `_OBJC_CLASS_$_UTType`, which the library `libUIKitBackports.dylib` defines.
`frameworks/Backports/src/Swift/uti_stub.lua` lists the class, and the overlay passes `stub = "uti_stub"`, which generates a
`libUIKitBackports.tbd` with the install name `/private/var/revenant/lib/org.revenant.backports/libUIKitBackports.dylib`. The
`UIKitBackports` target checks after its build that the library exports `_OBJC_CLASS_$_UTType`. A port that links
`libswiftUniformTypeIdentifiers.dylib` therefore loads `libUIKitBackports.dylib` with it.

`frameworks/Backports/tests/uti_swift_test.lua` compiles a file with the picker and browser initialisers and
`contentTypesForRecentDocuments` against the lowered SDK at armv7 iOS 6.0. It also compiles the same file against a module
built without `Bridging.swift`, which must stop with `Array<UTType>` in the log.

## SceneKit, Vision, CoreML and AuthenticationServices have a module too

`SceneKit`, `Vision` and `CoreML` (with `TabularData`, `CreateMLComponents` and `CreateML`, which its Swift side needs) are
Swift modules whose names are the names of SDK frameworks. The SDK has a `*.swiftmodule` folder for each at armv7. Such a
module is compiled with `-Xfrontend -import-underlying-module`, and its sources do not import it. The flag is the list
`UNDERLYING` in `frameworks/Backports/src/Swift/xmake.lua`, which the framework overlays, the CoreML module and the dylib
overlay all take.

`AuthenticationServices` is a dylib overlay (`swiftAuthenticationServices`, from the `revenant@authenticationservices` package)
and carries the SDK framework's name too, so it takes the flag as well. Without the flag its module replaces the SDK's module
for every file that imports `AuthenticationServices`. What each module carries is in `docs/reference/backports/SceneKit/README.md`,
`docs/reference/backports/Vision/README.md`, `docs/reference/backports/CoreML/README.md` and
`docs/reference/backports/AuthenticationServices/CredentialUpdater.md`.

## Swift target settings

Every Swift target of the `Swift` component is made by one function, `swift_target` in `frameworks/Backports/src/Swift/xmake.lua`.
It sets the kind, the swift rule, the optimisation, and `swift.cxx_interop` to `off`. A module built with C++ interoperability
cannot be imported by a program that does not enable it, so every target must keep `off`.

`swift_target` also gives each static target `-module-link-name <target name>`. The importing object then records `-l<name>` as
an autolink entry, and the linker takes the archive from the `-L` folder. Without the flag a program that imports the module
links the framework and not the archive. The `swift_backports_tests` `linkname` test fails for a static target whose
`swift.flags` do not name it.

## Names the device already exports

A backport of a name that the release already exports would replace the release's own. Two lists answer whether a name is
exported, and neither needs source in `src/`:

- A class member that the release implements and the SDK marks later is in `frameworks/Backports/tools/device-members.txt`,
  which `frameworks/Backports/tools/device_members.lua` writes from the release's dyld inventory. The reader in
  `lowered.lua` (`device_members_in`) reads `API_AVAILABLE`, `__IPHONE_x_y`, `NS_AVAILABLE(x_y, z_w)` and `NS_AVAILABLE_IOS(z_w)`.
  `toolchain/tests/addon/lowered_device_macros_test.lua` checks these forms.
- A C function has no inventory entry, so a record in `MEMBERS` of `lowered.lua` names the exact header text to change. For
  example `CGPathCreateWithRoundedRect` and `CGPathAddRoundedRect` are records there: the SDK marks both iOS 7, and CoreGraphics
  exports both on iOS 6.

## The runtime's Swift overlays are built against the lowered headers

`swift-runtime` builds its Swift overlays from two checkouts. It lowers the Swift text of some of them
(`lower_swift_overlay_folder` in `lowered.lua`): Foundation, and AVFoundation.

The overlay's Swift methods are matched to implemented selectors by the name the overlay gives them. `swift_base` derives the
name from the selector. `SWIFT_OVERLAY_NAMES` names the `Calendar` methods that the derivation misses (for example
`dateComponents(in:from:)` and `nextDate(after:matching:matchingPolicy:...)`), and `lowered_by` also reads `public mutating func`.
The match is by name, so an overload that shares a lowered name is lowered with it. A method whose signature names
`DateInterval` is lowered only when `DateInterval` itself is implemented (`names_unlowered_type`;
`frameworks/Backports/tests/lowering_test.lua` has the three weekend overloads).

The CoreGraphics overlay is built against the lowered headers, so `CGMutablePath.addRoundedRect(in:cornerWidth:cornerHeight:transform:)`
carries no `@available`. The `@end` at the front of a doc comment's `@endcode` does not end an `@interface`: `block_end_of` ends a
block only at the word `@end` (`toolchain/tests/addon/lowered_doc_comment_test.lua`).

## Availability behind a preprocessor conditional

- A property followed by `#if` lines that hold a macro, then `API_AVAILABLE(...)`, is named by `property_name`, which drops the
  directive lines first.
- A declaration that ends inside an `#if` branch is read on to the `#endif` that closes the conditional
  (`declaration_end`). It is used for the members of an `@interface` and of an `@protocol` in `lowering_of`;
  `device_members_in` still ends at the first `;`.

`frameworks/Backports/tests/lowering_test.lua` has a sample of each (`SampleGated`, `SampleBranched`).

A member that a class implements is lowered where that class declares it. A subclass that declares it again keeps its own
availability, so the subclass needs an `@implementation` of its own for the member. `AVAssetTrackFrameDuration7.m` has one for
`AVCompositionTrack`, which is a real implementation and not a forwarder.

## A framework's own availability macro

The lowering recognises an availability annotation by its macro: a name that holds `AVAILABLE`, or a `DEPRECATED` macro that
names a release later than the device's. `MediaPlayer` annotates with `MP_API(ios(7.1), ...)`, which `MediaPlayerDefines.h`
defines as `__API_AVAILABLE(__VA_ARGS__) _MP_VISIBLE`.

`region_markers(sdk)` reads every function-like macro of an SDK header that wraps `API_AVAILABLE(__VA_ARGS__)` or
`__API_AVAILABLE(__VA_ARGS__)`, and keeps the names in `markers.annotations`. `lowering_of`, the typedef scan and the protocol
scan take that set. `frameworks/Backports/tests/lowering_test.lua` checks that `MP_API` is in the set and that a class which
Backports implement loses the macro.

## Enumerations the SDK does not freeze

The overlays mark the enumerations that the SDK does not freeze with `@nonexhaustive`. `toolchain/tests/addon/overlay_enums_test.lua`
finds them by comparing each overlay module with the SDK's through `swift-api-digester`, and compiles a client of each.

The type checker honours `@nonexhaustive`, but SIL generation decides whether a `default` is reachable, so a `default` after every
case still draws a diagnostic there. Until the compiler honours the attribute, `PresentationIntent.Kind` in
`toolchain/src/swift-runtime/overlay/Foundation/PresentationIntent.swift` has one more case, `_nonfrozen`, marked
`@available(*, unavailable)`. No code can name it, and a `default` compiles without a diagnostic.

## Limit: a word that only a comment contains

`lowering_of` lowers the statement around every occurrence of an implemented C function or global, and it counts an
occurrence inside a comment. The `@interface` and `@protocol` scans skip comments; the scan for function and global names
does not. A header comment that names one of those functions or globals therefore lowers the declaration beside it, although
nothing implements that declaration. That declaration loses its availability.
