import("fixtures")

-- backports is not named by the target: the import of Foundation attaches it after the runtime packages, which the target
-- names itself, so only the swift rule can put the Backports ahead of libc++ and libapple-compat.a.
local PROJECT = [[
set_project("swift_link")
add_repositories("revenant %s")
add_addons("revenant", {sourcedir = "%s"})
set_config("apple_minimum", "6.0")
includes("@addon/revenant/apple-ios")
set_allowedplats("iphoneos")
set_allowedarchs("iphoneos|armv7")
set_defaultplat("iphoneos")
set_defaultarchs("iphoneos|armv7")
add_requires("revenant@swift-runtime", {alias = "swift-runtime"})
add_requires("revenant@libcxx", {alias = "libcxx"})
add_requireconfs("backports", {configs = {libraries = "FoundationBackports,SystemBackports", apple_sdk = "26.2"}})

target("probe")
    add_rules("@addon/revenant/app", "@addon/revenant/swift")
    add_files("main.swift", "signpost.c")
    set_values("swift.flags", "-import-objc-header", path.join(os.scriptdir(), "signpost.h"))
    add_packages("libcxx", "swift-runtime")
    add_frameworks("Foundation")
]]

local MAIN = [[
import Foundation
import os

var lock = os_unfair_lock()
os_unfair_lock_lock(&lock)
os_unfair_lock_unlock(&lock)
print(probe_signpost())
]]

local HEADER = [[
#include <stdbool.h>

#ifdef __cplusplus
extern "C"
#endif
bool probe_signpost(void);
]]

local SIGNPOST = [[
#include <os/signpost.h>
#include "signpost.h"

bool probe_signpost(void) { return os_signpost_enabled(OS_LOG_DEFAULT); }
]]

local PROVIDERS = {
    _os_unfair_lock_lock = "libSystemBackports",
    _os_unfair_lock_unlock = "libSystemBackports",
    _os_signpost_enabled = "libFoundationBackports"
}

function failures(opt)
    local found = {}
    local folder = fixtures.scratch()
    local root = path.absolute(path.join(opt.modules, "..", ".."))
    io.writefile(path.join(folder, "xmake.lua"), string.format(PROJECT, root, path.join(root, "toolchain")))
    io.writefile(path.join(folder, "main.swift"), MAIN)
    io.writefile(path.join(folder, "signpost.h"), HEADER)
    io.writefile(path.join(folder, "signpost.c"), SIGNPOST)
    os.vrunv(os.programfile(), {"f", "-P", folder, "-y", "-c"}, {curdir = folder})
    os.vrunv(os.programfile(), {"build", "-P", folder, "-y", "probe"}, {curdir = folder})

    local product = path.join(folder, "build", "iphoneos", "armv7", "release", "probe")
    local bound = {}
    for _, kind in ipairs({"--bind", "--lazy-bind"}) do
        for line in fixtures.run(folder, "xcrun", {"objdump", "--macho", kind, product}):gmatch("[^\n]+") do
            local library, symbol = line:match("(%S+)%s+(_os_%S+)")
            if symbol and PROVIDERS[symbol] then
                bound[symbol] = library
            end
        end
    end
    for symbol, library in pairs(PROVIDERS) do
        if bound[symbol] ~= library then
            table.insert(found, "a Swift app must bind " .. symbol .. " to " .. library .. ", but "
                                .. (bound[symbol] and ("binds it to " .. bound[symbol]) or "does not import it"))
        end
    end
    os.tryrm(folder)
    return found
end
