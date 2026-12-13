# Backports

Lists every iOS SDK member that exists on iOS, emits a skeleton with a stub for each one `frameworks/Backports/src/` does not implement (a
stub is used only where the system lacks the member), and counts how many are implemented and how many are unavailable
on iOS. Paths are relative to the repository root.

## Scope

Every member of every iOS SDK framework is a candidate. The generator stubs a member when it exists on iOS. A member is
left out, counted as `unavailable on iOS` and never stubbed, when the header marks it unavailable on iOS
(`API_UNAVAILABLE(ios)`), when its class is unavailable on iOS, or when its introduction is before the first iPhone OS
release (2.0). No target release appears in the generator, its facts or its names. Whether the system's member or the
library's is used is decided at load or at first call, the same way on every release.

## Facts

- ObjC and C: the umbrella header is run through `clang -Xclang -ast-dump` as text and streamed. `AvailabilityAttr`
  gives the introduction. A redeclaration prints a `prev <address>` pair before the name; the parser drops it, so a
  class, protocol or function is never named `prev`. Each row has a `flags` column of space-separated words:
  `unavailable` for a class, method or property that the header marks unavailable on iOS (`API_UNAVAILABLE(ios)`,
  `NS_UNAVAILABLE`, or `__attribute__((unavailable))`), `nonruntime` for a protocol marked
  `objc_non_runtime_protocol`, and for a property `class` (a class property) and `getter:<selector>` (a custom getter).
  An unavailable row gets no stub. When two declarations of one member disagree, the member is unavailable if either
  says so; the protocol flags carry `unavailable` as well.
- Swift: `swift-api-digester -dump-sdk -swift-only` writes JSON, with one module cache shared by all frameworks.
- `constant_intros.tsv` (the introduction and kind of every extern constant and enum constant of the SDK, in
  `<cache>/backports/<sdk version>-<key>/`) is made by four shard processes (`facts.lua constant-intros`), each dumping
  every fourth umbrella header. The parent merges their summaries in framework order (the first introduction wins, a
  name with none keeps the kind of its last occurrence), so the file is the same for any number of shards
  (`frameworks/Backports/tests/facts_parallel_test.lua`).
- Each framework is one TSV in `<cache>/backports/<sdk version>-<key>/`. Four shards run in parallel under `/bin/sh`.
  The key is a hash of: the SDK's content (relative path and sha256 of every file, links by target; not the folder it
  lies in), `frameworks/Backports/tools/ast.lua`, `facts.lua`, `public.lua` and `sdk.lua`, and the two tools the facts
  run (the `--version` text of `/usr/bin/clang`, and the size and sha256 of the `swift-api-digester` that `xcrun`
  finds). A change to `generate.lua`, `skeleton.lua` or `markers.lua` does not move the key. `sdk.lua` checks that the
  four key files import no module the key does not cover, call `import` without parentheses or through an alias, or
  load code with `dofile`, `loadfile`, `load`, `require` or `includes` (`facts_import_problems`). The check reads the
  source text; it is a guard against an edit, not a proof about every way Lua can load code. The rows hold no path.
  `frameworks/Backports/tests/facts_key_test.lua` extracts one fixture SDK in two homes and compares the bytes.

## Skeleton

`build/generated/backports/skeleton/` holds `revenant_backports.h`, `registrar.m`, and per framework one `<N>.m`. C
functions are compiled as Objective-C with the rest of the framework, because their parameter types come from the
umbrella header; there is no `<N>.c`.

- Each member that exists on iOS gets a stub that aborts with its name, for example
  `not implemented: -[NSUUID UUIDString]`. The skeleton does not read `frameworks/Backports/src/` for members: a stub is inert wherever
  `frameworks/Backports/src/` implements its member.
- Classes: each class that exists on iOS and that `frameworks/Backports/src/` does not implement gets `REVENANT_ALIAS_OF(X, Super)` in its
  framework's `<N>.m`, so `_OBJC_CLASS_$_X` and `_OBJC_METACLASS_$_X` are aliases of `RevenantX`
  (`frameworks/Backports/src/revenant_alias.h`). The proxy forwards to the system's `X` when there is one. `frameworks/Backports/src/` is
  read with `grep` for the names it implements: `@implementation X`, `REVENANT_ALIAS(X)` and `REVENANT_ALIAS_OF(X, ...)`,
  and any name passed first to an upper-case macro (such as `REVENANT_AX_MATH_EXPRESSIONS_ONLY(X)`, which can expand to
  `@implementation X`). A class is then never defined twice in a library. A name that is only passed to a macro is not
  seen; that class has no proxy, and `status.txt` shows it as not reachable. A class unavailable on iOS gets no proxy,
  and a proxy whose superclass is unavailable on iOS inherits from `NSObject`.
- ObjC methods and properties are added by `revenant_backports_register` with `class_addMethod`, only when the class does
  not already respond to the selector, so the system's implementation wins, as in `attach.c`. The class is `X` when the
  runtime has it, otherwise `RevenantX`. No class is created at run time.
- Protocols: each protocol that exists on iOS and is not marked `objc_non_runtime_protocol` is referenced with
  `@protocol` from the constructor, so the image registers it and `NSProtocolFromString` finds it. Clang gives every
  image a private copy of a header protocol (`weak private external`), so an app links an absent protocol without any
  library export.
- Global variables: a definition `__typeof_unqual__(revenant_type_X) revenant_global_X __asm__("_X") = {0};`, weak when
  `frameworks/Backports/src/` does not implement `X` and strong when it does, after `typedef TYPE revenant_type_X;`. `TYPE` is the type text
  the facts carry, without the `extern` and the `*_EXTERN` and `*_EXPORT` macros in front of it. The unqualified type
  removes a top-level `const`, including one hidden behind a typedef: a const definition would sit in `__TEXT,__const`,
  and the load constructor would write into read-only memory.
  - A global that the iOS 6.1.3 release exports from an SDK framework that the SDK lists in an image gets no storage.
    `frameworks/Backports/tools/device-globals.txt` lists each one with its image (written by `generate.lua device-globals` from that
    release's dyld cache). The skeleton links that image (`-Wl,-weak_framework,NAME` or `-Wl,-weak_library,PATH`, plus
    `-Wl,-U,_X` where the SDK's stub does not list `X`), so in-library references bind to the system's `X` at dyld bind
    time, before any `+load` or constructor.
  - Every other global is copied: `revenant_backports_global` copies the value of the system's `X` into the storage when
    the image that exports `X` has it (`dlopen` of that image, then `dlsym`). The copy is filled by a constructor, so a
    `+load` must not read a copied global. `frameworks/Backports/tests/device_globals_test.lua` enforces this for every
    library.
  - A global exported only from a private framework that the SDK has no stub for (`ASErrorDomain`, the ImageCapture and
    ColorSync constants, `kJSClassDefinitionEmpty`) stays a copy. A global the device exports from an SDK framework that
    the SDK lists in no image (`frameworks/Backports/tools/device-unlisted.txt`) keeps its storage and its export.
  - When the system has no `X`, an Objective-C global keeps a missing-value object that aborts on use, and a scalar stays
    zero. A global array has no size the copy can use, so it is not copied; `status` counts it as `not copied`.
  - Source that names a global through `BACKPORT_IMPL(X)` uses the library's own fallback, `__revenant_fb_X`, not the
    public symbol. A device global is read by its plain name, which dyld binds to the OS image.
    `frameworks/Backports/tests/device_reads_test.lua` checks the list of 32 names: no expression reads through the macro,
    and no built library defines one of them.
- C functions: a typed forwarder with the signature's parameter types, `RET revenant_c_N(params) __asm__("_X")`, weak when
  the stub is inert and strong when `frameworks/Backports/src/` implements `X`, so a consumer that links the SDK's framework and the backport
  binds the backport's `X` in link order. Its first call resolves `X` with `revenant_backports_c_target`, in the image
  that exports it: the install name of the `.tbd` that lists `X`, or the framework binary of its header when no `.tbd`
  lists it. When the system has `X`, the forwarder tail-calls it with the same arguments. When the system does not, the
  forwarder aborts naming the member, as a stub does. A variadic function, or a signature the generator cannot split
  into a return type and parameter types, gets no stub: the count `not stubbed` names it, and an app that calls it
  fails to link. The assembly trampolines of such functions follow the same rule: a trampoline `frameworks/Backports/src/` implements is a
  strong definition, and a stub is weak.
- Swift function stubs are weak definitions bound to the mangled symbol, so the strong definition in `frameworks/Backports/src/` wins at link
  time within a library. They have no forwarder (see Limits).
- A C function or global that `frameworks/Backports/src/` implements is compiled from `frameworks/Backports/src/`: its strong definition wins at link time, so the
  system's member is not used there (see Limits). A global the release exports is the exception: it is not compiled as
  storage, and in-library references bind to the system's `X`.

## Implemented count

The implemented members are the symbols of the objects that `frameworks/Backports/src/<Framework>` compiles to, read from `build/.objs` with
`nm` (classes, C functions, global variables) and the same `nm` listing for methods (with their class or category and
selector). A property counts when its getter is implemented: the custom selector when the header gives one, and a class
property's getter is a class method. A method of a `Revenant<Name>` proxy counts for `Name` when `frameworks/Backports/src/` implements it on
the proxy. `-init` counts as implemented, because a class that does not implement it inherits `NSObject`'s, which every
proxy inherits too.

- Swift: a `$s` symbol that the objects define (any letter but `U`) implements the Swift member with that mangled symbol.
  The Backports libraries are armv7 and compile only `.m`, `.mm` and `.c`, so no Swift object is built and the Swift
  count reads zero. The stock Swift compiler refuses an iOS 6 deployment target, so an armv7 Swift build needs the
  revenant `swift` package, which this job does not build. `frameworks/SwiftUI` and `frameworks/Combine` are separate
  components, and their symbols are not counted.
- Protocols: a protocol counts as implemented when a source under `frameworks/Backports/src/` defines it, meaning a `@protocol Name` line with
  no `;` after the name. The rule reads the sources, not the objects, because clang gives every image a private copy of
  each protocol a translation unit references.
- Reachable: a member is reachable when a library exports its symbol (a class's `_OBJC_CLASS_$_`, a C function, a global,
  a Swift stub), or when a library's ObjC metadata has the method (a proxy's methods count for its class). A property
  counts when its getter is reachable. Protocols are not counted in reachable: the libraries register them by name, which
  the export check cannot see.

## Commands

- `./xmakew l -P . frameworks/Backports/tools/generate.lua`: the facts (cached per SDK content and the digest of the facts
  files) and the skeleton of every framework. The configure of the component runs it once; its last line counts the
  members that exist on iOS and are not stubbed (`unavailable on iOS`), the globals not copied and the C functions not
  stubbed.
- `grep 'timing:'` on the log of a configure, a build or a package install: one `timing: <phase>: <seconds> s` line per
  phase.
- `./xmakew l -P . frameworks/Backports/tools/exports.lua [libdir] [report]`: after a build, reads the objects in
  `build/.objs` and the dylibs in `build/iphoneos/armv7/release` once each, checks every key of the objects against them,
  and writes `exports.txt` (per kind: implemented, exported once, missing, duplicated, not public; then the missing,
  duplicated and not public lines) and `status.txt` (`implemented X of Y, reachable Z of W` per framework) beside
  `report`. It fails when a public symbol or method is missing, or when two libraries export the same class, function,
  global or method.
- `./xmakew l -P . frameworks/Backports/tests/backports_test.lua`: fixture test.
- `./xmakew build -P . BackportsProbe` then `./xmakew l -P . frameworks/Backports/tools/probe.lua build/iphoneos/armv7/release/BackportsProbe`:
  links `frameworks/Backports/tests/probe/probe.m` for armv7 against the libraries. The probe uses an absent class and its
  class method, an absent protocol, and an absent C global, all through the 26.2 headers, and does not link HealthKit. The
  checker prints `otool -L` and fails unless every load command is a Backports library or a library or framework iOS 6
  has.
- `./xmakew f -P . -p iphoneos -a armv7 --component=Backports` then `./xmakew build -P . FoundationBackports`: one shared
  library per library, `lib<Name>.dylib` with its install name under `/private/var/revenant/lib/org.revenant.backports`. Each
  compiles `frameworks/Backports/src/<Framework>`, `frameworks/Backports/src/attach.c` and the skeleton of its framework. The build's deployment target is the only
  minimum, with no bands. The component option configures only this component and what it needs; the build reads the
  iOS 26.2 SDK.
- `REVENANT_GEN_SDK=<iPhoneOS SDK folder>` overrides the SDK the toolchain resolves.

## Public symbols

A key is public when the SDK both declares it and exports it: a class, C function, global or method declared in a
framework's headers (from the clang AST, as the facts are), and for classes, functions and globals, also exported by a
framework's `.tbd` (`frameworks/Backports/tools/public.lua`). Methods are public through the headers alone. A key that is
not public is counted and does not fail the check, and each class that is not public is listed.

- `__NSConcreteUUID` is the one class the report lists as not public among the Foundation keys of the objects. The
  iOS 26.2 SDK's `Foundation.tbd` exports `_OBJC_CLASS_$___NSConcreteUUID`, but no Foundation header declares it. The
  iOS 6.1.3 shared cache, read with `toolchain/modules/apple/dyld.lua` (`exported_by`), does not export it from
  Foundation. The backport owes no export for it.
- `CABackdropLayer` is the one private class the backports define. No SDK header declares it and no `.tbd` exports it, so
  the report has no key for it. `frameworks/Backports/src/UIKit/CABackdropLayer.m` provides it because consumer code looks it up by name
  (`NSClassFromString`) and draws nothing when it is missing. It follows the alias rule below, so a system that has the
  class keeps its own. The surface and the cost are in `docs/reference/backports/UIKit/CABackdropLayer.md`.
- The backports define two private members, which no SDK header declares: `isPhotoFormat` of a capture format
  (`frameworks/Backports/src/AVFoundation/AVCaptureDeviceFormat+PhotoFormat7.m`, see `docs/reference/backports/AVFoundation/README.md`) and the
  property `contentsMultiplyColor` (`frameworks/Backports/src/UIKit/CALayer+ContentsMultiplyColor.m`), which adds its accessors to `CALayer` as
  category methods, so a system that has the property keeps its own. The behaviour it follows is in
  `docs/reference/backports/UIKit/ContentsMultiplyColor.md`.
- Methods of a `Revenant<Name>` proxy count as methods of `Name` when the library also exports `_OBJC_CLASS_$_<Name>`: the
  alias makes the proxy the class at run time (`revenant_alias.h`).
- `NSUUID`, `NSProgress` and `NSJSONSerialization` are not defined twice. Each publishes through `revenant_alias.h`, so the
  system class answers wherever it exists, and their methods are category methods that the loader adds only where the
  system lacks the selector. `NSJSONSerialization.m` probes the system method once, in a constructor, for each option
  bit it may need to wrap: unescaped slashes, sorted keys, JSON5 reading, and top-level dictionary reading. A probe that
  fails installs the wrapper for that bit only, and the wrapper hands every other option to the system method. A probe
  answers yes when the system method is absent, because the category method is then the implementation.

Methods are read from the libraries with `toolchain/modules/apple/objc.lua` (`binary_inventory`), which folds categories
into their class, and from the objects with `nm`, which lists each method implementation as `-[Class sel]` or `+[Class sel]`.

## Limits

- Swift types, variables and protocols are counted but not stubbed. The skeleton emits no protocol objects: a protocol
  that `frameworks/Backports/src/` defines is registered at load only when its file uses it, because clang emits a protocol's metadata only in
  a translation unit that references it. Each such file ends with `revenantEmitProtocols`, which takes `@protocol` of
  every protocol the file defines (`frameworks/Backports/src/UIKit/QuartzCoreProtocols10.m`, `frameworks/Backports/src/HomeKit/HMHomeDelegateProtocols8_0.m`,
  `frameworks/Backports/src/Foundation/NSURLSessionStreamTask9.m`). `frameworks/Backports/tests/QuartzCore/protocols_test.m` checks the
  metadata on the host.
- Subframeworks and enum constants are excluded. ObjC type encodings are empty.
- Shadowing: a C function or global that `frameworks/Backports/src/` implements is linked from `frameworks/Backports/src/`, so on iOS 7 and later the system's
  member is not used there; moving `frameworks/Backports/src/`'s definition under another name needs an object-level rename, which is not
  built. The generator does not stub such a member: `implemented_names` reads the function and constant definitions in
  `frameworks/Backports/src/` by text and skips the stub for each one it finds. The text scan misses definitions that a macro generates, that
  begin with `__attribute__`, or that declare a global without `const`; for those the stub stays, and the library links
  `frameworks/Backports/src/`'s strong definition, so the stub is dead there. The build reports the count of such stubs, and no two libraries
  export one symbol (`duplicated 0`).
- A global is copied once, when the library loads, so a system value that changes later is not seen.
- A Swift function stub is linked with the library and has no forwarder, so on iOS 7 and later it shadows the system's
  Swift symbol.
- A variadic C function is not stubbed (the count `not stubbed` names them), so an app that calls one fails to link.
- A Swift member that is unavailable on iOS is not detected: the digester's JSON carries `intro_iOS` and `declAttributes`
  but no iOS-unavailable marker, so the Swift stubs cover every Swift symbol the SDK declares.

## Open gaps

Partly backported. Each of these builds, and the part it does not cover is missing from the module, so a program that uses
it fails to compile against the backport rather than running with a fake:

- `UniformTypeIdentifiers` (`swiftUniformTypeIdentifiers`, wrapper `revenant@uniformtypeidentifiers`): `UTType` with its
  standard constants, conformance, supertypes, tags, extension and MIME lookups, the `URL` helpers, and the bridging of
  `UTType` to the Objective-C class `UTTypeReference`, which the `[UTType]` parameters of `UIDocumentPickerViewController`
  and `UIDocumentBrowserViewController` need. The dylib depends on `libUIKitBackports.dylib` at run time (the link takes a
  stub generated from `frameworks/Backports/src/Swift/uti_stub.lua`). Missing: the `NSItemProvider` extension (an iOS 8
  class) and `URLResourceValues.contentType`. `JSONEncoder` writes the identifier as a string, where the SDK writes an
  object with an internal index, so the bytes differ; decoding accepts both. The checks are in
  `frameworks/Backports/tests/UniformTypeIdentifiers/main.swift`.
- `CryptoKit` (`swiftCryptoKit`, wrapper `revenant@cryptokit`): the CryptoKit module of the iOS 26.2 SDK over `swift-crypto`
  5.0.1 (`revenant@swift-crypto`, built for iOS 6.0). Its random bytes come from `SecRandomCopyBytes` and its PEM base64 is
  pure Swift, so no iOS 7 API is called; the module re-exports `Crypto` and adds the nested `PublicKey` typealiases the SDK
  declares. Not covered: `CorecryptoCurveType`; the Secure Enclave (`SecureEnclave` and its `P256`, `MLKEM768`,
  `MLKEM1024`, `MLDSA65` and `MLDSA87` namespaces, their private key types and `PublicKey` typealiases, with their members,
  `SecureEnclave.isAvailable` and `SecureEnclave.P256.KeyAgreement.PrivateKey.sharedSecretFromKeyAgreement`, which the
  device does not have); and the `allCases` of `HPKE.KDF` and `HPKE.AEAD`. `frameworks/Backports/tests/CryptoKit/main.swift`
  holds the known-answer checks. `frameworks/Backports/tests/cryptokit_test.lua` runs them against the SDK's CryptoKit on
  the host, and `frameworks/Backports/tests/cryptokit_coverage_test.lua` pins the uncovered list; it reads the
  swiftinterface and the swift-crypto sources from `REVENANT_CRYPTOKIT_SWIFTINTERFACE` and `REVENANT_SWIFT_CRYPTO_SOURCES`,
  and is not in the repository's test run.
- `NaturalLanguage` (`NLLanguageRecognizer`, `NLTokenizer` and the `NLLanguage` constants in `frameworks/Backports/src/Foundation`): the
  dominant language and the tokens match the host on `frameworks/Backports/tests/NaturalLanguage/main.m`.
  `languageHypothesesWithMaximum:` and its probabilities are word-count shares, not Apple's model, and that test does not
  compare them.
- `UserNotifications` (`frameworks/Backports/src/UserNotifications`, library `UserNotificationsBackports`): the center delivers over
  `UILocalNotification`, and the delivered-notification calls answer an empty list, because iOS 6 keeps no list of what it
  has shown. `frameworks/Backports/tests/uikit_test.lua` checks the members, and
  `frameworks/Backports/tests/user_notifications_test.lua` compares the value classes with the host framework and checks
  the trigger-to-date conversion.
- `PresentationIntent` (the swift-runtime Foundation overlay, `toolchain/src/swift-runtime/overlay/Foundation/PresentationIntent.swift`):
  the iOS 15 Swift view of `NSPresentationIntent`: the kinds, the components, equality, hashing and Codable. `as? PresentationIntent`
  reads the Backports object, and a value bridges back to it. The SDK declares only `intentKind` and `parentIntent` on the
  class, so the other properties are read by key; the Backports class implements them. Decoding rejects an empty
  `components` array, so untrusted JSON cannot reach the bridge; a value built with no components traps when it is
  bridged. `frameworks/Backports/tests/presentation_intent_test.lua` compares every chain of depth three with the host's Foundation. The file
  typechecks at an iOS 7 target against the lowered headers.
- `Locale.Language` (the swift-runtime Foundation overlay, `toolchain/src/swift-runtime/overlay/Foundation/LocaleLanguage.swift`):
  the iOS 16 Swift view of a locale's language: `Locale.Language` and its `Components`, `Locale.LanguageCode`,
  `Locale.Script`, `Locale.Region` and `Locale.MeasurementSystem`, and `Locale.language`, `region` and
  `measurementSystem`. A script that the identifier leaves out is inferred with ICU's `uloc_addLikelySubtags`, which the
  overlay opens from `/usr/lib/libicucore.dylib` with `dlopen`. Missing: `parent`, `hasCommonParent(with:)` and
  `systemLanguages`, and the rest of the iOS 16 `Locale` surface (`Collation`, `Currency`, `NumberingSystem` and the other
  members), which are not declared, so a use of them fails to compile. `frameworks/Backports/tests/locale_language_test.lua` compares the
  output with the host for the identifiers in `frameworks/Backports/tests/Foundation/locale_language/main.swift`, leaving out the `x-private`
  identifier, where the host and the overlay differ. The `uloc_addLikelySubtags` symbol is not yet checked on a device.
- `Date.formatted(date:time:)` and `Date.FormatStyle` (the swift-runtime Foundation overlay, `DateFormatStyle.swift`): the
  iOS 15 date and time styles, the `FormatStyle` protocol, `FormatStyleCapitalizationContext`, `formatted()` and
  `FormatStyle.dateTime`. The pattern is the best one for the style's skeleton in the locale and its calendar, asked from
  ICU's `udatpg_*`, which the overlay opens from `/usr/lib/libicucore.dylib`; `DateFormatter.dateFormat(fromTemplate:)` is
  the fallback. `frameworks/Backports/tests/date_format_style_test.lua` compares the output with the host's. Not declared: the field-by-field
  builders (`year()`, `month()` and the others) and `Date.VerbatimFormatStyle`.
- `AttributedString` markdown (the Foundation overlay, `AttributedStringMarkdown.swift`, over
  `frameworks/Backports/src/Foundation/NSAttributedStringMarkdown15.m`): `AttributedString(markdown:options:)`, `AttributedString.MarkdownParsingOptions`
  and `NSAttributedString(markdown:options:baseURL:)`. `frameworks/Backports/tests/attributed_string_markdown_test.lua` compares the Swift side
  with the host's; on the host that Swift side calls the host's own parser, so it does not test
  `NSAttributedStringMarkdown15.m`. The parser is `frameworks/Backports/src/Foundation/RevenantMarkdownParser.m`, a port of the cmark-gfm 0.29
  block and inline parser (tables, strikethrough, extended autolinks, the `^[...]` attribute group, and the HTML entity
  table generated by `frameworks/Backports/tools/markdown_entities.lua`) that follows the host's behaviour where Apple's fork
  differs from cmark. `NSAttributedStringMarkdown15.m` turns its tree into runs and presentation intents.
  `frameworks/Backports/tests/markdown_parser_oracle_test.lua` builds the parser on the host next to the host's own
  `NSAttributedString(markdown:)` and requires the two to agree on `frameworks/Backports/tests/device_probe/markdown_corpus.txt`, on
  `markdown_url_corpus.txt` (parser side only), on the short `<!--` strings, and on fuzzed sources. Behaviour that is a
  defect of cmark-gfm 0.29 or of Apple's fork is copied on purpose and listed in
  `docs/explanation/backports/floor-surfaces.md`. One difference is not the parser's: the URL object. iOS 6's `NSURL` is
  stricter than the host's and does not do its IDNA mapping, so some strings of `markdown_url_corpus.txt` give the same text
  and runs but a different `NSLink`, or none, on the device. The link destinations come from the `NSURL` backport
  (`revenant_url_reference`), so a space in a host shows as `%20`.
- `NSCalendar nextDateAfterDate:matchingComponents:options:` (`frameworks/Backports/src/Foundation/NSCalendar+Components.m`): the component search
  of the system, which `Calendar.nextDate(after:matching:matchingPolicy:repeatedTimePolicy:direction:)` uses.
  `frameworks/Backports/tests/Foundation/calendar_match_test.m` compares the answers with the host's for component shapes, option sets, zones
  and the instants around their transitions. Two answers of the host are not reproduced because they are defects, not
  rules: a backward weekday-ordinal search returns nil, and a backward day-of-month search that starts on a day with a
  repeated hour returns a date 28 years early. Components the walk does not model (era, week year, nanosecond, day of
  year, a quarter outside the Gregorian calendar) take the simpler path.
- `MKDirectionsRequest` iOS 7 options (`frameworks/Backports/src/MapKit/MKDirectionsRequest7.m`): `transportType`, `requestsAlternateRoutes`,
  `departureDate` and `arrivalDate`, kept per request in associated objects with the SDK defaults (any transport type, one
  route, no dates).
- `CMDeviceMotion.heading` (iOS 11; `RevenantMotionHeading.h`): the compass direction, clockwise from north, of the top of
  the device when it is closer to flat and of its back when it is closer to upright, from the attitude, and -1 unless the
  reference frame is one of the two north frames. A north frame needs the phone to move to calibrate, so the north-frame
  delivery is checked through the tag and the geometry on the host.
- `CoreText` `CTFontManagerCreateFontDescriptorsFromURL` (iOS 7; `revenant_CTFontManagerCreateFontDescriptorsFromURL` in
  `frameworks/Backports/src/CoreText/RevenantFontDescriptors.m`): the descriptor of the first font in the file at the URL, as one retained
  array, or NULL when the file is not a font. Swift reaches it through `@_silgen_name` in
  `frameworks/ReactNative/src/expo/RevenantFontBackport.swift`. Host test `CoreTextBackports_font_descriptors_test`.
- `Network` (`swiftNetwork`, wrapper `revenant@network`): `NWConnection` over TCP and UDP POSIX sockets on the queue it
  starts on, `NWPathMonitor` over `SCNetworkReachability`, and `NWEndpoint` with the address types. A refused TCP connect
  goes to `waiting`, as on iOS. `NWListener` accepts over BSD sockets and a dispatch source, and `NWProtocolTCP.Options`
  maps to `setsockopt`. `NWParameters` is a class, as on iOS, so a connection or listener sees later changes to
  `preferNoProxies` and `allowLocalEndpointReuse`. `NWParameters(tls:tcp:)` takes the TLS and TCP options with the SDK's
  defaults, so `NWParameters(tls: nil)` is plain TCP; a non-nil TLS option is applied to each connection, and a listener, or
  an accepted connection, whose TLS options have no server identity fails with `ENOTSUP`. A framer (`NWProtocolFramer`,
  `NWProtocolFramerImplementation`) frames the byte stream of one connection. `NWConnection.receiveMessage` returns one
  message at a time: a framed message carries the framer's `label` as its content context identifier and is complete, and a
  datagram carries `socket`, as macOS reports them in `frameworks/Backports/tests/Network/main.swift`. The host test does not compare an
  unframed stream message, so that path is not verified against macOS. `ContentContext.isFinal` is set on the TCP receive
  context; a sending context marked final does not write-close the socket yet, and neither does `isComplete` on plain TCP.
  `viabilityUpdateHandler` reports `true` when the connection becomes ready and `false` when a viable connection goes to
  `waiting` or `failed`; it follows the state rather than the path, so a route change under a ready connection is not
  reported, and cancelling does not report, as on iOS.
  - `import Network` re-exports `RevenantNetworkC`, a clang module that declares the `nw_*` C API used by the C seam of a
    consumer (`nw_connection_t`, `nw_error_t`, `nw_connection_state_t`, and the functions and
    `_nw_content_context_default_message` it uses), transcribed from the SDK's Network headers. Its `sec_protocol_options_*`
    declarations come from the SDK's `Security/SecProtocolOptions.h`, which it includes. Its module map and header are
    installed beside `Network.swiftmodule` in `lib/swift/iphoneos`. The functions are implemented in `libNetworkBackports`
    (`sec_protocol_options_*` in `libSecurityBackports`), and `_nw_content_context_default_message` is defined in
    `nw-default-context.c`. The module does not re-export the SDK's Network module, so a consumer's `llvm.linker.options` has
    no `-framework Network`, which iOS 6 does not have. Other parts of the C API are not declared.
  - Missing: the UDP option type, `NWBrowser` and the rest of the
    framework. `NWInterface.type` reads the interface name (`en` wifi, `pdp_ip` cellular, `lo` loopback), so it is an
    approximation. `NWPathMonitor` builds each `NWPath` from `SCNetworkReachability` (status, `isWWAN`), `getifaddrs`
    (interfaces), the `sysctl` `NET_RT_DUMP` route messages (gateways, and the interfaces that carry the default route), and
    `res_9_ninit` from `libresolv` (`supportsDNS` is `nscount > 0`; the resolver reads the configuration configd publishes
    through dnsinfo). Updates arrive on the queue `start(queue:)` names, and `cancel()` stops them; required and prohibited
    interface types filter the path. Against macOS it differs in three places: `bridge` interfaces appear only on macOS, the
    interface list has one duplicate entry whose cause is not yet known, and the prohibited-interface list semantics differ.
    `RadioType` (iOS 15) and `ethernetChannel` (macOS only) are not implemented.
  - Tests: `frameworks/Backports/tests/network_test.lua` compares the connection, path and endpoint results with the host on the same socket
    exchanges. `frameworks/Backports/tests/network_cseam_test.lua` compiles the C calls of the C seam against the SDK's Network module and,
    through `import Network`, against the backport, and checks that the backport's consumer has no `Network` framework link;
    it compiles the calls and does not run them.
  - TLS (`nw_connection.m`, C API): one SecureTransport path capped at TLS 1.2. It refuses verify and challenge blocks,
    client identities, PSK, OCSP, SCT, ciphersuites and ALPN with the matching OSStatus and a stderr line. The ciphersuite
    groups (`tls_ciphersuite_group_t`) expand to the lists in `protocol/SecProtocolHelper.m` and
    `protocol/SecProtocolInternal.h` of `apple-oss-distributions/Security`, read as facts into `NWProtocolTLS.swift`; the
    static PSK suites are never added, only `ECDHE-PSK-*`.
- `WidgetKit` (wrapper `revenant@widgetkit`): the timeline, its entries and reload policy, the provider context, the value
  types, the configurations and the four providers, the control types, the Dynamic Island types and `ActivityConfiguration`.
  Missing: the rows that need SwiftUI (the `EnvironmentValues` members, the two `ControlWidget*` constructors and the three
  `body` members) and the rows whose type belongs to another module, which the digester does not print. The seam is
  described in [WidgetKit](../../docs/reference/backports/WidgetKit/README.md) and its providers in
  [its providers](../../docs/reference/backports/WidgetKit/WidgetKit/Providers.md). The swift job builds the target and
  requires the wrapper.

WebKit (`frameworks/Backports/src/WebKit`, Objective-C, not a Swift wrapper): the `WK*` classes and protocols that the consumer's Swift uses on
armv7 are native. The page is hosted by the modern WebKit engine, not by `UIWebView`: `RevenantEngineHost` drives the
WebKit1 `WebView` of the `webkit-engine` package, which is loaded at runtime from `/private/var/revenant/lib/webkit-engine`
(`RevenantWebEngine.m`), so the library has no link-time dependency on the engine. Navigation policy goes through the
WebKit1 policy delegate and frame loads through the frame-load delegate. Page messages (`window.webkit.messageHandlers`)
arrive through the bridge URL that the policy delegate intercepts. The shim and the document-start `WKUserScript`s are
evaluated from `webView:didClearWindowObject:forFrame:` in the main frame. The UI, form and download delegates are not
wired yet: the UIKit delegate, the keyboard and the touch path are the next increment. Not run on a device: the `dlopen`
of the prefixed frameworks, the order of `didClearWindowObject` against page scripts and the tiling mode are unverified.
`WKSecurityOrigin` is not in the sources. `docs/explanation/backports-open-members.md` lists the open items.

The large members still open, with a design note for each, are in `docs/explanation/backports-open-members.md`.

`WidgetKit` and `WidgetCenter` are provided by the Swift overlay. `PassKitBackports` provides `PKPaymentNetworkAmex`,
`PKPaymentNetworkDiscover`, `PKPaymentNetworkMasterCard` and `PKPaymentNetworkVisa`.

## Compile-only declarations

`Translation` (`swiftTranslation`, wrapper `revenant@translation`) cannot be implemented, so it is not an open gap. The
framework asks the system for its translation service, and iOS 6 has none. The module declares the SDK's public surface and
behaves as a system without a service: `LanguageAvailability` reports no supported language and the `unsupported` status,
`TranslationSession` refuses each request with the error Apple's service names for what is missing, checked in this order:
`nothingToTranslate` for an empty text, `unsupportedTargetLanguage` for a session with no target, `unableToIdentifyLanguage`
for a session with no source, and `unsupportedLanguagePairing` for a pair. `translate`, `translate(batch:)`,
`translations(from:)` and `prepareTranslation` use this order, and `status(for:to:)` throws `nothingToTranslate` for an empty
text. `translationTask(_:action:)` and
`translationTask(source:target:action:)` run their action with a session whenever the configuration is set, and
`translationPresentation(isPresented:text:attachmentAnchor:arrowEdge:replacementAction:)` presents nothing: when
`isPresented` is true it writes one line to stderr and the system log, sets the binding to false, and never calls
`replacementAction`. Every declaration carries the SDK's availability (iOS 18.0 for the framework and `translationTask`,
iOS 17.4 for `translationPresentation`), so a use guarded by `#available` builds for armv7, and on iOS 6 the guard is false.
The SDK ships `Translation` for arm64e only, so an armv7 build has the View members only when this module is on its Swift
search path. `frameworks/Backports/tests/translation_test.lua` compares the public surface of `TranslationSession.swift` with
the SDK's `Translation` interface, compiles the shim for armv7, and checks that unguarded uses fail with the availability
error.

## Lowering gaps

These demand-map references are SDK declarations whose availability lowering belongs to
`toolchain/modules/apple/lowered.lua`:

- `Accelerate.kvImage420Yp8_Cb8_Cr8` and `Accelerate.kvImageARGB8888` are enum values used by a consumer's
  `OngoingCallContext.swift`.
- `Foundation.PresentationIntent` is the Swift overlay type used by a consumer's `BrowserMarkdown.swift`; the Objective-C
  `NSPresentationIntent` implementation is `frameworks/Backports/src/Foundation/NSPresentationIntent15.m`.

The Swift overlays below are built as targets of this component, and each builds only for an iOS its backport reaches.
Below that release the build refuses, and the wrapper package refuses on load, with "not yet backported". None of these is
a supported minimum: each closes when its backport makes it build at iOS 6.

- `swiftRealityFoundation` and `swiftRealityKit` below iOS 8: they load SceneKit, and the SceneKit members they import
  (`SCNHitTestResult`, `-[SCNView hitTest:options:]`, `+[SCNNode nodeWithGeometry:]`) are not backported yet. RealityKit's
  UIKit part is open too. [RealityFoundation below iOS 8](../../docs/reference/backports/RealityFoundation/SceneKit.md)
  says what brings them back.
- `MusicKit` (wrapper `revenant@musickit`): `frameworks/Backports/src/MusicKit/Catalog.swift` uses `URLQueryItem` with `queryItems`, which needs
  iOS 8. Its `URLComponents` use is exported by the backport's alias. Its build refuses with
  "not yet backported" before it compiles.
- `SwiftData` (wrapper `revenant@swift-data`): `frameworks/Backports/src/SwiftData/DefaultStore.swift` imports `FoundationEssentials`, which the
  iOS 6 SDK does not provide. Its build refuses with "not yet backported" before it compiles.

None of these is built or required by the swift job, and their wrappers refuse on load with the same message.
