import("core.base.option")
import("core.package.addon")
import("core.package.repository")
import("core.project.config")
import("core.project.project")

-- The project's own requirements of the packages the addon attaches to an xmake target, which the bundle links.
local function required_backports(modules)
    local attached = {}
    for _, name in ipairs(import("backports", {rootdir = modules, anonymous = true}).package_names()) do
        attached[name] = true
    end
    config.load()
    local requires, extras = project.requires_str()
    local found = {}
    for _, requirestr in ipairs(table.wrap(requires)) do
        local extra = (extras or {})[requirestr] or {}
        -- By the package's name, whatever alias the project gives it.
        local name = requirestr:split("%s")[1]:gsub("^.*@", ""):gsub("%[.*$", "")
        if attached[name] then
            if found[name] then
                raise("the project requires the package %s twice, as \"%s\" and \"%s\", and the bundle links one of them: keep one",
                      name, found[name].requirestr, requirestr)
            end
            found[name] = {requirestr = requirestr, configs = extra.configs}
        end
    end
    return found
end

function main()
    local directory = option.get("directory")
    if not directory then
        raise("name the directory the bundle is written to: xmake swift-sdk DIRECTORY")
    end
    directory = path.absolute(directory, os.workingdir())
    local revenant
    for _, candidate in ipairs(repository.repositories()) do
        if candidate:name() == "revenant" then
            revenant = candidate
        end
    end
    local installed = addon.addons()[addon.dirname("revenant")]
    if not revenant or not installed then
        raise("the project needs add_repositories(\"revenant ...\") and add_addons(\"revenant\"), which the bundle is built from")
    end
    local root = path.normalize(path.absolute(revenant:directory(), os.projectdir()))

    local arch = "armv7"
    local modules = path.join(os.scriptdir(), "..", "..", "modules", "apple")
    local architectures = import("architectures", {rootdir = modules, anonymous = true})
    local backports = required_backports(modules)
    local requires, packages = {}, {"libcxx"}
    for _, name in ipairs(table.orderkeys(backports)) do
        local configs = backports[name].configs
        table.insert(requires, string.format("add_requires(%q, {alias = %q%s})", backports[name].requirestr, name,
                                             configs and ", configs = " .. string.serialize(configs, {strip = true, indent = false}) or ""))
        table.insert(packages, name)
    end

    local generated = path.join(directory, "revenant-ios.project")
    os.mkdir(generated)
    io.writefile(path.join(generated, "xmake.lua"), table.concat(table.join({
        -- xmake splits a repository line at spaces, so the folder goes in rootdir.
        string.format("add_repositories(\"revenant .\", {rootdir = %q})", root),
        string.format("add_addons(\"revenant\", {sourcedir = %q})", path.join(root, "toolchain")),
        string.format("set_config(\"apple_minimum\", %q)", architectures.device_release(arch)),
        "includes(\"@addon/revenant/apple-ios\")",
        "add_requires(\"revenant@swift-runtime\", {alias = \"swift-runtime\"})",
        "add_requires(\"revenant@libcxx\", {alias = \"libcxx\"})"}, requires, {
        "target(\"bundle\")",
        "    set_kind(\"binary\")",
        "    add_rules(\"@addon/revenant/swift\")",
        "    add_files(\"bundle.c\", \"bundle.cpp\", \"main.swift\")",
        string.format("    add_packages(\"%s\")", table.concat(packages, "\", \"")),
        "target_end()",
        "set_defaultplat(\"iphoneos\")",
        string.format("set_defaultarchs(%q)", "iphoneos|" .. arch),
        ""}), "\n"))
    io.writefile(path.join(generated, "bundle.c"), "")
    io.writefile(path.join(generated, "bundle.cpp"), "")
    io.writefile(path.join(generated, "main.swift"), "")
    io.save(path.join(generated, "xmake-addons.lock"), {__meta__ = {version = "1.0"}, revenant = {version = installed.version}})

    os.vrunv(os.programfile(), {"f", "-P", generated, "-p", "iphoneos", "-a", arch, "-m", "release", "-y"}, {curdir = generated})
    local writer = path.join(os.scriptdir(), "..", "..", "modules", "apple", "swift_sdk.lua")
    os.execv(os.programfile(), {"l", "-P", generated, path.normalize(writer), directory}, {curdir = generated})
end
