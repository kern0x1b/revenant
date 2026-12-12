# SDK usage lists

`frameworks/WebKit/tests/data/sdk-usage/` holds two lists of SDK-relative paths. Each list
is the set of files that a compile and a link opened, recorded with the compiler and linker
trace variables:

    export CC_PRINT_HEADERS=1 CC_PRINT_HEADERS_FILE=<scratch>/headers.txt
    export LD_TRACE_DYLIBS=1 LD_TRACE_ARCHIVES=1 LD_TRACE_FILE=<scratch>/links.txt

| File | SDK |
| --- | --- |
| `iPhoneOS13.7.sdk.txt` | iPhoneOS 13.7 |
| `MacOSX.sdk.txt` | the macOS SDK of the Command Line Tools |

The lists contain paths only. The SDK itself comes from [theos/sdks](https://github.com/theos/sdks)
and is not in the repository. The engine targets the iOS 16.4 SDK; see
[build-and-test.md](../../guides/webkit/build-and-test.md).
