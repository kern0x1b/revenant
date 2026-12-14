# How Hermes is built on armv7 iOS 6

The React Native host runs the application's JavaScript on JavaScriptCore by default. `RN_HERMES=1`
builds the host on Hermes instead ([use Hermes](../../guides/react-native/use-hermes.md)). The bytecode is
compiled on the Mac by `hermesc` and read on the phone, so the source is not parsed at start.

## The version

React Native 0.86.3 has two Hermes lines. Its `sdks/.hermesv1version` (250829098.0.17) is the default, and `sdks/.hermesversion` (0.17.0) applies only when `RCT_HERMES_V1_ENABLED=0`. The package builds the V1 line, because the `hermes-compiler` that React Native depends on is that same version. The bytecode a compiler writes must be read by the engine of the same version.

## JSI from React Native, not from Hermes

Hermes carries its own copy of JSI, and that copy differs from the one of React Native 0.86.3 in `jsi.cpp`, `JSIDynamic.cpp` and `decorator.h`. The host calls the engine through React Native's JSI, so the engine is compiled against React Native's copy. The package passes `JSI_DIR` from the `react-native` package (`packages/h/hermes/xmake.lua`).

## No Boost.Context on Apple ARM32

Hermes runs some code on a separate stack through Boost.Context. Boost has assembly for Mach-O on arm64 but not for ARM32. The package sets `HERMES_ALLOW_BOOST_CONTEXT=0`, so Hermes runs that work on a thread. The cost of this fallback is not measured.

## The heap encoding

The package sets `HERMESVM_HEAP_HV_MODE=HEAP_HV_64`, the upstream default: a 64-bit NaN-boxed encoding in which doubles stay unboxed and a pointer sits in the low 32 bits on armv7.

`HermesValueBase` is aligned to 8 bytes by the commit `0b382c3192` on the fork branch that `packages/h/hermes/xmake.lua` pins. The iOS armv7 clang target gives a 64-bit integer an ABI alignment of 4 while its size is 8. Without the patch, `HermesValueBase` takes the 4-byte alignment. `JSObject::numOverlapSlots` and `JSObject::directPropsOffset` count the direct property slots from `alignof(GCSmallHermesValue)` and divide by `sizeof`, and they assume the two are equal. A field of a derived class, `ArrayImpl::indexedStorage_`, then falls inside a direct slot. Clearing the array's pointer clears the low word of that slot and leaves its object tag set, which is a value with a null payload. The patch makes the alignment equal to the size again.

## Interpreter: truncation to int32

The commit `4048ffabca` on the fork branch changes the fast path of `_sh_ljs_tryfast_truncate_to_int32`. For a double with magnitude below 2^31 it truncates with `vcvt.s32.f64` and `vcvt.f64.s32` in VFP registers. Any other value takes the generic path. The helper is shared by `ToInt32`, the bitwise and shift operators and `BitNot`.

## Open

- Link-time optimisation is not measured.
- The number-to-string path is not profiled.

The package facts are in [Hermes for the React Native host](../../reference/react-native/hermes.md); no engine measurement is recorded there yet.
