# Class re-exports

An app or a library linked against a Backports build binds the classes it uses by name, and the binding names the
Backports library that exported the class at link time. The linker takes a symbol from the first library on its command
line that exports it, and the Backports libraries come before the system ones. If a later Backports build stops exporting
such a class, an image that binds it does not load: dyld stops the launch with

    dyld: Symbol not found: _OBJC_CLASS_$_AVSampleBufferDisplayLayer
      Referenced from: .../<app image>
      Expected in: /private/var/revenant/lib/org.revenant.backports/libAVFoundationBackports.dylib

A class symbol must therefore stay in the export trie of every library that an installed image may bind to. Where the
Backports library does not define the class, it re-exports the system's own class (below).

## Re-exports

A library that does not define a class re-exports it from the system framework that defines it. The export trie then holds
a re-export entry (flag `0x08`: the ordinal of the framework and the name to import) instead of a definition. dyld follows
the entry to the framework's class when an image binds the symbol to the Backports library. The image gets the system class,
the object that `objc_getClass` returns, and no second class is registered.

The iOS 6.1.3 dyld executes such entries. The regression case `frameworks/Backports/tests/runtime/cases/avfoundation_class_reexport.m`
runs it in the emulator: a probe linked against a stand-in that has the install name of `libAVFoundationBackports.dylib` and
defines the class is loaded against the real library. Its two bindings must be the system's class and metaclass, registered
once. The negative control flips every expectation and must fail.

`ld64` writes the entry from `-Wl,-reexported_symbols_list,<file>`. `frameworks/Backports/xmake.lua` writes each library's
lines to a file named by their content in the target's generated folder and passes it to the linker, so a changed list
relinks the library. The frameworks that the re-exports name are also linked with `-weak_framework`.

`frameworks/Backports/tools/reexported-classes.txt` lists what each library re-exports, one line per symbol:

    <library> <symbol> <framework>

for example `AVFAudioBackports _OBJC_CLASS_$_AVAudioBuffer AVFoundation`. Every class and its metaclass are listed.
`frameworks/Backports/tools/reexports.lua` reads the file. A line that does not have three fields stops the build. The file is an
input of the package `backports` (`frameworks/Backports/tools/**` is in its digest).

A listed symbol was exported by an earlier build, is missing from the current build, and its system framework exports it in the
shared caches of iOS 6.1.3 and of iOS 6.0 (the floor that the deb writer checks imports against). A symbol that the 6.0 framework lacks is not
re-exported, whatever 6.1.3 holds: the deb writer refuses a re-export its framework cannot resolve at the floor (see
[the device import check](#the-device-import-check)).

## The device import check

The deb writer (`toolchain/modules/revenant/packaging.lua`, through `dyld.check`) judges every image it packs against the system
libraries of the oldest release the target runs on. It refuses an image that imports a symbol that release does not
export, or re-exports one from a framework that does not export it. The Backports libraries are packed by every deb that
depends on them, so a fault in one of them stops the deb of an unrelated app. The error names the library, the symbol, the
framework and the release.

## What it does not cover

An image that binds a class which iOS 6.1.3 itself does not export cannot be rescued by a re-export.

A class that a proxy replaces is described in [shadowed classes](shadowed-classes.md).
