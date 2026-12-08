# Shadowed classes: a system class that a proxy completes

Some iOS 6 system classes exist but lack members that a later SDK declares. Backports answers those members with a proxy
class `Revenant<Name>`. The library exports `_OBJC_CLASS_$_<Name>` as an alias of the proxy (`REVENANT_ALIAS(<Name>)` or
`.set _OBJC_CLASS_$_<Name>,` in the source). Code that the Backports library links against gets the proxy. An app image that
the SDK linked binds the same symbol to the system framework, so it gets the system class.

## Device classes get no proxy

A proxy cannot pass a dynamic cast: every object the system creates descends from the real class, so a Swift `as!` or an
Objective-C `isKindOfClass:` against a proxy fails. A proxy also hides the `kCFNull` singleton. Members that a later SDK
adds to an existing class live in a category on the real class.

A class that the device exports therefore gets no proxy in the generated skeleton. `frameworks/Backports/tools/generate.lua`
(`class_on_device`) drops the proxy row of a class when the device exports it and one of these holds:

1. The exporting image is a public framework (`/System/Library/Frameworks/<name>.framework`).
2. The exporting image is the private framework of the same name as the SDK framework that declares the class.
3. The device class has the SDK's superclass (`NSObject` when the SDK's superclass is unavailable on iOS), and implements at
   least one member that the SDK declares on the class itself. The members counted are instance and class methods and
   property getters. `NSObject` and protocol members are not counted; a declared `init`, `initWithCoder:` or `delegate` is.

A row that matches none of these keeps its proxy. The generator prints `device class refused, keeps its proxy: <class>
(<framework>): stranger: ...` for each such row.

The device class inventory is `<workspace>/dyld/6.1.3/classes_armv7.json` (`DEVICE_GLOBALS_RELEASE`
in `generate.lua`). Without it the generator stops with the error from `missing_inventory_error`
(`toolchain/modules/package_recipes.lua`).

`frameworks/Backports/tests/cf_cast_test.lua` asserts that no proxy in the generated skeleton aliases a class that the 6.1.3
inventory has. The one exception the test names is `SKOverlay`, whose device class has another superclass.

## The shadow list

`frameworks/Backports/tools/shadowed-classes.txt` lists the system classes that a consumer must not bind. The file holds one
line per class, after the `#` comment header, in this form:

    shadow <class> Revenant<class> _OBJC_CLASS_$_<class>

A class is listed when all three of these hold (`shadowed_classes` in `toolchain/modules/apple/lowered.lua`):

1. `frameworks/Backports/tools/device-members.txt` has a `class` line for it.
2. `frameworks/Backports/tools/lowered-members.txt` has member lines under its proxy `Revenant<class>`.
3. `lowered-members.txt` has no member line under `<class>` itself. The library does not complete the system class.

Condition 3 means a binding to the system class gets a class without the proxy's members. A class whose members the library
lowers onto the system class is not listed. `CASpringAnimation` is such a class: `lowered-members.txt` lists its members
under `CASpringAnimation`, so it is not in the list.

The criterion is at class level. A class that the library completes only in part is not listed.

## Consumers

For each `shadow` line, an import of `<symbol>` is treated as unavailable on the device. It is rebound to the Backports
library that exports `<symbol>`. Check the exporter with `nm -gU <library> | grep <symbol>`. Imports of classes that are not
listed keep their current rule.

`recompiler/tools/translate.lua` reads this list. `XL_SHADOWED_CLASSES` names another file. The recompiler's library mode
is described in [library mode](../../reference/recompiler/library-mode.md).

## Regenerating and testing

    ./xmakew l -P . frameworks/Backports/tools/shadowed_classes.lua

The generator reads the proxy sources, `lowered-members.txt`, `device-members.txt` and the `src/` aliases. It needs no SDK.
`frameworks/Backports/tests/lowered_members_test.lua` fails when the committed file does not match the generated text. It
also fails when a listed class has no `GUARDED` entry in that test. A `GUARDED` entry names the function of the proxy that
answers for the system class and the selectors that the function checks.
