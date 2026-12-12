# The private selectors of the Swift Foundation overlay on iOS 6

The Foundation overlay of the Swift toolchain (`libswiftFoundation.dylib`, the arm64 image a recompiled library carries as a
guest) and the standard library (`libswiftCore.dylib`) use selectors that no SDK header declares. This page is the table of them
for the overlays the recompiler is run with, which of them the iOS 6.1.3 release has, and what supplies each one. The overlays are the Swift 5.0 back-deployment one of the Xcode toolchain, the one of the iOS 27.2 SDK; the private selectors are the same in all three.

## How the table is derived

1. Every selector name in `__TEXT,__objc_methname` of each overlay image, minus the names that the images define in their own method lists,
   leaves the names that the images send and do not define. Of those, the ones that are not in the selector list of the iOS 6.1.3 dyld cache
   are listed. All but two of them are public API of a later SDK (the URL components,
   the calendar and date members, the percent encoding, the markdown and intent types), which the Backports lower by
   `lowered-members.txt` and which this page does not list.
2. The private ones come from the overlay's own categories, which `otool -ov` lists for the image (`__CATEGORY_<class>_$_Foundation`
   for Swift extensions of an Objective-C class and `__OBJC_$_CATEGORY_<class>_$_SwiftAdditions` for the Objective-C ones), and
   from the two names of the standard library that no image defines.

## The table

| Selector | Receiver | Defined by | iOS 6.1.3 | Supplied by |
|---|---|---|---|---|
| `-__swift_objectForKeyedSubscript:` | `NSDictionary`, `NSMutableDictionary` | overlay category (Swift extension) | absent | overlay; Backports `NSDictionary+SwiftOverlay.m` for both |
| `-__swift_setObject:forKeyedSubscript:` | `NSMutableDictionary` | overlay category | absent | overlay; Backports for `NSMutableDictionary` |
| `-__swiftInitWithDictionary_NSDictionary:` | `NSDictionary` | overlay category | absent | overlay; Backports |
| `+_swift_checkClassAndWarnForKeyedArchiving:operation:` | `NSKeyedUnarchiver` | overlay category | absent | overlay |
| `+_swift_bundleWithExecutablePath:` | `NSBundle` | overlay Objective-C category `SwiftAdditions` | absent | overlay |
| `-newTaggedNSStringWithASCIIBytes_:length_:` | `NSObject`, `NSString` | overlay category on `NSObject`; Backports on `NSString` | absent | Backports `NSString+TaggedASCII.m` ([why nil](TaggedASCIIString.md)) |
| `+__old_unswizzled_automaticallyNotifiesObserversForKey:`, `+__old_unswizzled_keyPathsForValuesAffectingValueForKey:` | `NSObject` | overlay category | absent | overlay |
| `+_swift_bundleForClass:`, `+newIndirectTaggedNSStringWithConstantNullTerminatedASCIIBytes_:length_:`, `-isNSCFConstantString__`, `-isNSObject__`, `-_noteAssociatedObjects`, `-_setWeaklyReferenced`, `-_kvcKeyPathStringPtr`, `+_noteProcessHasUsedKVOSwiftOverlay`, `-returnsAutoreleased:` | strings of the `libswiftCore.dylib` method-name section | the standard library's runtime half | absent (the first two), or defined by the runtime itself | not supplied |
| `-_fastCStringContents:`, `-_fastCharacterContents`, `-_tryRetain`, `-_isDeallocating`, `-_copyDescription`, `-_cfTypeID`, `-_indexOfRangeContainingIndex:` | `NSString`, `NSObject` | system | present | system |

Without the Backports category, the Swift dictionary calls fail: `dictionary[key] = value` on a Swift `NSMutableDictionary` stops with `unrecognized selector`, and the subscript getter needs `-__swift_objectForKeyedSubscript:` on both dictionary classes.

No step of the libgenerics or reCAPTCHA-style fixtures stops on one of the runtime-half selectors. Whether the runtime sends one to a system object is not traced. No method is added that answers nil for them: the runtime guards some of these with `respondsToSelector:`, and a nil-answering method would turn a path it skips into one it takes.

The overlay has no private selector for `NSArray`, `NSSet`, `NSString`, `NSData` or `NSOrderedSet`: their Swift subscripts and
bridging use public members (`objectAtIndexedSubscript:` and `setObject:atIndexedSubscript:` are in the 6.1.3 release, as `respondsToSelector:` shows), so only the two dictionary classes need a category of the Backports.

## Why the Backports carry the dictionary selectors although the overlay defines them

A translated library carries the overlay's categories, and libobjc attaches them to the class that the category names.
With `BACKPORTS_DIR` the library is linked with the Backports before the system frameworks. The Backports export a proxy
class `_OBJC_CLASS_$_X` only for a class the device's own cache does not export; `NSMutableDictionary` is exported by the
device's Foundation, so the Backports carry no proxy for it, and the library's category binds the system class, so its methods land on the instances.
The category of the Backports (`NSDictionary+SwiftOverlay.m`) is attached by `attach.c` to the system class, so the selector is answered whichever
class the library bound.

A source that implements a class takes the class out of the generated skeleton, and with it the export of
`_OBJC_CLASS_$_<class>`. For a class the device exports that is the intended result: no source declares the proxy for
`NSMutableDictionary`. A library translated against such a proxy must be translated again; the translator reads the `shadowed-classes.txt` of the Backports, or the file `XL_SHADOWED_CLASSES` names.

## Tests

`frameworks/Backports/tests/Foundation/swift_overlay_dictionary_test.m` runs the categories on the host (a mutable dictionary
answers the setter, sixteen keys are set, a nil value removes a key, the getter answers for both classes, the initialiser copies a
dictionary); with `--negative` it expects the wrong count after the removal and must fail.
`frameworks/Backports/tests/alias_adoption_test.lua` checks that the built `libFoundationBackports.dylib` does not export
`_OBJC_CLASS_$_NSMutableDictionary`, a class the device exports.
