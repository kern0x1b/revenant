function stub()
    local layout = import("@addon.revenant.apple.device_layout", {anonymous = true})
    return {
        {
            library = "UIKitBackports",
            installName = layout.lib("org.revenant.backports") .. "/libUIKitBackports.dylib",
            targets = {"armv7-ios", "arm64-ios", "arm64e-ios"},
            objcClasses = {"UTType"},
            symbols = {},
        },
    }
end
