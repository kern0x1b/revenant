if not is_plat("iphoneos") or (get_config("component") ~= "" and get_config("component") ~= "packages") then
    return
end

local here = os.scriptdir()

add_requires("revenant@sdwebimage 5.21.7", {alias = "sdwebimage"})
add_requires("revenant@libwebp 1.6.0", {alias = "libwebp"})
add_requires("revenant@sdwebimage-webp 0.14.6", {alias = "sdwebimage-webp"})
add_requires("revenant@zxingobjc 3.6.4", {alias = "zxingobjc"})
add_requires("revenant@libsql 0.5.0", {alias = "libsql"})
includes("rnscreens.lua")
includes("hermes.lua")

local SUITES = {
    {name = "sdwebimage", source = "sdwebimage.m", packages = {"sdwebimage"}, mflags = {"-fobjc-arc"},
     frameworks = {"Foundation", "ImageIO"}},
    {name = "sdwebimage_webp", source = "sdwebimage_webp.m", packages = {"sdwebimage-webp", "sdwebimage", "libwebp"}, mflags = {"-fobjc-arc"},
     frameworks = {"Foundation", "UIKit", "ImageIO", "CoreGraphics", "QuartzCore", "CoreImage", "Accelerate", "CoreServices", "MobileCoreServices", "CoreVideo"}},
    {name = "libwebp", source = "libwebp.c", packages = {"libwebp"}, cflags = {}},
    {name = "zxingobjc", source = "zxingobjc.m", packages = {"zxingobjc"}, mflags = {"-fobjc-arc"},
     defines = {"ZXINGOBJC_USE_SUBSPECS", "ZXINGOBJC_ONED", "ZXINGOBJC_PDF417"},
     frameworks = {"Foundation", "AVFoundation", "CoreGraphics", "CoreMedia", "CoreVideo", "ImageIO", "QuartzCore"}},
}

local names = {}
for _, suite in ipairs(SUITES) do
    table.insert(names, suite.name)
    target(suite.name)
        add_rules("revenant::apple-ios")
        set_kind("binary")
        set_default(false)
        add_files(path.join(here, suite.source))
        add_packages(table.unpack(suite.packages))
        add_defines(table.unpack(suite.defines or {}))
        add_mflags(table.unpack(suite.mflags or {}))
        add_frameworks(table.unpack(suite.frameworks or {}))
    target_end()
end

table.insert(names, "rnscreens")

local addon = path.join(here, "..", "addon")

target("libsql")
    set_kind("phony")
    set_default(false)
    add_packages("libsql")
    add_tests("imports")
    on_test(function (target, opt)
        local libsql = import("libsql_test", {rootdir = addon, anonymous = true})
        local failures = libsql.failures({libsql = target:pkg("libsql")})
        for _, failure in ipairs(failures) do
            cprint("${red}libsql: %s", failure)
        end
        return #failures == 0
    end)
target_end()

target("packages")
    set_kind("phony")
    set_default(false)
    add_deps(table.unpack(names))
    for _, name in ipairs(names) do
        add_tests(name)
    end
    on_test(function (target, opt)
        local name = path.filename(opt.name)
        local probe = import("revenant.apple.probe", {anonymous = true})
        local built = import("core.project.project").target(name):targetfile()
        if not os.isfile(built) then
            opt.errors = name .. " did not build against armv7 iOS 6"
            return false
        end
        probe.require_architecture(built, "armv7")
        return true
    end)
target_end()

-- Each Swift backport package of the table in toolchain/modules/revenant/apple/backports.lua installs on its own for
-- iphoneos armv7, so a recipe that names a target the Backports project no longer has fails here.
target("backports_install")
    set_kind("phony")
    set_default(false)
    add_tests("install")
    on_test(function (target, opt)
        local modules = path.join(here, "..", "..", "modules", "revenant")
        local packages = import("apple.backports", {rootdir = modules, anonymous = true}).framework_packages()
        local root = path.absolute(path.join(here, "..", "..", ".."))
        local addon = path.join(here, "..", "addon")
        local failures = {}
        for _, framework in ipairs(table.orderkeys(packages)) do
            local name = packages[framework]
            local scratch = import("fixtures", {rootdir = addon, anonymous = true}).scratch()
            for _, failure in ipairs(import("backports_install", {rootdir = here, anonymous = true}).failures({
                package = name, xmake = os.programfile(), root = root, scratch = scratch})) do
                table.insert(failures, failure)
            end
        end
        for _, failure in ipairs(failures) do
            cprint("${red}%s", failure)
        end
        return #failures == 0
    end)
target_end()
