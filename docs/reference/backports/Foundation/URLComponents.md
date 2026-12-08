# NSURLComponents on iOS 6

The backport of `NSURLComponents` is `frameworks/Backports/src/Foundation/NSURLComponents.m` and its categories, with the parser in `RevenantURLParser.m`. It parses a string as macOS does. The parser's character sets are bit masks per component (`revenant_mask_*` in `RevenantURLParser.m`), and the grammar is the lenient one below. For the `URL` accessors, which read the string themselves and do not use this class, see [URL](URL.md).

## Parsing

- A component keeps its valid percent-escapes and each character its set allows. Any other character, including a non-ASCII one, is written as the percent-escapes of its UTF-8 bytes. A `%` that starts no valid escape is written as `%25`.
- A host label with a non-ASCII character is mapped with ICU's UTS 46 (`uidna_nameToASCII`) and written in punycode in the string. `percentEncodedHost` holds the Unicode form, escaped, so an `xn--` label reads back as Unicode. The ICU functions are found at run time with `dlopen` and `dlsym` in `/usr/lib/libicucore.dylib`.
- The port keeps the digits the URL spelled (`0080` stays `0080`), and an empty port keeps its colon in the string.
- `setPath:` writes a colon in the first segment of a relative path as `%3A`, so `:x/y` keeps its colon.

## Setters

- `setScheme:`, the `percentEncoded*` setters and `setEncodedHost:` raise `NSInvalidArgumentException` for an invalid value.
- `setPort:` raises for a negative number.
- The other setters (`setUser:`, `setPassword:`, `setHost:`, `setPath:`, `setQuery:`, `setFragment:`) percent-encode their argument with the set of their component, and do not raise.

## Testing

`frameworks/Backports/tests/url_components_oracle_test.lua` compares the backport with macOS's `NSURLComponents`, built with `xcrun --sdk macosx`. It compares:

- the 705 URLs of `frameworks/Backports/tests/url_components/corpus.txt` and 60000 generated URLs (three seeds of 20000, from `tests/url_components/fuzz.lua`), for the components;
- the same URLs for the `NSURL` form, `URLWithString:encodingInvalidCharacters:`.

The test passes with an empty list of divergences. A negative control then changes the backport's URLs, and the comparison must report each change. A test that expects a rejection of a URL that macOS accepts is changed to the macOS answer.

Run it on the host:

    ./xmakew l -P . frameworks/Backports/tests/url_components_oracle_test.lua

The oracle does not cover the setters.

## SDK and grammar

The backport has one grammar. It does not choose the parser by the SDK that an app was linked against. Which grammar Apple's class gives to apps built against each SDK is not measured on a device.
