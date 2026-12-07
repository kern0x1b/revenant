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
                 description = "Which tests are declared: host, the default, is what a host can run once the packages are installed; device adds the tests that need a device, an emulator image or firmware."})

option("emulate", {default = false, showmenu = true,
                   description = "Require the emulator, so that ./xmakew emulate installs this project's packages into an emulated device and runs them there."})

-- The build folder of this checkout or worktree: <cache>/build/<name>-<hash of its absolute path>, in the shared cache
-- (REVENANT_CACHE, by default ~/.revenant/cache), so no two checkouts write the same object files. xmake splits it by
-- platform, architecture and mode. toolchain/modules/cache.lua computes the same key (cache.build_key).
local shared_cache = os.getenv("REVENANT_CACHE")
if not shared_cache or shared_cache == "" then
    shared_cache = path.join(os.getenv("HOME") or "", ".revenant", "cache")
end
-- Plain Lua, no import: an import here stops the revenant addon from loading. cache.build_key computes the same key.
local project_path = path.normalize(path.absolute(os.projectdir()))
local function key_of(text)
    local fnv, djb = 2166136261, 5381
    for index = 1, #text do
        local byte = text:byte(index)
        fnv = ((fnv ~ byte) * 16777619) & 0xffffffff
        djb = ((djb * 33) + byte) & 0xffffffff
    end
    return string.format("%08x%08x", fnv, djb)
end
set_config("builddir", path.join(path.absolute(shared_cache), "build", path.filename(project_path) .. "-" .. key_of(project_path)))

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
includes("emulator", "recompiler", "neon", "frameworks/Combine", "frameworks/SwiftUI", "frameworks/WebKit", "toolchain/src/firmware-tools", "toolchain/src/render-png", "toolchain/tests")
on_config(function () import("@addon.revenant.binding", {anonymous = true}).check() end)

if whole or component == "emulator" then
    target("repository")
        set_kind("phony")
        set_default(false)
        add_tests("layout")
        add_tests("ci_log")
        add_tests("copied_text")
        add_tests("credentials")
        add_tests("open_gaps")
        add_tests("docs_commands")
        add_tests("snapshot_diff")
        add_tests("prepush")
        add_tests("own_folders")
        on_test(function (target, opt)
            local root = os.projectdir()
            local commands = {layout = {path.join(root, "tools", "layout.lua")},
                              open_gaps = {path.join(root, "tools", "open_gaps.lua")},
                              docs_commands = {path.join(root, "tools", "docs_commands.lua")},
                              snapshot_diff = {path.join(root, "tools", "snapshot_diff.lua"), "test"},
                              credentials = {path.join(root, "agent-skills", "tests", "credentials.lua"), "test"},
                              copied_text = {path.join(root, "agent-skills", "tests", "copied_text.lua"), "test"},
                              prepush = {path.join(root, "tools", "prepush.lua"), "test"},
                              own_folders = {path.join(root, "tools", "own_folders.lua"), "test"},
                              ci_log = {path.join(root, "tools", "ci", "log.lua"), "test"}}
            local ok = os.execv(os.programfile(), table.join({"l", "-P", root}, commands[path.filename(opt.name)]), {try = true, curdir = root})
            if ok ~= 0 then
                opt.errors = path.filename(opt.name) .. " failed"
            end
            return ok == 0
        end)
    target_end()
end

target("tree_clone")
    set_kind("binary")
    set_default(false)
    set_plat("macosx")
    set_arch("arm64")
    set_languages("c++20")
    add_files("toolchain/tools/tree_clone/main.cpp")
