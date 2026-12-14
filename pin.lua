local override = os.getenv("REVENANT_TOOLCHAIN")
local pinned = "d5807edd44be56b1f9a91d5d881b80d27db15b48"
local installed = path.join(os.getenv("XMAKE_GLOBALDIR") or os.getenv("HOME"), ".xmake", "addons", "toolchain", pinned)
local root = override and path.absolute(override) or installed
local ready = override ~= nil

if override then
    add_repositories("toolchain-index " .. root)
    includes(path.join(root, "includes", "toolchain"))
else
    add_repositories("toolchain-index https://github.com/revenant-ios/toolchain.git addon-index-0.8.21")
    add_addons("toolchain " .. pinned)
    ready = os.isdir(installed)
    if ready then
        includes("@addon/toolchain/toolchain")
    end
end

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
