package("swiftui")
    set_homepage("https://github.com/kern0x1b/revenant/tree/main/frameworks/SwiftUI")
    set_description("Revenant's SwiftUI for iOS 6 as a module and a static library a port imports, with Apple's module name, built against the revenant@swift-runtime and revenant@combine a port carries")
    set_license("MIT")
    set_policy("package.strict_compatibility", true)
    add_configs("apple_sdk", {description = "The iPhoneOS SDK the generated project names: the one the consumer installed, so the package is not built against a second SDK.", type = "string"})

    add_configs("shared", {description = "Compile and link against a shared swift-runtime and a shared combine, whose libraries the result binds by their absolute install names. The package is not yet one of a Debian package: it writes no shared-packages description.", default = false, type = "boolean"})
    includes(path.join(os.scriptdir(), "port", "digest.lua"))
    add_configs("sources", {description = "The digest of this recipe and the SwiftUI sources it builds, so a changed source is a different package.", default = swiftui_sources_digest, type = "string", readonly = true})

    on_load("iphoneos", function (package)
        package:add("deps", "revenant@swift-runtime", {alias = "swift-runtime", configs = {shared = package:config("shared") or nil}})
        package:add("deps", "revenant@combine", {alias = "combine", configs = {shared = package:config("shared") or nil}})
        package:add("links", "SwiftUI")
        package:add("frameworks", "UIKit", "CoreGraphics", "QuartzCore", "CoreData", "CoreImage", "Foundation", "CoreFoundation")
    end)

    on_install("iphoneos", function (package)
        local toolchain = assert(package:toolchains(), "SwiftUI is built with the apple-ios toolchain")[1]
        toolchain:load()
        import("core.package.addon")
        local revenant = addon.addons()[addon.dirname("revenant")] or raise("SwiftUI is built with the revenant addon's rules, and no revenant addon is installed")
        local root = path.translate(path.join(package:scriptdir(), "..", "..", ".."))
        local recipes = import("@addon.revenant.package_recipes", {anonymous = true})
        local project = path.join(recipes.build_folder(package), "swiftui")
        local shared = package:config("shared") and ", configs = {shared = true}" or ""
        local packaged = package:config("shared") and ", configs = {packaged = true}" or ""
        os.mkdir(project)
        io.writefile(path.join(project, "xmake.lua"), table.concat({
            "add_repositories(\"revenant " .. root .. "\")",
            "add_addons(\"revenant\", {sourcedir = \"" .. path.join(root, "toolchain") .. "\"})",
            "set_config(\"apple_minimum\", \"" .. toolchain:config("deployment") .. "\")",
            "set_config(\"apple_sdk\", \"" .. package:config("apple_sdk") .. "\")",
            "includes(\"@addon/revenant/apple-ios\")",
            "option(\"component\", {type = \"string\", default = \"SwiftUI\"})",
            "add_requires(\"revenant@swift-runtime\", {alias = \"swift-runtime\"" .. shared .. "})",
            "add_requires(\"revenant@libcxx\", {alias = \"libcxx\"" .. packaged .. "})",
            "add_requires(\"revenant@combine\", {alias = \"combine\"" .. shared .. "})",
            "add_requires(\"revenant@backports\", {alias = \"backports\"})",
            package:config("shared") and "add_requireconfs(\"**.libcxx\", {configs = {packaged = true}})" or "",
            "includes(\"" .. path.join(root, "frameworks", "Backports") .. "\")",
            "includes(\"" .. path.join(root, "frameworks", "SwiftUI") .. "\")",
            "target(\"SwiftUI\")",
            "    add_values(\"swift.flags\", \"-module-cache-path\", \"" .. path.join(project, "build", "modulecache") .. "\")",
            "target_end()",
            "set_defaultplat(\"iphoneos\")",
            "set_defaultarchs(\"iphoneos|" .. package:arch() .. "\")",
            ""}, "\n"))
        io.save(path.join(project, "xmake-addons.lock"), {__meta__ = {version = "1.0"}, revenant = {version = revenant.version}})
        local backports = {REVENANT_BACKPORTS_LIBRARIES = "MapKitBackports"}
        os.vrunv(os.programfile(), {"f", "-P", project, "-p", "iphoneos", "-a", package:arch(), "-m", "release", "-y"}, {curdir = project, envs = backports})
        os.vrunv(os.programfile(), {"build", "-P", project, "-y", "SwiftUI"}, {curdir = project, envs = table.join(backports, {REVENANT_RELEASE = "1"})})
        os.vrunv(os.programfile(), {"install", "-P", project, "-y", "-o", package:installdir(), "SwiftUI"}, {curdir = project, envs = backports})
        package:setenv("REVENANT_SWIFT_MODULES", path.join(package:installdir("lib"), "swift", "iphoneos"))
    end)

    on_test(function (package)
        assert(os.isfile(path.join(package:installdir("lib"), "libSwiftUI.a")))
        assert(os.isdir(path.join(package:installdir("lib"), "swift", "iphoneos", "SwiftUI.swiftmodule")))
    end)
