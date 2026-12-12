# Wind.CompassDirection

What `frameworks/Backports/src/WeatherKit/Wind.swift` carries of `Wind`, and what it is checked against.

## What is carried

The `Wind.CompassDirection` container: the enum with its 16 cases, `abbreviation`, `description`, `accessibilityDescription`,
`init(rawValue:)`, `AllCases`, `RawValue`, `allCases` and `rawValue`, and the conformances the host shows (`Codable`, `Hashable`,
`Sendable`).

`Wind` itself is declared in the file as the container the nested type needs, with no members. Its own members (`direction`, `speed`,
`gust`, `compassDirection`, `==`, `encode(to:)` and `init(from:)`) are not in the file, so nothing in it can read a wind.

## Checked against the host

The oracle is the host's WeatherKit (macOS 27, Swift 6.4, locale en_US). `frameworks/Backports/tests/SwiftRuntime/WeatherKit/compass/main.swift`
prints the same lines for the host's type and for the file; the two outputs are compared with `diff`.

- The 16 cases, their descriptions and abbreviations match the host (for example `northNortheast` is `North Northeast` and `NNE`).
- The raw value of each case is its case name, not its abbreviation (`eastSoutheast`). `init(rawValue: "N")` is nil on both.
- `accessibilityDescription` equals `description` for every case on the host, so the file returns the description.
- `AllCases` and `RawValue` are `[Wind.CompassDirection]` and `String` on both. The string interpolation of a case is its description on both.

## armv7

The file typechecks and compiles to an `arm_v7` object for `armv7-apple-ios6.1.3` with the revenant Swift 6.4.0 toolchain and the iPhoneOS
16.4 SDK. The object is not linked and not run on an armv7 image.

## Not checked

- `Wind`'s members, which need `Foundation.Measurement` and the `UnitSpeed` and `UnitAngle` units. Whether iOS 6.1.3's Foundation carries
  them is not checked.
- Locales other than en-US.
