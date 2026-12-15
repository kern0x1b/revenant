package("iosurface")
    set_homepage("https://github.com/revenant-ios/revenant/tree/main/frameworks/Backports")
    set_description("The IOSurface type of iOS 11, as one static Swift module a port writes `import IOSurface` for: the type is IOSurfaceRef, which the iOS 6 SDK declares, built against the revenant@swift-runtime a port carries")
    set_license("MIT")
    set_policy("package.strict_compatibility", true)
    add_configs("apple_sdk", {description = "The iPhoneOS SDK the generated project names: the one the consumer installed, so the package is not built against a second SDK.", type = "string"})


    on_load("iphoneos", function (package)
        package:add("deps", "revenant@swift-runtime", {alias = "swift-runtime"})
        package:add("links", "IOSurface")
    end)

    on_install("iphoneos", function (package)
        local root = path.translate(path.join(package:scriptdir(), "..", "..", ".."))
        import("@addon.toolchain.revenant.apple.wrapper", {anonymous = true}).install(package, {root = root,
            includes = {path.join(root, "frameworks", "Backports", "src", "Swift")}, targets = {"IOSurface"}, modules = true})
    end)
