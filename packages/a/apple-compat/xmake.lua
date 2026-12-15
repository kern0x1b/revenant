package("apple-compat")
    set_homepage("https://github.com/revenant-ios/revenant/tree/main/toolchain")
    set_description("What a current library calls and an old Apple system does not have, provided as hidden definitions linked into the image that calls them")
    set_license("MIT")
    set_policy("package.strict_compatibility", true)
    add_configs("apple_sdk", {description = "The iPhoneOS SDK the generated project names: the one the consumer installed, so the package is not built against a second SDK.", type = "string"})


    on_load("iphoneos", function (package)
        local architectures = import("@addon.toolchain.revenant.apple.architectures", {anonymous = true})
        local compat = import("@addon.toolchain.revenant.apple.compat", {anonymous = true})
        local symbols, sharing = compat.needed(architectures.package_deployment(package))
        package:data_set("provided", symbols)
        package:data_set("process_wide", sharing)
        if #symbols > 0 then
            package:add("links", "apple-compat")
        end
    end)

    on_install("iphoneos", function (package)
        local toolchain = package:toolchains()[1]
        toolchain:load()
        local data = import("@addon.toolchain.revenant.data", {anonymous = true})
        local wrapper = import("@addon.toolchain.revenant.apple.wrapper", {anonymous = true})
        local recipes = import("@addon.toolchain.revenant.package_recipes", {anonymous = true})
        local project = recipes.compat_project(package)
        os.mkdir(project)
        local lines = wrapper.preamble(package, {lines = {"set_config(\"apple_compat_only\", true)"}})
        table.join2(lines, {
            "option(\"component\", {type = \"string\", default = \"\"})",
            "includes(\"" .. path.join(package:scriptdir(), "..", "..", "..", "frameworks", "AppleCompat", "src", "apple-compat") .. "\")",
            "set_defaultplat(\"iphoneos\")",
            "set_defaultarchs(\"iphoneos|" .. package:arch() .. "\")",
            ""})
        io.writefile(path.join(project, "xmake.lua"), table.concat(lines, "\n"))
        if #(package:data("provided") or {}) > 0 then
            os.vrunv(os.programfile(), {"f", "-P", project, "-p", "iphoneos", "-a", package:arch(), "-m", "release", "-y"}, {curdir = project})
            os.vrunv(os.programfile(), {"build", "-P", project, "-y", "apple-compat"}, {curdir = project, envs = {REVENANT_RELEASE = "1"}})
            os.vrunv(os.programfile(), {"install", "-P", project, "-y", "-o", package:installdir(), "apple-compat"}, {curdir = project})
        end
        os.vcp(data.licence(), package:installdir("licenses"))
    end)
