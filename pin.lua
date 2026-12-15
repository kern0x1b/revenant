local override = os.getenv("REVENANT_TOOLCHAIN")
local pinned = "c817dc0170208913417ad1ad50be944aea80fd35"

if override then
    add_repositories("toolchain-index " .. path.absolute(override))
    includes(path.join(path.absolute(override), "includes", "toolchain"))
else
    add_repositories("toolchain-index https://github.com/revenant-ios/toolchain.git main")
    add_addons("toolchain " .. pinned)
    includes("@addon/toolchain/toolchain")
end

local ready = revenant_toolchain_root ~= nil
local root = ready and revenant_toolchain_root() or nil

add_repositories("revenant " .. os.scriptdir())

function toolchain_ready()
    return ready
end

function toolchain_path(...)
    return path.join(root, ...)
end

function toolchain_include(name)
    includes(path.join(root, "includes", name))
end

if ready then
    includes(toolchain_path("tests", "suites.lua"))
    if is_plat("iphoneos") then
        toolchain_include("apple-ios")
    end
    if has_config("emulate") then
        toolchain_include("emulate")
    end
end
