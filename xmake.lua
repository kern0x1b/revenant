set_project("revenant")
set_xmakever("3.1.2")

add_rules("mode.release", "mode.debug")
set_defaultmode("release")

add_requireconfs("**.ninja", {override = true, kind = "binary", host = true, public = false})

option("component", {type = "string", default = "", showmenu = true,
                     description = "Configure only this component and what it needs, for example Backports or emulator; empty configures every component."})
option("apple_sdk", {type = "string", default = "", showmenu = true,
                     description = "The iPhoneOS SDK version, 16.4 or 26.2; empty takes 26.2, the one SDK every configure uses."})

local component = get_config("component")
local whole = component == ""

add_repositories("revenant " .. (os.getenv("REVENANT_REPO") or "."))
add_addons("revenant", {sourcedir = "toolchain"})

option("tests", {type = "string", default = "host", values = {"host", "device"}, showmenu = true,
                 description = "Which tests are declared: host, the default, is what a host with the prebuilt packages can run; device adds the tests that need a device, an emulator image or firmware."})

option("emulate", {default = false, showmenu = true,
                   description = "Require the emulator, so that ./xmakew emulate installs this project's packages into an emulated device and runs them there."})

set_config("apple_minimum", "6.0")
if is_plat("iphoneos") then
    includes("@addon/revenant/apple-ios")
    includes("emulator/src/guest")
    includes("toolchain/src/guest-memory")
    if has_config("emulate") then
        includes("@addon/revenant/emulate")
    end
    if whole then
        add_requires("revenant@swift-runtime", {alias = "swift-runtime", configs = {shared = true}})
        add_requires("revenant@libcxx", {alias = "libcxx", configs = {packaged = true}})
        add_requireconfs("**.libcxx", {configs = {packaged = true}})
    end
    add_requires("revenant@apple-compat", {alias = "apple-compat"})
end

includes("frameworks/Backports")
includes("frameworks/ReactNative")
includes("emulator", "recompiler", "neon", "frameworks/Combine", "frameworks/SwiftUI", "frameworks/WebKit", "toolchain/src/firmware-tools", "toolchain/tests")
on_config(function () import("@addon.revenant.binding", {anonymous = true}).check() end)

if whole or component == "emulator" then
    target("repository")
        set_kind("phony")
        set_default(false)
        add_tests("layout")
        add_tests("budget")
        add_tests("comments_check")
        add_tests("comments_test")
        add_tests("copied_text")
        add_tests("credentials")
        add_tests("open_gaps")
        add_tests("docs_commands")
        add_tests("snapshot_diff")
        add_tests("prepush")
        add_tests("ci_errors")
        add_tests("ci_swiftc_replay")
        on_test(function (target, opt)
            local root = os.projectdir()
            local commands = {layout = {path.join(root, "tools", "layout.lua")},
                              budget = {path.join(root, "tools", "budget.lua"), "test"},
                              comments_check = {path.join(root, "tools", "comments.lua"), "check"},
                              comments_test = {path.join(root, "tools", "comments.lua"), "test"},
                              open_gaps = {path.join(root, "tools", "open_gaps.lua")},
                              docs_commands = {path.join(root, "tools", "docs_commands.lua")},
                              snapshot_diff = {path.join(root, "tools", "snapshot_diff.lua"), "test"},
                              credentials = {path.join(root, "agent-skills", "tests", "credentials.lua"), "test"},
                              copied_text = {path.join(root, "agent-skills", "tests", "copied_text.lua"), "test"},
                              prepush = {path.join(root, "tools", "prepush.lua"), "test"},
                              ci_errors = {path.join(root, "tools", "ci_errors.lua"), "test"},
                              ci_swiftc_replay = {path.join(root, "tools", "ci_swiftc_replay.lua"), "test"}}
            local ok = os.execv(os.programfile(), table.join({"l", "-P", root}, commands[path.filename(opt.name)]), {try = true, curdir = root})
            if ok ~= 0 then
                opt.errors = path.filename(opt.name) .. " failed"
            end
            return ok == 0
        end)
    target_end()
end

if is_plat("macosx") and (whole or component == "emulator") then
    target("tree_clone")
        set_kind("binary")
        set_default(false)
        set_languages("c++20")
        add_files("toolchain/tools/tree_clone/main.cpp")
    target_end()
end
