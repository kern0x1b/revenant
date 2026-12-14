# Tests

Run before every deploy, from the top of revenant:

    xmake f -P . --webkit_host_tests=y && xmake test -P .   # ICU data checks and the packaging test on this Mac
    xmake l -P . frameworks/WebKit/tests/device/run-batteries.lua    # JavaScript batteries under jsc on the iPhone

## host

`frameworks/WebKit/tests/packaging` holds the `webkit_packages` suite, which tests the `.deb` that the
`webkit-engine` package writes. It is part of `xmake test -P .` without any flag. The ICU checks below
need `--webkit_host_tests=y`.

`icu-sanity` opens the resource bundles, the time zone enumeration and every
character encoding the engine hands to ICU, against the same trimmed data the
phone ships. With `webkit_host_tests` on, configuring for this Mac requires the
`icu` package, built for this Mac by the same recipe and data filter as the phone's,
and `icu-sanity` and `icu-locales` are targets whose `add_tests` run them; the first
run builds ICU once and every later run reuses it.

The encoding list is not maintained by hand. `frameworks/WebKit/tools/required_encodings.lua` reads
it out of `TextCodecICU.cpp`, so it tracks the engine: everything else is
decoded by WebKit itself (`TextCodecCJK`, `TextCodecSingleByte`,
`TextCodecLatin1`, `TextCodecUTF8`) and needs nothing from ICU. Re-run it
after updating WebKit.

The encodings in `required-encodings.txt` that the ICU build does not ship fail this check; a gap is fixed in the build or the encoding is removed from the list, never waived.

`icu-locales` formats a relative time and a grouped number in each of its languages and
fails if any of them comes back in English, which is what a locale trimmed too
far looks like.

A damaged ICU package loads and then fails far from the cause, so the host check catches it here.

## device

`tests/device/js/*.js` run under `jsc` on the phone with the freshly built engine:
`run-batteries.lua` takes the `batteries/` folder the `webkit-engine` package installs
(`jsc`, its `JavaScriptCore` and the C++ runtime it was built against), or the one
`--batteries` names. It compares each file with the phone's copy by content and pushes
the ones that differ, so the batteries never run against a stale engine. The phone is the
one `device.env` at the top of revenant names; with `DEVICE_UDID` set the device module
pins the USB tunnel to that phone, so a connected iPad cannot answer instead.

Each battery prints its own verdict line. A battery that produces no verdict is
a failure — it died partway through.

The batteries cover the 32-bit engine paths: `correct.js` arithmetic, strings, arrays and the
modulo and double paths; `poly.js` polymorphic inline caches; `coverage.js` Map, Set and iterator
builtins; `mapdfg.js` the Map and Set DFG intrinsics for 32-bit.

## TLS, on the phone

With the shim installed, Safari must refuse both of these. A page that loads means the shim is not verifying:

    https://self-signed.badssl.com    must show a certificate error
    https://expired.badssl.com        must show a certificate error

`https://badssl.com` has a valid certificate and must load, so a refusal above means the shim
and not a dead network.
