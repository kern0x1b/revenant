import("compat")

GUARDS = {
    ["libswiftAVFoundation.dylib"] = {
        ["_OBJC_CLASS_$_AVZoomRange"] = "toolchain/src/swift-runtime/overlay/AVFoundation/AVCaptureRefinements.swift:46 and :52 (the zoom-range accessors are gated by the availability attributes at :43 and :49, which a caller must pass before it reads them)",
    },
    ["libswiftCore.dylib"] = {
        ["__dyld_is_objc_constant"] = "stdlib/public/stubs/FoundationHelpers.mm:124 @ swiftlang/swift b8189d766d86ad7fc8106787d6ce9e402f38dd72",
        ["__objc_realizeClassFromSwift"] = "packages/s/swift-runtime/patches/realize-a-pure-objc-class-before-objc-realize-class-from-swift.patch:20-23 (weak check and swift_getInitializedObjCClass fallback)",
        ["_objc_addLoadImageFunc"] = "stdlib/public/runtime/ImageInspectionMachO.cpp:239-240 @ swiftlang/swift b8189d766d86ad7fc8106787d6ce9e402f38dd72 (weak check before registration)",
        ["_objc_readClassPair"] = "packages/s/swift-runtime/patches/realize-a-class-before-objc-read-class-pair.patch:15-16",
        ["_objc_setHook_getClass"] = "stdlib/public/runtime/MetadataLookup.cpp:3297 @ swiftlang/swift b8189d766d86ad7fc8106787d6ce9e402f38dd72",
        ["_objc_setHook_getImageName"] = "stdlib/public/runtime/ObjCRuntimeGetImageNameFromClass.mm:361 @ swiftlang/swift b8189d766d86ad7fc8106787d6ce9e402f38dd72",
        ["_objc_setHook_lazyClassNamer"] = "stdlib/public/runtime/Metadata.cpp:3844 @ swiftlang/swift b8189d766d86ad7fc8106787d6ce9e402f38dd72",
    },
    ["libswiftCoreGraphics.dylib"] = {
        ["_kCGColorSpaceSRGB"] = "stdlib/public/Darwin/CoreGraphics/CoreGraphics.swift:80 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
    },
    ["libswiftDispatch.dylib"] = {
        ["__dispatch_data_destructor_munmap"] = "packages/s/swift-runtime/patches/overlays/the-overlay-of-dispatch-unmaps-its-data-where-a-release-before-7-has-none.patch:72 (weak symbol check)",
        ["__dispatch_source_type_data_replace"] = "packages/s/swift-runtime/patches/overlays/the-overlay-of-dispatch-keeps-the-data-of-a-release-before-11s-replace-source.patch:117-120 and :160 (weak-source check and DATA_OR fallback)",
        ["__dispatch_source_type_memorypressure"] = "packages/s/swift-runtime/patches/overlays/the-overlay-of-dispatch-makes-memory-pressure-a-release-before-8-reports.patch:140-144 and :177 (weak-source check and DATA_OR fallback)",
        ["__dispatch_source_type_vm"] = "packages/s/swift-runtime/patches/overlays/the-overlay-of-dispatch-makes-memory-pressure-a-release-before-8-reports.patch (the shim declares it weak and asks for it only where the newer type is NULL)",
        ["_dispatch_queue_attr_make_with_qos_class"] = "stdlib/public/Darwin/Dispatch/Queue.swift:155 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_dispatch_queue_create_with_target$V2"] = "stdlib/public/Darwin/Dispatch/Queue.swift:159 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_dispatch_queue_get_qos_class"] = "stdlib/public/Darwin/Dispatch/Queue.swift:466 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
    },
    ["libswiftFoundation.dylib"] = {
        ["_NSCalendarIdentifierIslamicTabular"] = "stdlib/public/Darwin/Foundation/Calendar.swift:974 (and :1014) @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSCalendarIdentifierIslamicUmmAlQura"] = "stdlib/public/Darwin/Foundation/Calendar.swift:974 (and :1014) @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSDataDeallocatorFree"] = "patch packages/s/swift-runtime/patches/overlays/the-overlay-of-foundation-asks-for-ios-7-where-it-reaches-ios-7.patch:40",
        ["_NSDataDeallocatorUnmap"] = "patch packages/s/swift-runtime/patches/overlays/the-overlay-of-foundation-asks-for-ios-7-where-it-reaches-ios-7.patch:40",
        ["_NSDataDeallocatorVM"] = "patch packages/s/swift-runtime/patches/overlays/the-overlay-of-foundation-asks-for-ios-7-where-it-reaches-ios-7.patch:40",
        ["_OBJC_CLASS_$_NSDateInterval"] = "stdlib/public/Darwin/Foundation/DateInterval.swift:17,190-198 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE; DateInterval is iOS 10.0 and newer at :17, so no iOS 6 program can hold one to bridge; absent from the iOS 6.0 and 6.1.3 dyld caches)",
        ["_OBJC_CLASS_$_NSISO8601DateFormatter"] = "stdlib/public/Darwin/Foundation/JSONEncoder.swift:99-100,800-804,1053-1054,2400-2409,2552-2554 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE; the iso8601 cases of DateEncodingStrategy and DateDecodingStrategy are iOS 10.0 and newer at :99 and :1053, so no iOS 6 program selects the path; absent from the iOS 6.0 and 6.1.3 dyld caches)",
        ["_OBJC_CLASS_$_NSOrderedCollectionChange"] = "stdlib/public/Darwin/Foundation/NSOrderedCollectionDifference.swift:16,19-24 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE; the bridging is iOS 13 and newer at :16; absent from the iOS 6.0 and 6.1.3 dyld caches)",
        ["_OBJC_CLASS_$_NSOrderedCollectionDifference"] = "stdlib/public/Darwin/Foundation/NSOrderedCollectionDifference.swift:69,72-73 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE; the bridging is iOS 13 and newer at :69; absent from the iOS 6.0 and 6.1.3 dyld caches)",
        ["_OBJC_CLASS_$_NSPersonNameComponents"] = "stdlib/public/Darwin/Foundation/PersonNameComponents.swift:15,110-117 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE; PersonNameComponents is iOS 9.0 and newer at :15, and its bridging is the extension at :110; absent from the iOS 6.0 and 6.1.3 dyld caches)",
        ["_OBJC_CLASS_$_NSPresentationIntent"] = "toolchain/src/swift-runtime/overlay/Foundation/PresentationIntent.swift:239,281,314,336 (Objective-C bridging extensions are available from iOS 15)",
        ["_NSURLAddedToDirectoryDateKey"] = "stdlib/public/Darwin/Foundation/URL.swift:267 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLCanonicalPathKey"] = "stdlib/public/Darwin/Foundation/URL.swift:248 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLDocumentIdentifierKey"] = "stdlib/public/Darwin/Foundation/URL.swift:263 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLErrorBackgroundTaskCancelledReasonKey"] = "stdlib/public/Darwin/Foundation/NSError.swift:2025 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLErrorNetworkUnavailableReasonKey"] = "stdlib/public/Darwin/Foundation/NSError.swift:2031 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLFileProtectionKey"] = "stdlib/public/Darwin/Foundation/URL.swift:491 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLGenerationIdentifierKey"] = "stdlib/public/Darwin/Foundation/URL.swift:257 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLIsApplicationKey"] = "stdlib/public/Darwin/Foundation/URL.swift:124 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLSessionDownloadTaskResumeData"] = "stdlib/public/Darwin/Foundation/NSError.swift:2037 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_OBJC_CLASS_$_NSURLSessionWebSocketMessage"] = "stdlib/public/Darwin/Foundation/URLSession.swift:25,27 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE; the WebSocket task's send creates the message at :25 and :27, and apple.lowered lowers the extension that holds it and declares the class weak_import, which the Backports alias exports; absent from the iOS 6.0 and 6.1.3 dyld caches)",
        ["_NSURLUbiquitousItemContainerDisplayNameKey"] = "stdlib/public/Darwin/Foundation/URL.swift:464 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLUbiquitousItemDownloadRequestedKey"] = "stdlib/public/Darwin/Foundation/URL.swift:460 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLUbiquitousItemDownloadingErrorKey"] = "patch packages/s/swift-runtime/patches/overlays/the-overlay-of-foundation-asks-for-ios-7-where-it-reaches-ios-7.patch:275",
        ["_NSURLUbiquitousItemIsSharedKey"] = "stdlib/public/Darwin/Foundation/URL.swift:469 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLUbiquitousItemUploadingErrorKey"] = "patch packages/s/swift-runtime/patches/overlays/the-overlay-of-foundation-asks-for-ios-7-where-it-reaches-ios-7.patch:279",
        ["_NSURLUbiquitousSharedItemCurrentUserPermissionsKey"] = "stdlib/public/Darwin/Foundation/URL.swift:477 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLUbiquitousSharedItemCurrentUserRoleKey"] = "stdlib/public/Darwin/Foundation/URL.swift:473 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLUbiquitousSharedItemMostRecentEditorNameComponentsKey"] = "stdlib/public/Darwin/Foundation/URL.swift:485 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLUbiquitousSharedItemOwnerNameComponentsKey"] = "stdlib/public/Darwin/Foundation/URL.swift:481 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLVolumeAvailableCapacityForImportantUsageKey"] = "stdlib/public/Darwin/Foundation/URL.swift:307 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLVolumeAvailableCapacityForOpportunisticUsageKey"] = "stdlib/public/Darwin/Foundation/URL.swift:312 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLVolumeIsEncryptedKey"] = "stdlib/public/Darwin/Foundation/URL.swift:404 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLVolumeIsRootFileSystemKey"] = "stdlib/public/Darwin/Foundation/URL.swift:408 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLVolumeSupportsAccessPermissionsKey"] = "stdlib/public/Darwin/Foundation/URL.swift:432 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLVolumeSupportsCompressionKey"] = "stdlib/public/Darwin/Foundation/URL.swift:412 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLVolumeSupportsExclusiveRenamingKey"] = "stdlib/public/Darwin/Foundation/URL.swift:424 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLVolumeSupportsFileCloningKey"] = "stdlib/public/Darwin/Foundation/URL.swift:416 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLVolumeSupportsImmutableFilesKey"] = "stdlib/public/Darwin/Foundation/URL.swift:428 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_NSURLVolumeSupportsSwapRenamingKey"] = "stdlib/public/Darwin/Foundation/URL.swift:420 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["__CFURLComponentsGetURLFragmentAllowedCharacterSet"] = "stdlib/public/Darwin/Foundation/CharacterSet.swift:568 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["__CFURLComponentsGetURLHostAllowedCharacterSet"] = "stdlib/public/Darwin/Foundation/CharacterSet.swift:541 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["__CFURLComponentsGetURLPasswordAllowedCharacterSet"] = "stdlib/public/Darwin/Foundation/CharacterSet.swift:532 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["__CFURLComponentsGetURLPathAllowedCharacterSet"] = "stdlib/public/Darwin/Foundation/CharacterSet.swift:550 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["__CFURLComponentsGetURLQueryAllowedCharacterSet"] = "stdlib/public/Darwin/Foundation/CharacterSet.swift:559 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["__CFURLComponentsGetURLUserAllowedCharacterSet"] = "stdlib/public/Darwin/Foundation/CharacterSet.swift:523 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE)",
        ["_OBJC_CLASS_$_NSUnitConverterLinear"] = "stdlib/public/Darwin/Foundation/Measurement.swift:302,327-352 @ swiftlang/swift 282fe25d1757ff9974ade028d92111acdae6876a (swift-5.4.3-RELEASE; the Codable extension of Measurement is iOS 10.0 and newer at :302; absent from the iOS 6.0 and 6.1.3 dyld caches)",
    },
    ["libswiftMediaPlayer.dylib"] = {
        ["_OBJC_CLASS_$_MPMusicPlayerPlayParameters"] = "stdlib/public/Darwin/MediaPlayer/MPMusicPlayerPlayParameters.swift:16 @ swiftlang/swift 71d85a7c28eed8f46241649a723ddf23989139c6 (the Codable extension is gated by the availability attribute at :16 and reaches the class only through an instance of it, and the class is declared with a newer availability than the deployment target, so its reference is weak and no instance exists where the class is absent)",
    },
    ["libswiftPhotos.dylib"] = {
        ["_OBJC_CLASS_$_PHFetchResult"] = "stdlib/public/Darwin/Photos/PHChange.swift:18-31 and PHProjectChangeRequest.swift:25 @ swiftlang/swift 71d85a7c28eed8f46241649a723ddf23989139c6 (the change-details methods are gated by the availability attribute at PHChange.swift:18 and the removal method is reached only through a PHProjectChangeRequest, both of which exist only where the Photos framework does; that framework is weak-linked in packages/s/swift-runtime/xmake.lua)",
        ["_OBJC_CLASS_$_PHFetchResultChangeDetails"] = "stdlib/public/Darwin/Photos/PHChange.swift:18-31 @ swiftlang/swift 71d85a7c28eed8f46241649a723ddf23989139c6 (the change-details method is gated by the availability attribute at :18 and reached only through a PHChange, which exists only where the Photos framework does; that framework is weak-linked in packages/s/swift-runtime/xmake.lua)",
        ["_OBJC_CLASS_$_PHObjectChangeDetails"] = "stdlib/public/Darwin/Photos/PHChange.swift:18-23 @ swiftlang/swift 71d85a7c28eed8f46241649a723ddf23989139c6 (the object change-details method is gated by the availability attribute at :18 and reached only through a PHChange, which exists only where the Photos framework does; that framework is weak-linked in packages/s/swift-runtime/xmake.lua)",
    },
    ["libswiftPhotosUI.dylib"] = {
        ["_OBJC_CLASS_$_PHPickerConfiguration"] = "toolchain/src/swift-runtime/overlay/PhotosUI/PhotosUI.swift:77 and :93-94 (the wrapper reads the class's properties at :77 and builds it at :94, both only to pass a configuration to a picker that a program builds; a program that reaches it has the PhotosUI framework of iOS 14 and newer or the class of the Backports (frameworks/Backports/src/Photos/PHPickerConfiguration14.m), and that framework is weak-linked in packages/s/swift-runtime/xmake.lua)",
        ["_OBJC_CLASS_$_PHPickerFilter"] = "toolchain/src/swift-runtime/overlay/PhotosUI/PhotosUI.swift:13-38 (each message to the class sits in a static member that a program calls to name a filter for a picker; a program that reaches it has the PhotosUI framework of iOS 14 and newer or the class of the Backports (frameworks/Backports/src/Photos/PHPickerFilter14.m), and that framework is weak-linked in packages/s/swift-runtime/xmake.lua)",
        ["_OBJC_CLASS_$_PHPickerResult"] = "toolchain/src/swift-runtime/overlay/PhotosUI/PhotosUI.swift:127-155 (the class is reached through the delegate callback of a PHPickerViewController, which delivers results only where the picker exists; a program that reaches it has the PhotosUI framework of iOS 14 and newer or the class of the Backports (frameworks/Backports/src/Photos/PHPickerResult14.m), and that framework is weak-linked in packages/s/swift-runtime/xmake.lua)",
    },
    ["libswiftUIKit.dylib"] = {
        ["_NSURLThumbnailDictionaryKey"] = "stdlib/public/Darwin/UIKit/UIKit_FoundationExtensions.swift.gyb:82 @ swiftlang/swift 71d85a7c28eed8f46241649a723ddf23989139c6 (swift-5.2.5-RELEASE)",
        ["_UIContentSizeCategoryCompareToCategory"] = "stdlib/public/Darwin/UIKit/UIKit.swift:371 @ swiftlang/swift 71d85a7c28eed8f46241649a723ddf23989139c6 (swift-5.2.5-RELEASE)",
        ["_OBJC_CLASS_$_UIFontMetrics"] = "stdlib/public/Darwin/UIKit/UIKit.swift:357 @ swiftlang/swift 71d85a7c28eed8f46241649a723ddf23989139c6 (swift-5.2.5-RELEASE)",
        ["_OBJC_CLASS_$_UIPointerShape"] = "toolchain/src/swift-runtime/overlay/UIKit/RevenantUIKitOverlayShims.h (revenant_pointer_shape_class tests its address; UIKitPointer.swift reaches the class only through the helpers, which call it only when that test passes)",
        ["_UIContentSizeCategoryIsAccessibilityCategory"] = "stdlib/public/Darwin/UIKit/UIKit.swift:366 @ swiftlang/swift 71d85a7c28eed8f46241649a723ddf23989139c6 (swift-5.2.5-RELEASE)",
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
            ["_mach_port_destruct"] = "patch packages/s/swift-system/patches/route-the-libc-calls-through-csystem.patch:53 (csystem_mach_port_destruct tests the address at :53 before the call at :56)",
            ["_mach_port_guard"] = "patch packages/s/swift-system/patches/route-the-libc-calls-through-csystem.patch:37 (csystem_mach_port_guard tests the address at :37 before the call at :40)",
            ["_mach_port_unguard"] = "patch packages/s/swift-system/patches/route-the-libc-calls-through-csystem.patch:45 (csystem_mach_port_unguard tests the address at :45 before the call at :48)",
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
