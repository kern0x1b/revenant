package("swift-data")
    set_homepage("https://github.com/kern0x1b/revenant/tree/main/frameworks/Backports")
    set_description("SwiftData for the port's armv7 releases: Schema, ModelConfiguration, ModelContainer, ModelContext, FetchDescriptor and PersistentIdentifier over the device's own Core Data, built against the revenant@swift-runtime a port carries")
    set_license("Apache-2.0")
    set_policy("package.strict_compatibility", true)
    add_configs("apple_sdk", {description = "The iPhoneOS SDK the generated project names: the one the consumer installed, so the package is not built against a second SDK.", type = "string"})

    includes(path.join(os.scriptdir(), "port", "digest.lua"))
    add_configs("recipe", {description = "The digest of this recipe and the SwiftData sources it builds, so a changed declaration is a different package.", default = swift_data_sources_digest, type = "string", readonly = true})

    on_load("iphoneos", function (package)
        local toolchain = assert(package:toolchains(), "swift-data is built with the apple-ios toolchain")[1]
        toolchain:load()
        raise("swift-data is not yet backported to iOS %s: DefaultStore.swift imports FoundationEssentials, which the iOS 6 SDK does not provide; see the open gaps in frameworks/Backports/README.md", toolchain:config("deployment"))
        package:add("deps", "revenant@swift-runtime", {alias = "swift-runtime"})
        package:add("links", "SwiftData")
        package:add("frameworks", "CoreData", "Foundation", "CoreFoundation")
    end)

    on_install("iphoneos", function (package)
        local root = path.translate(path.join(package:scriptdir(), "..", "..", ".."))
        import("@addon.revenant.apple.wrapper", {anonymous = true}).install(package, {root = root,
            includes = {path.join(root, "frameworks", "Backports", "src", "Swift")}, targets = {"SwiftData"}, modules = true})
    end)
