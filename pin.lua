local override = os.getenv("REVENANT_TOOLCHAIN")
local pinned = "0d93282b5b1af386504a7959a1ab399a0413ed26"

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
