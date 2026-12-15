function fork()
    return {
        "LICENSE.txt",
        "Runtimes/Core/CMakeLists.txt",
        "Runtimes/Resync.cmake",
        "Runtimes/Supplemental/StringProcessing/_RegexParser",
        "stdlib/public/Cxx",
        "stdlib/public/SwiftShims/swift/shims/LibcOverlayShims.h",
        "stdlib/toolchain/legacy_layouts/iphoneos/layouts-arm64.yaml",
        "stdlib/toolchain/legacy_layouts/iphoneos/layouts-armv7.yaml",
    }
end

function overlays()
    return {
        "stdlib/public/Platform/Platform.swift",
        "stdlib/public/Platform/TiocConstants.swift",
        "stdlib/public/Platform/MachError.swift",
        "stdlib/public/Platform/tgmath.swift.gyb",
        "stdlib/public/Platform/Darwin.swift.gyb",
        "stdlib/public/SwiftShims/DispatchOverlayShims.h",
        "stdlib/public/SwiftShims/FoundationShimSupport.h",
        "stdlib/public/Darwin/Foundation/NSData+DataProtocol.swift",
        "stdlib/public/Darwin/Dispatch/Dispatch.mm",
        "stdlib/public/Darwin/CoreGraphics/CGFloat.swift.gyb",
    }
end

function uikit()
    return {
        "stdlib/public/SwiftShims/UIKitOverlayShims.h",
        "stdlib/public/Darwin/UIKit/UIKit.swift",
        "stdlib/public/Darwin/UIKit/DesignatedInitializers.mm",
        "stdlib/public/Darwin/CoreMedia",
        "stdlib/public/Darwin/Photos",
        "stdlib/public/Darwin/AVFoundation",
        "stdlib/public/Darwin/MediaPlayer",
        "stdlib/public/Darwin/CoreAudio",
        "stdlib/public/Darwin/CoreData",
    }
end
