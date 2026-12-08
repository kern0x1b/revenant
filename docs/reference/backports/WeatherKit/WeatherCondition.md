# WeatherCondition

What `frameworks/Backports/src/WeatherKit/WeatherCondition.swift` carries, and what it is checked against.

## What is carried

The `WeatherCondition` container: 34 cases, `init(rawValue:)`, `description`, `accessibilityDescription`, `allCases`, `rawValue`, and the
typealiases `AllCases` and `RawValue`. The conformances the host shows (`Codable`, `Hashable`, `Sendable`, `CustomStringConvertible`) are
carried too.

## Checked against the host

The oracle is the host's WeatherKit (macOS 27, Swift 6.4). `frameworks/Backports/tests/SwiftRuntime/WeatherKit/main.swift` prints the same
lines for the host's type and for the file, and the two outputs are compared with `diff`. The descriptions are the host's English strings;
other locales are not carried.

- The 34 cases, their raw values and their descriptions match the host. The raw value of every case is its case name (`blowingDust`,
  not `Dust`). `"\(c)"` is the description, so the type conforms to `CustomStringConvertible`.
- `accessibilityDescription` equals `description.lowercased()` for every case on the host, and the file derives it that way.
- `JSONEncoder` writes `"hurricane"` for `.hurricane` on both, and the decode returns it.
- `WeatherCondition(rawValue: "noSuch")` is nil on both; `(rawValue: "clear")` is `.clear` on both.

## armv7

The file compiles to an `arm_v7` object for `armv7-apple-ios6.1.3` with the revenant Swift 6.4.0 toolchain, the iPhoneOS 16.4 SDK and the
run-folder resource directory over the runtime's `lib/swift`, with the toolchain's `legacy_layouts/iphoneos/layouts-armv7.yaml` beside it.
The object is not linked and not run on an armv7 image.

## Not checked

- Locales other than en-US.
- `Wind.CompassDirection` is not in this file: it is a member of `Wind`, whose other members belong to the Wind group.
