set_project("revenant")
set_xmakever("3.1.3")

add_rules("mode.release", "mode.debug")
add_rules("plugin.compile_commands.autoupdate", {outputdir = "build"})
set_defaultmode("release")

add_requireconfs("**.ninja", {override = true, kind = "binary", host = true, public = false})

option("component", {type = "string", default = "", showmenu = true,
                     description = "Configure only this component and what it needs, for example Backports or Combine; empty configures every component."})
option("apple_sdk", {type = "string", default = "", showmenu = true,
                     description = "The iPhoneOS SDK version, 16.4 or 26.2; empty takes 26.2, the one SDK every configure uses."})

local component = get_config("component")
local whole = component == ""

add_repositories("revenant " .. (os.getenv("REVENANT_REPO") or "."))
add_repositories("xmake-luals https://github.com/gabriel-andreescu/xmake-luals.git")
add_addons("xmake-luals 0.1.1")
includes("@addon/xmake-luals/luals")
includes("toolchain")

option("tests", {type = "string", default = "host", values = {"host", "device"}, showmenu = true,
                 description = "Which tests are declared: host, the default, is what a host can run once the packages are installed; device adds the tests that need a device, an emulator image or firmware."})

option("emulate", {default = false, showmenu = true,
                   description = "Require the emulator, so that xmake emulate installs this project's packages into an emulated device and runs them there."})

set_config("apple_minimum", "6.0")
if is_plat("iphoneos") then
    includes(path.join("toolchain", "includes", "apple-ios"))
    local named = get_config("apple_sdk") or ""
    local sdk = named ~= "" and named or apple_sdk_release()
    for _, name in ipairs({"activitykit", "appintents", "authenticationservices", "backports", "cloudkit", "createml", "cryptokit", "iosurface", "musickit", "network", "realityfoundation", "realitykit", "spatial", "storekit", "swift-data", "swiftui", "tipkit", "translation", "uniformtypeidentifiers", "weatherkit", "widgetkit"}) do
        add_requireconfs(name, {configs = {apple_sdk = sdk}})
        add_requireconfs("**." .. name, {configs = {apple_sdk = sdk}})
    end
    includes("toolchain/src/guest")
    includes("toolchain/src/guest-memory")
    if has_config("emulate") then
        includes(path.join("toolchain", "includes", "emulate"))
    end
    if whole then
        add_requires("revenant@swift-runtime", {alias = "swift-runtime"})
        add_requires("revenant@libcxx", {alias = "libcxx"})
    end
    add_requires("revenant@apple-compat", {alias = "apple-compat"})
end

includes("toolchain/tests/suites.lua")
includes("frameworks/Backports")
includes("frameworks/ReactNative")
includes("toolchain/neon", "frameworks/Combine", "frameworks/SwiftUI", "frameworks/WebKit", "toolchain/src/render-png", "toolchain/tests")
on_config(function () import("revenant.binding", {anonymous = true}).check() end)

if whole then
    target("repository")
        set_kind("phony")
        set_default(false)
        add_tests("copied_text")
        add_tests("credentials")
        on_test(function (target, opt)
            local root = os.projectdir()
            local commands = {credentials = {path.join(root, "agent-skills", "tests", "credentials.lua"), "test"},
                              copied_text = {path.join(root, "agent-skills", "tests", "copied_text.lua"), "test"}}
            local ok = os.execv(os.programfile(), table.join({"l", "-P", root}, commands[path.filename(opt.name)]), {try = true, curdir = root})
            if ok ~= 0 then
                opt.errors = path.filename(opt.name) .. " failed"
            end
            return ok == 0
        end)
    target_end()
end
