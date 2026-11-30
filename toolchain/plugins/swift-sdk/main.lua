import("core.base.option")
import("core.package.addon")
import("core.package.repository")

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
    local root = path.absolute(revenant:directory(), os.projectdir())

    local project = path.join(directory, "revenant-ios.project")
    os.mkdir(project)
    io.writefile(path.join(project, "xmake.lua"), table.concat({
        "add_repositories(\"revenant " .. root .. "\")",
        "add_addons(\"revenant\", {sourcedir = \"" .. path.join(root, "toolchain") .. "\"})",
        "set_config(\"apple_minimum\", \"6.0\")",
        "includes(\"@addon/revenant/apple-ios\")",
        "add_requires(\"revenant@swift-runtime\", {alias = \"swift-runtime\"})",
        "add_requires(\"revenant@libcxx\", {alias = \"libcxx\"})",
        "target(\"bundle\")",
        "    set_kind(\"binary\")",
        "    add_rules(\"@addon/revenant/swift\")",
        "    add_files(\"bundle.c\", \"bundle.cpp\", \"main.swift\")",
        "    add_packages(\"libcxx\")",
        "target_end()",
        "set_defaultplat(\"iphoneos\")",
        "set_defaultarchs(\"iphoneos|armv7\")",
        ""}, "\n"))
    io.writefile(path.join(project, "bundle.c"), "")
    io.writefile(path.join(project, "bundle.cpp"), "")
    io.writefile(path.join(project, "main.swift"), "import Foundation\n")
    io.save(path.join(project, "xmake-addons.lock"), {__meta__ = {version = "1.0"}, revenant = {version = installed.version}})

    os.vrunv(os.programfile(), {"f", "-P", project, "-p", "iphoneos", "-a", "armv7", "-m", "release", "-y"}, {curdir = project})
    local writer = path.join(os.scriptdir(), "..", "..", "modules", "apple", "swift_sdk.lua")
    os.execv(os.programfile(), {"l", "-P", project, path.normalize(writer), directory}, {curdir = project})
end
