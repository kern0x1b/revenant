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

add_repositories("xmake-luals https://github.com/gabriel-andreescu/xmake-luals.git")
add_addons("xmake-luals 0.1.1")
includes("@addon/xmake-luals/luals")

option("tests", {type = "string", default = "host", values = {"host", "device"}, showmenu = true,
                 description = "Which tests are declared: host, the default, is what a host can run once the packages are installed; device adds the tests that need a device, an emulator image or firmware."})

option("emulate", {default = false, showmenu = true,
                   description = "Require the emulator, so that xmake emulate installs this project's packages into an emulated device and runs them there."})

set_config("apple_minimum", "6.0")
includes("pin.lua")

if is_plat("iphoneos") then
    local named = get_config("apple_sdk") or ""
    local sdk = named ~= "" and named or apple_sdk_release()
    for _, name in ipairs({"activitykit", "appintents", "authenticationservices", "backports", "cloudkit", "createml", "cryptokit", "iosurface", "musickit", "network", "realityfoundation", "realitykit", "spatial", "storekit", "swift-data", "swiftui", "tipkit", "translation", "uniformtypeidentifiers", "weatherkit", "widgetkit"}) do
        add_requireconfs(name, {configs = {apple_sdk = sdk}})
        add_requireconfs("**." .. name, {configs = {apple_sdk = sdk}})
    end
    includes("frameworks/EmulatorGuest")
    if toolchain_ready() then
        includes(toolchain_path("src", "guest-memory"))
    end
    if whole then
        add_requires("revenant@swift-runtime", {alias = "swift-runtime"})
        add_requires("revenant@libcxx", {alias = "libcxx"})
    end
    add_requires("revenant@apple-compat", {alias = "apple-compat"})
end

includes("frameworks/ReactNative")
includes("frameworks/Combine", "frameworks/SwiftUI")
if toolchain_ready() then
    includes("frameworks/SwiftRuntime", "frameworks/AppleCompat", "frameworks/Backports", "frameworks/WebKit")
    includes(toolchain_path("neon"), toolchain_path("src", "render-png"), "tests/toolchain")
end
if toolchain_ready() then
    on_config(function () import("revenant.binding", {anonymous = true}).check() end)
end
