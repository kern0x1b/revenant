local override = os.getenv("REVENANT_TOOLCHAIN")

if override then
    add_repositories("toolchain-index " .. path.absolute(override))
    includes(path.join(path.absolute(override), "includes", "toolchain"))
else
    add_repositories("toolchain-index https://github.com/revenant-ios/toolchain.git addon-index-0.8.18")
    add_addons("toolchain d5807edd44be56b1f9a91d5d881b80d27db15b48")
    includes("@addon/toolchain/toolchain")
end

add_repositories("revenant " .. os.scriptdir())

function toolchain_directory()
    for _, candidate in ipairs(import("core.package.repository").repositories()) do
        if candidate:name() == "toolchain" then
            return candidate:directory()
        end
    end
    raise("the toolchain repository is not registered: pin it with add_addons, or set REVENANT_TOOLCHAIN to a checkout")
end

function toolchain_include(name)
    if override then
        includes(path.join(path.absolute(override), "includes", name))
    else
        includes("@addon/toolchain/" .. name)
    end
end

includes(path.join(toolchain_directory(), "tests", "suites.lua"))
if is_plat("iphoneos") then
    toolchain_include("apple-ios")
end
if has_config("emulate") then
    toolchain_include("emulate")
end
