# NSData base64 on iOS 6

iOS 7 added four public members to `NSData`: `base64EncodedStringWithOptions:`, `base64EncodedDataWithOptions:`, `initWithBase64EncodedString:options:` and `initWithBase64EncodedData:options:`. The iOS 6.1.3 shared cache has two older public members on the same class (declared in CoreFoundation's `NSData` category): `-base64Encoding` and `-initWithBase64Encoding:`. It has none of the four. A call to one of them in a process that has not loaded `libFoundationBackports.dylib` fails with `-[NSConcreteData base64EncodedStringWithOptions:]: unrecognized selector`. A process that does not link `libFoundationBackports.dylib` hits this on any of the four.

## What the library does

`src/Foundation/NSData+Base64.m` adds the four members as a category of `NSData`. `attach.c` adds each with `class_addMethod` when `libFoundationBackports.dylib` loads, and only where the class has no such selector, so a release that has them keeps its own. The members follow the iOS 7 documentation: the encoder takes `NSDataBase64Encoding64CharacterLineLength` or `NSDataBase64Encoding76CharacterLineLength` (both bits, or neither, mean no line breaks) and the line ending bits (carriage return, line feed, both when neither is set); the decoder takes `NSDataBase64DecodingIgnoreUnknownCharacters`; a nil argument raises `NSInvalidArgumentException`.

## Reachability

The members exist in a process only after `libFoundationBackports.dylib` has loaded. In an application built with the Revenant toolchain it always has: the executable and the frameworks of the Telegram build carry a strong `LC_LOAD_DYLIB` for it, among them `RecaptchaEnterprise.dylib` itself, so dyld loads it before the SDK runs and the category is attached by the library's constructor. A process that links no Backports library (a test host built against the plain SDK) does not have them.

## The release's two members

The release's members, compared with the macOS answers in `foundation_base64_device_test.lua` on iOS 6.1.3:

- `-base64Encoding` returns what macOS returns for `base64EncodedStringWithOptions:0`, for every length tested. It takes no options, so it cannot make line breaks.
- `-initWithBase64Encoding:` is not the strict decoder: it skips characters outside the alphabet (spaces, line breaks, `-`, `_`, `!`, non-ASCII) whatever the caller asks for, so in strict mode it disagrees with macOS on some inputs and returns data where macOS returns nil. With `NSDataBase64DecodingIgnoreUnknownCharacters` it still differs in how it reads `=`: a lone `=`, `==` and `===` give empty data, `====` gives empty data where macOS gives one zero byte, and data after the padding such as `Zg==Zg==` is nil where macOS decodes it.

The release therefore has a public path for no-option encoding only, which the library's encoder already equals byte for byte. The strict decoder, the line lengths and the line endings have no release path, so the category keeps its own codec for all four members, and uses the release's for none, so that one code path is tested.

## Tests

`frameworks/Backports/tests/foundation_base64_test.lua` runs `tests/foundation_base64/main.m` twice on the host, against the macOS `NSData` and with the category compiled in, and compares the answers line by line: lengths 0 to 4097 with every combination of line length and line ending bits, as a string and as data, with a round trip; 79 decode inputs (padding in every position, spaces, line breaks, `-`, `_`, non-ASCII, a surrogate pair, the Latin-1 and euro characters) for both decoding options, from a string and from data; nil arguments; mutable data; unknown option bits. No answer differs. `foundation_base64_device_test.lua` runs the same fixture on iOS 6.1.3 in three forms: the category compiled into the fixture, the fixture linked against the built `libFoundationBackports.dylib` and loaded from the installed package, so that `attach.c` adds the members (all four selectors answer), and the release probe, which finds the four members absent where nothing is linked and present once the library is. In each form every answer equals macOS's.
