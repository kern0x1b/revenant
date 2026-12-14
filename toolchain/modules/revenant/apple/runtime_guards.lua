import("compat")

GUARDS = {
    ["libswiftAVFoundation.dylib"] = {
        ["_OBJC_CLASS_$_AVZoomRange"] = "toolchain/src/swift-runtime/overlay/AVFoundation/AVCaptureRefinements.swift:46 and :52 (the zoom-range accessors are gated by the availability attributes at :43 and :49, which a caller must pass before it reads them)",
    },
    ["libswiftCore.dylib"] = {
        ["__dyld_is_objc_constant"] = "stdlib/public/stubs/FoundationHelpers.mm:124 @ swiftlang/swift b8189d766d86ad7fc8106787d6ce9e402f38dd72",
        ["__objc_realizeClassFromSwift"] = "stdlib/public/runtime/Metadata.cpp:4603-4606 @ revenant-ios/swift 5e15b0d6b45d (patched/swift-6.4.0-RELEASE; weak check and swift_getInitializedObjCClass fallback)",
        ["_objc_addLoadImageFunc"] = "stdlib/public/runtime/ImageInspectionMachO.cpp:239-240 @ swiftlang/swift b8189d766d86ad7fc8106787d6ce9e402f38dd72 (weak check before registration)",
        ["_objc_readClassPair"] = "stdlib/public/runtime/SwiftObject.mm:1412-1413 @ revenant-ios/swift 5e15b0d6b45d (patched/swift-6.4.0-RELEASE)",
        ["_objc_setHook_getClass"] = "stdlib/public/runtime/MetadataLookup.cpp:3297 @ swiftlang/swift b8189d766d86ad7fc8106787d6ce9e402f38dd72",
        ["_objc_setHook_getImageName"] = "stdlib/public/runtime/ObjCRuntimeGetImageNameFromClass.mm:361 @ swiftlang/swift b8189d766d86ad7fc8106787d6ce9e402f38dd72",
        ["_objc_setHook_lazyClassNamer"] = "stdlib/public/runtime/Metadata.cpp:3844 @ swiftlang/swift b8189d766d86ad7fc8106787d6ce9e402f38dd72",
    },
    ["libswiftCoreGraphics.dylib"] = {
        ["_kCGColorSpaceSRGB"] = "stdlib/public/Darwin/CoreGraphics/CoreGraphics.swift:80 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
    },
    ["libswiftDispatch.dylib"] = {
        ["__dispatch_data_destructor_munmap"] = "stdlib/public/SwiftShims/DispatchOverlayShims.h:127 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE; weak symbol check)",
        ["__dispatch_source_type_data_replace"] = "stdlib/public/Darwin/Dispatch/Source.swift:400-403 and stdlib/public/SwiftShims/DispatchOverlayShims.h:160 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE; weak-source check and DATA_OR fallback)",
        ["__dispatch_source_type_memorypressure"] = "stdlib/public/Darwin/Dispatch/Source.swift:364-367 and stdlib/public/SwiftShims/DispatchOverlayShims.h:167 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE; weak-source check and DATA_OR fallback)",
        ["__dispatch_source_type_vm"] = "commit 3260bad46cd6 of revenant-ios/swift (patched/swift-5.4.3-RELEASE; the shim declares it weak and asks for it only where the newer type is NULL)",
        ["_dispatch_queue_attr_make_with_qos_class"] = "stdlib/public/Darwin/Dispatch/Queue.swift:151 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_dispatch_queue_create_with_target$V2"] = "stdlib/public/Darwin/Dispatch/Queue.swift:155 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_dispatch_queue_get_qos_class"] = "stdlib/public/Darwin/Dispatch/Queue.swift:462 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
    },
    ["libswiftFoundation.dylib"] = {
        ["_NSCalendarIdentifierIslamicTabular"] = "stdlib/public/Darwin/Foundation/Calendar.swift:980 (and :1020) @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSCalendarIdentifierIslamicUmmAlQura"] = "stdlib/public/Darwin/Foundation/Calendar.swift:980 (and :1020) @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSDataDeallocatorFree"] = "stdlib/public/Darwin/Foundation/Data.swift:1916 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSDataDeallocatorUnmap"] = "stdlib/public/Darwin/Foundation/Data.swift:1916 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSDataDeallocatorVM"] = "stdlib/public/Darwin/Foundation/Data.swift:1916 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_OBJC_CLASS_$_NSDateInterval"] = "stdlib/public/Darwin/Foundation/DateInterval.swift:17,190-198 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE; DateInterval is iOS 10.0 and newer at :17, so no iOS 6 program can hold one to bridge; absent from the iOS 6.0 and 6.1.3 dyld caches)",
        ["_OBJC_CLASS_$_NSISO8601DateFormatter"] = "stdlib/public/Darwin/Foundation/JSONEncoder.swift:102-103,806-810,1064-1065,2414-2423,2572-2574 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE; the iso8601 cases of DateEncodingStrategy and DateDecodingStrategy are iOS 10.0 and newer at :102 and :1064, so no iOS 6 program selects the path; absent from the iOS 6.0 and 6.1.3 dyld caches)",
        ["_OBJC_CLASS_$_NSOrderedCollectionChange"] = "stdlib/public/Darwin/Foundation/NSOrderedCollectionDifference.swift:16,19-24 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE; the bridging is iOS 13 and newer at :16; absent from the iOS 6.0 and 6.1.3 dyld caches)",
        ["_OBJC_CLASS_$_NSOrderedCollectionDifference"] = "stdlib/public/Darwin/Foundation/NSOrderedCollectionDifference.swift:69,72-73 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE; the bridging is iOS 13 and newer at :69; absent from the iOS 6.0 and 6.1.3 dyld caches)",
        ["_OBJC_CLASS_$_NSPersonNameComponents"] = "stdlib/public/Darwin/Foundation/PersonNameComponents.swift:15,110-117 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE; PersonNameComponents is iOS 9.0 and newer at :15, and its bridging is the extension at :110; absent from the iOS 6.0 and 6.1.3 dyld caches)",
        ["_OBJC_CLASS_$_NSPresentationIntent"] = "toolchain/src/swift-runtime/overlay/Foundation/PresentationIntent.swift:239,281,314,336 (Objective-C bridging extensions are available from iOS 15)",
        ["_NSURLAddedToDirectoryDateKey"] = "stdlib/public/Darwin/Foundation/URL.swift:267 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLCanonicalPathKey"] = "stdlib/public/Darwin/Foundation/URL.swift:248 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLDocumentIdentifierKey"] = "stdlib/public/Darwin/Foundation/URL.swift:263 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLErrorBackgroundTaskCancelledReasonKey"] = "stdlib/public/Darwin/Foundation/NSError.swift:2027 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLErrorNetworkUnavailableReasonKey"] = "stdlib/public/Darwin/Foundation/NSError.swift:2033 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLFileProtectionKey"] = "stdlib/public/Darwin/Foundation/URL.swift:494 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLGenerationIdentifierKey"] = "stdlib/public/Darwin/Foundation/URL.swift:257 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLIsApplicationKey"] = "stdlib/public/Darwin/Foundation/URL.swift:124 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLSessionDownloadTaskResumeData"] = "stdlib/public/Darwin/Foundation/NSError.swift:2039 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_OBJC_CLASS_$_NSURLSessionWebSocketMessage"] = "stdlib/public/Darwin/Foundation/URLSession.swift:26,28 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE; the WebSocket task's send creates the message at :25 and :27, and apple.lowered lowers the extension that holds it and declares the class weak_import, which the Backports alias exports; absent from the iOS 6.0 and 6.1.3 dyld caches)",
        ["_NSURLUbiquitousItemContainerDisplayNameKey"] = "stdlib/public/Darwin/Foundation/URL.swift:467 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLUbiquitousItemDownloadRequestedKey"] = "stdlib/public/Darwin/Foundation/URL.swift:463 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLUbiquitousItemDownloadingErrorKey"] = "commit 209516ee7525 of revenant-ios/swift (patched/swift-5.4.3-RELEASE; the availability of ubiquitousItemDownloadingError)",
        ["_NSURLUbiquitousItemIsSharedKey"] = "stdlib/public/Darwin/Foundation/URL.swift:472 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLUbiquitousItemUploadingErrorKey"] = "commit 209516ee7525 of revenant-ios/swift (patched/swift-5.4.3-RELEASE; the availability of ubiquitousItemUploadingError)",
        ["_NSURLUbiquitousSharedItemCurrentUserPermissionsKey"] = "stdlib/public/Darwin/Foundation/URL.swift:480 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLUbiquitousSharedItemCurrentUserRoleKey"] = "stdlib/public/Darwin/Foundation/URL.swift:476 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLUbiquitousSharedItemMostRecentEditorNameComponentsKey"] = "stdlib/public/Darwin/Foundation/URL.swift:488 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLUbiquitousSharedItemOwnerNameComponentsKey"] = "stdlib/public/Darwin/Foundation/URL.swift:484 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLVolumeAvailableCapacityForImportantUsageKey"] = "stdlib/public/Darwin/Foundation/URL.swift:307 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLVolumeAvailableCapacityForOpportunisticUsageKey"] = "stdlib/public/Darwin/Foundation/URL.swift:312 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLVolumeIsEncryptedKey"] = "stdlib/public/Darwin/Foundation/URL.swift:404 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLVolumeIsRootFileSystemKey"] = "stdlib/public/Darwin/Foundation/URL.swift:408 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLVolumeSupportsAccessPermissionsKey"] = "stdlib/public/Darwin/Foundation/URL.swift:432 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLVolumeSupportsCompressionKey"] = "stdlib/public/Darwin/Foundation/URL.swift:412 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLVolumeSupportsExclusiveRenamingKey"] = "stdlib/public/Darwin/Foundation/URL.swift:424 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLVolumeSupportsFileCloningKey"] = "stdlib/public/Darwin/Foundation/URL.swift:416 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLVolumeSupportsImmutableFilesKey"] = "stdlib/public/Darwin/Foundation/URL.swift:428 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_NSURLVolumeSupportsSwapRenamingKey"] = "stdlib/public/Darwin/Foundation/URL.swift:420 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["__CFURLComponentsGetURLFragmentAllowedCharacterSet"] = "stdlib/public/Darwin/Foundation/CharacterSet.swift:568 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["__CFURLComponentsGetURLHostAllowedCharacterSet"] = "stdlib/public/Darwin/Foundation/CharacterSet.swift:541 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["__CFURLComponentsGetURLPasswordAllowedCharacterSet"] = "stdlib/public/Darwin/Foundation/CharacterSet.swift:532 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["__CFURLComponentsGetURLPathAllowedCharacterSet"] = "stdlib/public/Darwin/Foundation/CharacterSet.swift:550 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["__CFURLComponentsGetURLQueryAllowedCharacterSet"] = "stdlib/public/Darwin/Foundation/CharacterSet.swift:559 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["__CFURLComponentsGetURLUserAllowedCharacterSet"] = "stdlib/public/Darwin/Foundation/CharacterSet.swift:523 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE)",
        ["_OBJC_CLASS_$_NSUnitConverterLinear"] = "stdlib/public/Darwin/Foundation/Measurement.swift:302,327-352 @ revenant-ios/swift 6378e9214549 (patched/swift-5.4.3-RELEASE; the Codable extension of Measurement is iOS 10.0 and newer at :302; absent from the iOS 6.0 and 6.1.3 dyld caches)",
    },
    ["libswiftMediaPlayer.dylib"] = {
        ["_OBJC_CLASS_$_MPMusicPlayerPlayParameters"] = "stdlib/public/Darwin/MediaPlayer/MPMusicPlayerPlayParameters.swift:16 @ revenant-ios/swift 2747f783c253 (patched/swift-5.2.5-RELEASE; the Codable extension is gated by the availability attribute at :16 and reaches the class only through an instance of it, and the class is declared with a newer availability than the deployment target, so its reference is weak and no instance exists where the class is absent)",
    },
    ["libswiftPhotos.dylib"] = {
        ["_OBJC_CLASS_$_PHFetchResult"] = "stdlib/public/Darwin/Photos/PHChange.swift:18-31 and PHProjectChangeRequest.swift:25 @ revenant-ios/swift 2747f783c253 (patched/swift-5.2.5-RELEASE; the change-details methods are gated by the availability attribute at PHChange.swift:18 and the removal method is reached only through a PHProjectChangeRequest, both of which exist only where the Photos framework does; that framework is weak-linked in packages/s/swift-runtime/xmake.lua)",
        ["_OBJC_CLASS_$_PHFetchResultChangeDetails"] = "stdlib/public/Darwin/Photos/PHChange.swift:18-31 @ revenant-ios/swift 2747f783c253 (patched/swift-5.2.5-RELEASE; the change-details method is gated by the availability attribute at :18 and reached only through a PHChange, which exists only where the Photos framework does; that framework is weak-linked in packages/s/swift-runtime/xmake.lua)",
        ["_OBJC_CLASS_$_PHObjectChangeDetails"] = "stdlib/public/Darwin/Photos/PHChange.swift:18-23 @ revenant-ios/swift 2747f783c253 (patched/swift-5.2.5-RELEASE; the object change-details method is gated by the availability attribute at :18 and reached only through a PHChange, which exists only where the Photos framework does; that framework is weak-linked in packages/s/swift-runtime/xmake.lua)",
    },
    ["libswiftPhotosUI.dylib"] = {
        ["_OBJC_CLASS_$_PHPickerConfiguration"] = "toolchain/src/swift-runtime/overlay/PhotosUI/PhotosUI.swift:77 and :93-94 (the wrapper reads the class's properties at :77 and builds it at :94, both only to pass a configuration to a picker that a program builds; a program that reaches it has the PhotosUI framework of iOS 14 and newer or the class of the Backports (frameworks/Backports/src/Photos/PHPickerConfiguration14.m), and that framework is weak-linked in packages/s/swift-runtime/xmake.lua)",
        ["_OBJC_CLASS_$_PHPickerFilter"] = "toolchain/src/swift-runtime/overlay/PhotosUI/PhotosUI.swift:13-38 (each message to the class sits in a static member that a program calls to name a filter for a picker; a program that reaches it has the PhotosUI framework of iOS 14 and newer or the class of the Backports (frameworks/Backports/src/Photos/PHPickerFilter14.m), and that framework is weak-linked in packages/s/swift-runtime/xmake.lua)",
        ["_OBJC_CLASS_$_PHPickerResult"] = "toolchain/src/swift-runtime/overlay/PhotosUI/PhotosUI.swift:127-155 (the class is reached through the delegate callback of a PHPickerViewController, which delivers results only where the picker exists; a program that reaches it has the PhotosUI framework of iOS 14 and newer or the class of the Backports (frameworks/Backports/src/Photos/PHPickerResult14.m), and that framework is weak-linked in packages/s/swift-runtime/xmake.lua)",
    },
    ["libswiftUIKit.dylib"] = {
        ["_NSURLThumbnailDictionaryKey"] = "stdlib/public/Darwin/UIKit/UIKit_FoundationExtensions.swift.gyb:82 @ revenant-ios/swift 2747f783c253 (patched/swift-5.2.5-RELEASE)",
        ["_UIContentSizeCategoryCompareToCategory"] = "stdlib/public/Darwin/UIKit/UIKit.swift:372 @ revenant-ios/swift 2747f783c253 (patched/swift-5.2.5-RELEASE)",
        ["_OBJC_CLASS_$_UIFontMetrics"] = "stdlib/public/Darwin/UIKit/UIKit.swift:357 @ revenant-ios/swift 2747f783c253 (patched/swift-5.2.5-RELEASE)",
        ["_OBJC_CLASS_$_UIPointerShape"] = "toolchain/src/swift-runtime/overlay/UIKit/RevenantUIKitOverlayShims.h (revenant_pointer_shape_class tests its address; UIKitPointer.swift reaches the class only through the helpers, which call it only when that test passes)",
        ["_UIContentSizeCategoryIsAccessibilityCategory"] = "stdlib/public/Darwin/UIKit/UIKit.swift:367 @ revenant-ios/swift 2747f783c253 (patched/swift-5.2.5-RELEASE)",
    },
    ["TelegramUIFramework"] = {
        ["_UIMenuAutoFill"] = "submodules/TelegramUI/Components/Wallet/WalletSendScreen/Sources/WalletSendAmountField.swift:243-244 @ telegram-build (builder.remove(menu: .autoFill) inside #available(iOS 17.0, *))",
    },
    ["libswiftos.dylib"] = {
        ["_revenant_os_log_named"] = "toolchain/src/swift-runtime/overlay/os/RevenantOSOverlayShims.h (revenant_os_log_linked tests its address; os.swift calls it only when that test passes)",
        ["_revenant_os_log_send"] = "toolchain/src/swift-runtime/overlay/os/RevenantOSOverlayShims.h (revenant_os_log_linked tests its address; os.swift calls it only when that test passes)",
        ["_revenant_os_log_type_enabled"] = "toolchain/src/swift-runtime/overlay/os/RevenantOSOverlayShims.h (revenant_os_log_linked tests its address; os.swift calls it only when that test passes)",
    },
}

PACKAGES = {
    ["swift-system"] = {
        ["libswiftSystem.dylib"] = {
            ["_mach_port_destruct"] = "commit 8158f55678ef of revenant-ios/swift-system (patched/1.8.1, pinned by packages/s/swift-system/xmake.lua:7): Sources/CSystem/csystem_port.c:49 tests the address before the call at :52 (csystem_mach_port_destruct)",
            ["_mach_port_guard"] = "commit 8158f55678ef of revenant-ios/swift-system (patched/1.8.1, pinned by packages/s/swift-system/xmake.lua:7): Sources/CSystem/csystem_port.c:33 tests the address before the call at :36 (csystem_mach_port_guard)",
            ["_mach_port_unguard"] = "commit 8158f55678ef of revenant-ios/swift-system (patched/1.8.1, pinned by packages/s/swift-system/xmake.lua:7): Sources/CSystem/csystem_port.c:41 tests the address before the call at :44 (csystem_mach_port_unguard)",
        },
    },
}

function compare(found, opt)
    opt = opt or {}
    local problems = {}
    local tested = compat.guarded()
    local known = merged()
    local imports = opt.imports or {}
    local exported = opt.exported or {}
    local where = string.format("at %s", tostring(opt.minimum or "an unstated release"))
    for _, library in ipairs(table.orderkeys(found)) do
        local recorded = known[library] or {}
        for _, symbol in ipairs(found[library]) do
            if tested[symbol:sub(2)] then
                if recorded[symbol] then
                    table.insert(problems, string.format("apple.runtime_guards records %s for %s, which apple.compat's GUARDED already answers for every image", symbol, library))
                end
            elseif not recorded[symbol] then
                table.insert(problems, string.format("%s weakly imports %s, which no library of the runtime exports, and apple.runtime_guards records no guard for it", library, symbol))
            end
        end
    end
    for _, library in ipairs(table.orderkeys(known)) do
        if found[library] then
            local strong = imports[library] or {}
            local weak = {}
            for _, symbol in ipairs(found[library]) do
                weak[symbol] = true
            end
            for _, symbol in ipairs(table.orderkeys(known[library])) do
                if opt.exact and not weak[symbol] then
                    table.insert(problems, string.format("apple.runtime_guards records %s for %s, which the build does not import as a weak import nothing it carries exports", symbol, library))
                elseif strong[symbol] == false then
                    local minimum_has = opt.minimum_exports ~= nil and opt.minimum_exports(symbol)
                    if not exported[symbol] and not minimum_has then
                        table.insert(problems, string.format("apple.runtime_guards records %s for %s, which imports it strongly " ..
                                                            "%s, and neither a library the process carries nor the system of that release exports it: the image cannot be loaded", symbol, library, where))
                    end
                elseif strong[symbol] == nil and not imports[library] then
                    table.insert(problems, string.format("apple.runtime_guards records %s for %s and the build's own imports were " ..
                                                        "not given, so nothing says whether it holds", symbol, library))
                end
            end
        end
    end
    return problems
end

function merged()
    local all = {}
    for _, library in ipairs(table.orderkeys(GUARDS)) do
        all[library] = GUARDS[library]
    end
    for _, package in ipairs(table.orderkeys(PACKAGES)) do
        for _, library in ipairs(table.orderkeys(PACKAGES[package])) do
            if all[library] then
                raise("apple.runtime_guards declares the rows of %s twice, once for %s", library, package)
            end
            all[library] = PACKAGES[package][library]
        end
    end
    return all
end

function guards()
    return merged()
end

function rows(library)
    return merged()[library] or {}
end

function declares(package)
    return PACKAGES[package] ~= nil
end
