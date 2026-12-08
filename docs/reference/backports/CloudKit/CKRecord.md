# CKRecord: not visible to Swift on armv7 and iOS 6.1.3

`CKRecord` is not visible to Swift on armv7 with the iOS 16.4 SDK headers. This blocks the three `CKError` record properties
(`serverRecord`, `clientRecord`, `ancestorRecord`, type `CloudKit.CKRecord`, see [CKError](CKError.md)) and the CKRecord group.

## The failure

The generator's port headers are `headers16/port/6.1.3/`. The module map `Frameworks/CloudKit.framework/Modules/module.modulemap`
declares `framework module CloudKit` with the umbrella header `CloudKit.h`, so the module exists. A scratch program that
imports CloudKit and creates a `CKRecord` fails to typecheck for armv7:

    Frameworks/CloudKit.framework/Headers/CKRecord.h:4:9: error: '_LocationEssentials/CLLocationEssentials.h' file not found
    probe.swift:1:8: error: could not build Objective-C module 'CloudKit'

## The cause

Line 4 of `CKRecord.h` in the iOS 16.4 SDK imports `<_LocationEssentials/CLLocationEssentials.h>`. The 16.4 SDK has no such
header or framework, so the import dangles in the SDK's own header. The iOS 26.2 SDK has the framework, and its `CKRecord.h`
has no such import.

## Open decision

The fix is not chosen. The options are:

1. Use the iOS 26.2 SDK's CloudKit headers for the port. The 16.4 SDK's swiftinterface still gives availability errors, so this
   is a mixed header set.
2. Make the generator drop an import the SDK does not resolve. This changes the generator's header copy.
3. Build the CKRecord group against the 26.2 SDK end to end. This changes the SDK of the runtime.

## Limits

No test in the tree builds, links or runs the CKRecord probe for armv7 or the emulator.
