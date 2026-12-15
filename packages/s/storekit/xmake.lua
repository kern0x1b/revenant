package("storekit")
    set_homepage("https://github.com/revenant-ios/revenant/tree/main/frameworks/Backports")
    set_description("The StoreKit Swift overlay as one dylib a port writes `import StoreKit` for, built against the revenant@swift-runtime a port carries: AppStore.showManageSubscriptions(in:), which opens the Settings pane for iTunes and App Stores through openURL, where iOS 6 keeps the Apple ID and its subscriptions")
    set_license("MIT")
    set_policy("package.strict_compatibility", true)
    add_configs("apple_sdk", {description = "The iPhoneOS SDK the generated project names: the one the consumer installed, so the package is not built against a second SDK.", type = "string"})


    on_load("iphoneos", function (package)
        package:add("deps", "revenant@swift-runtime", {alias = "swift-runtime"})
        package:add("links", "swiftStoreKit")
        package:add("frameworks", "UIKit", "Foundation")
    end)

    on_install("iphoneos", function (package)
        local root = path.translate(path.join(package:scriptdir(), "..", "..", ".."))
        import("@addon.toolchain.revenant.apple.wrapper", {anonymous = true}).install(package, {root = root,
            includes = {path.join(root, "frameworks", "Backports", "src", "Swift")}, targets = {"swiftStoreKit"}, modules = true})
    end)
