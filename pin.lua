local override = os.getenv("REVENANT_TOOLCHAIN")
local repository = override and path.absolute(override) or os.scriptdir()
local toolchain = override and repository or path.join(os.scriptdir(), "toolchain")
add_repositories("revenant " .. repository)
includes(toolchain)
if is_plat("iphoneos") then
    includes(path.join(toolchain, "includes", "apple-ios"))
end
if has_config("emulate") then
    includes(path.join(toolchain, "includes", "emulate"))
end
