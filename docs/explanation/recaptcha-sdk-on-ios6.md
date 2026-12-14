# Google reCAPTCHA Enterprise SDK on iOS 6 (armv7)

Telegram for armv7 on iOS 6.1.3 signs in by phone number. When the server answers `RECAPTCHA_CHECK_<method>__<siteKey>`,
the client needs a token from Google's reCAPTCHA Enterprise iOS SDK, and the token must come from the original SDK
running in the app on the device. The stand-in package `telegram-build/bazel/packages/third-party/recaptcha` (UIWebView
plus the web `enterprise.js`) does not give the server an accepted token.

The route: the SDK's arm64 object code is translated by the recompiler ([`docs/explanation/`](https://github.com/revenant-ios/recompiler/tree/main/docs/explanation)) and runs in a
helper process of its own. The design is in [the helper design](recaptcha-helper-process.md), the app side's rules in
[the helper contract](https://github.com/revenant-ios/recompiler/blob/main/docs/reference/recaptcha-helper.md), the remaining engineering blocks in
[the work split](recaptcha-work-split.md). The SDK is not run off the device (App Attest keys are bound to the device,
and the simulator has no App Attest), and its protocol is not re-implemented.

## Input

- Read in place from the Telegram checkout, never copied into this repository:
  `build/bazel/third-party/recaptcha/RecaptchaEnterprise.xcframework/ios-arm64_arm64e/RecaptchaEnterprise.framework/RecaptchaEnterprise`,
  a static archive (`ar`) with arm64 and arm64e slices.
- Extract the arm64 slice with `lipo -thin arm64` into the private cache. Derived files (translated objects, lifted IR,
  listings, scratch) are not committed to any repository.
- The framework: `MinimumOSVersion` 15.0, built with the iOS 26.2 SDK, Swift 6.2.3. The `.swiftmodule` is a directory
  with `arm64.swiftinterface` and `arm64e.swiftinterface` (library evolution, Swift 6) and no binary `.swiftmodule`.
  The framework has a privacy manifest and no licence file.
- Tools: `ar`, `lipo`, `nm`, `strings`, `swift-demangle`, `llvm-objdump --macho -d` (Apple's Command Line Tools).

## The SDK

- Global definitions: 11,182 lines of `nm -gU`, 7,991 unique names. The archive has 319 object members.
- Public module API, demangled: `Recaptcha` (`fetchClient(withSiteKey:completion:)`, `getClient(withSiteKey:completion:)`,
  `getClient(withSiteKey:withTimeout:completion:)`, `getClient(siteKey:completionHandler:)`, async `fetchClient(withSiteKey:)`);
  `RecaptchaClient` (`execute(withAction:completion:)`, `execute(withAction:withTimeout:completion:)`,
  `execute(_:completionHandler:)`, async `execute(withAction:withTimeout:)`); `RecaptchaAction`, `RecaptchaActionType`
  (login, signup, other), `RecaptchaToken` (`recaptchaToken`), `RecaptchaError` (an `NSError` subclass),
  `RecaptchaErrorCode`, `RecaptchaConstant`.
- Internal types have obfuscated names. The protobuf runtime (`RCAx_GPB*`) is compiled into the archive, so it is not an
  external dependency.
- Call graph method: a breadth-first walk over the `bl`, `b` and `adrp` references of the disassembly, from the entry
  points `execute` (both completion overloads and async), `fetchClient` and `getClient`. It does not follow indirect calls
  (`blr`, protocol witness tables, closures held in data), so the reached sets are lower bounds. From these entry points
  186 functions are reached.

## Instructions

Base ARMv8.0 integer code; `ldar`/`stlr`; 87 exclusive pairs (`ldaxr`/`stlxr`). No LSE atomics, no pointer
authentication, no `svc`, no `mrs`, no `dc zva`. NEON use is minor. Traps: `brk` (904 sites) and `udf` (45 sites) must
lower to traps. The recompiler makes the exclusive forms atomic (the `llsc` and `llscpair` checks in
[the corpus reference](https://github.com/revenant-ios/recompiler/blob/main/docs/reference/corpus.md)).

## Imports

Reached from the entry points (lower bound), and external in the whole archive:

| Group | Reached | External, whole archive | What it is |
| --- | --- | --- | --- |
| Objective-C classes and metaclasses | 9 | 42 | `DCAppAttestService`, `NSURLSession`, `NSURLSessionConfiguration`, `NSUserDefaults`, `NSLock`, `NSRecursiveLock`, `NSMutableDictionary`, `OS_dispatch_queue`, `OS_dispatch_source` |
| Swift Network | 9 | 11 | `NWPathMonitor`, `NWPath.Status` (reachability) |
| Swift CryptoKit | 8 | 25 | `SymmetricKey` |
| Swift Foundation | 7 | 100 | `Data` storage, bridging of `NSError` |
| Swift Dispatch | 8 | 15 | `DispatchTime`, `DispatchQoS` |
| Swift Concurrency runtime | 7 | 14 | `swift_task_*`, `swift_defaultActor_initialize` |
| Swift standard library | 84 | 255 | |
| C and system | | 615 | Keychain (`SecItemAdd`, `SecItemCopyMatching`, `SecItemDelete`, `kSecClassGenericPassword`, `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`), `___isPlatformVersionAtLeast`, `malloc_size`, `memcpy`, `memmove` |

The whole archive leaves 1,095 undefined names: 423 Swift names from other modules, 42 Objective-C classes and
metaclasses, 615 C and system names, one unnamed literal, and 14 link-time markers of Swift modules (`__swift_FORCE_LOAD_$_swiftUIKit`,
`…swiftMetal`, `…swiftQuartzCore`, `…swiftXPC`, and others). Whether reached code uses those modules is not verified.

Outside the static graph, in the module (reached through closures of task `RCcfz`): `WKWebView`,
`WKWebViewConfiguration`, `WKScriptMessageHandler`, `UIDevice`, CommonCrypto `CC_SHA256`. Script-message handler name:
`recaptcha.mobile`. Endpoints in the strings: `https://www.recaptcha.net/recaptcha` and a gstatic `verify_key` URL.

Not recovered from the binary: the request path below the base URL, the request body, and the protobuf field names.
The fields that reach the server (bundle identifier, app version, key type) are therefore not established.

### What revenant provides

| Need | In this repository | Note |
| --- | --- | --- |
| Swift runtime, Concurrency, Dispatch overlay | `packages/s/swift-runtime/xmake.lua` (`swift`, `swiftCore`, `swift_Concurrency`, `swiftDarwin`, `swiftSynchronization`); the runtime's sources are the commit of `revenant-ios/swift` that `packages/s/swift-runtime/xmake.lua` pins (`fe26ad06`, Swift 6.4.0) | the arm64 overlay block is still open (work split, block A) |
| Network | `frameworks/Backports/src/Network/` (`NWPathMonitor.swift`, `NWConnection.swift`) | the overlay runs over `SCNetworkReachability` ([Swift overlays](backports-loading.md#swift-overlays)) |
| CryptoKit | `frameworks/Backports/src/CryptoKit/CryptoKit.swift`; `packages/s/swift-crypto` (`evolution` config) | |
| WKWebView and script messages | `frameworks/Backports/src/WebKit/WKWebView.m`; `WKUserContentController.m` | the engine: [WebKit architecture](webkit/architecture.md) |
| NSURLSession | `frameworks/Backports/src/Foundation/NSURLSession.m`, `NSURLSessionConfiguration.m` | `waitsForConnectivity` and `timeoutIntervalForResource` are synthesised |
| DeviceCheck and App Attest | `frameworks/Backports/src/DeviceCheck/DCAppAttestService.m` | `isSupported` returns NO; the three operations return the revenant unsupported error |
| Keychain, CommonCrypto | `frameworks/Backports/src/Security/`, `frameworks/Backports/src/CommonCrypto/` | individual calls not checked one by one |
| `NSProcessInfo.operatingSystemVersion` | `frameworks/Backports/src/Foundation/NSProcessInfo+OperatingSystemVersion.m` | |
| Frameworks iOS 6 lacks | the Telegram overlay (outside this repository) writes `REVENANT_WEAK_FRAMEWORKS`; a missing DeviceCheck or Network image is a weak import, and a revenant backport supplies its symbols | |

## Object model

A guest Swift object has an 8-byte `isa`; the host Objective-C runtime is 32-bit. Classes with a host ancestor
(`NSObject`, `NSError`, `NSOperation`) are translated as twin pairs: the guest's own class and a host-layout class that
the host sees (see [how the recompiler works](https://github.com/revenant-ios/recompiler/blob/main/docs/explanation/how-it-works.md#classes-the-swift-runtime-lays-out)).
The recompiler's `--swift-host-ancestors` option (`XL_SWIFT_HOST_ANCESTORS=1` in [`recompiler/tools/translate.lua`](https://github.com/revenant-ios/recompiler/blob/main/tools/translate.lua))
turns this on; the SDK has 13 Swift classes with a host ancestor. The guest runtime's raw `isa` reads are patched to ask
`object_getClass` when the `isa` is not a class metadata pointer. [`recompiler/tests/swiftobjc`](https://github.com/revenant-ios/recompiler/tree/main/tests/swiftobjc) is the device check.

Not fixed (last run of the checks): `Mirror(reflecting:)`, `String(describing:)` of a struct, an enum or a class, and
`AnyCollection` fail in the guest `libswiftCore`. The failing paths look a type up by its mangled name
(`swift_getTypeByMangledNameInContext`); user-defined generic classes and `_ContiguousArrayStorage<Int8>` work. Also
`String(describing: PureSwift.self)` of a pure Swift class aborts in `_swift_release_dealloc` (the object's `destroy` slot
is zero).

## Exceptions

The archive has 14 Objective-C catch sites (`objc_begin_catch`) and 15 `__Unwind_Resume` sites. With the 319 objects in one
image, `xlate` turns 349 call sites in 60 functions into calls that unwind to 54 landing pads, and leaves none as a plain
call. The landing pads name the host personality. Swift `throws` is not affected: `swift_willThrow` and `swift_errorRetain`
are ordinary returns. The `exceptions` and `libexceptions` checks in [the corpus reference](https://github.com/revenant-ios/recompiler/blob/main/docs/reference/corpus.md)
cover the mechanism.

## App Attest and the token

- On iOS 6 the revenant DeviceCheck backport says `isSupported == NO`. The SDK keeps the flag and has a second,
  error-returning provider class (`RCfqf`) that conforms to the same protocol.
- The code that chooses between the two providers, and the code that reads the flag, is reached through protocol witness
  tables, which the static graph does not follow. Their consumer is not traced.
- Google's public documentation for the iOS SDK says the app's minimum is iOS 15, that reCAPTCHA uses App Attest in its
  detection engine, and that a token is returned "if the integration is successful". It does not say what happens on
  unsupported devices.

Open: what the SDK does with `isSupported == NO` and with the provider's error; whether a token comes back on this path;
whether Google's server accepts it for the site key in use. Tracing the witness calls, or observing at run time, answers
the first. A token test needs a site key: Telegram's (its value is not in the sources; it arrives in the server's 403 for a
sign-in request, which is an account action and is not part of the tests), or a Google reCAPTCHA Enterprise testing key
created in a Google Cloud project. Either sends requests to Google.

## Telegram's call pattern

Telegram-iOS at release tag `release-13.0.0`:

- `submodules/TelegramUI/Sources/AppDelegate.swift`, lines 613 to 660: `Recaptcha.fetchClient(withSiteKey:)` once per site
  key, cached as promises; `execute(withAction:)` runs only for method `signup` (`RecaptchaAction.signup`); any other
  method gives a nil token.
- `submodules/TelegramCore/Sources/Network/Network.swift`, lines 634 to 641: the token is awaited with a 15-second timeout,
  which yields `RECAPTCHA_TIMEOUT`.
- `submodules/MTProtoRustEngine/Sources/MTProtoRustEngine/RustNetworkSession.swift`, lines 775 to 777: the same check in
  the Rust engine's branch.

## Licence

- The input is the xcframework that the Telegram repository carries. It is read locally and not redistributed.
- The GitHub repository `GoogleCloudPlatform/recaptcha-enterprise-mobile-sdk` is under Apache-2.0. Its LICENSE, section 4,
  allows redistribution with notices, and section 4(b) requires modified files to carry notices. It has no clause on
  reverse engineering or decompiling.
- The framework has no licence file, so that its terms equal the repository's is an inference. The owner confirms it.
- This section is an engineering reading of the licence text, not legal advice.

## Open

1. The site key for the device token test (the owner's choice; see above).
2. The licence of the xcframework binary (see Licence).
3. The consumer of `isSupported` and the provider choice (see App Attest and the token).
4. Whether the translated SDK completes `execute` on the device with a non-empty token.
5. Coverage of the Swift overlays (Network, CryptoKit, Foundation internals, Concurrency): the 1,095-name diff against the
   built libraries needs the built packages and is not run here.
6. The arm64 overlays and their guest images (work split, block A) and the CryptoKit and Network images (block B).
7. An armv7 copy of `arm64.swiftinterface` for the Telegram compile, with the target changed; not compiled for armv7.
8. Resident memory on the path that returns a token, and with the media panel open in Telegram.
9. Mirror and `AnyCollection` in the guest `libswiftCore` (see Object model).
10. Dead-stripping the unused part of the guest `libswiftCore`: a download-size question, not a resident-memory one.
