import("core.base.json")
import("core.base.option")
import("core.package.repository")

local function inside(folder, other)
    local relative = path.relative(folder, other)
    return relative == "." or not (relative == ".." or relative:startswith("../") or path.is_absolute(relative))
end

-- A project beside what it writes, configured and then read by a script that runs inside it.
local function run_in_project(folder, lines, version, configure, arguments)
    os.mkdir(folder)
    io.writefile(path.join(folder, "xmake.lua"), table.concat(lines, "\n") .. "\n")
    io.save(path.join(folder, "xmake-addons.lock"), {__meta__ = {version = "1.0"}, revenant = {version = version}})
    os.vrunv(os.programfile(), table.join({"f", "-P", folder, "-y"}, configure), {curdir = folder})
    local writer = path.normalize(path.join(os.scriptdir(), "..", "..", "modules", "revenant", "apple", "bazel_toolchain.lua"))
    os.execv(os.programfile(), table.join({"l", "-P", folder, writer}, arguments), {curdir = folder})
end

function main()
    local directory, workspace = option.get("directory"), option.get("workspace")
    if not directory or not workspace then
        raise("name the folder to write to and the application's workspace: xmake bazel-toolchain DIRECTORY WORKSPACE")
    end
    directory = path.absolute(directory, os.workingdir())
    workspace = path.absolute(workspace, os.workingdir())
    if not os.isfile(path.join(workspace, "MODULE.bazel")) then
        raise("%s has no MODULE.bazel: an application without one is not served", workspace)
    end
    if inside(directory, workspace) then
        raise("%s is inside the application's workspace %s, which is not written to", directory, workspace)
    end
    if (directory:gsub("\\", "/") .. "/"):find("/.cache/sources/", 1, true) then
        raise("%s is inside .cache/sources/, which holds fetched sources only", directory)
    end
    local revenant
    for _, candidate in ipairs(repository.repositories()) do
        if candidate:name() == "revenant" then
            revenant = candidate
        end
    end
    if not revenant then
        raise("the project needs add_repositories(\"revenant ...\"), which the toolchain is built from")
    end
    local root = path.normalize(path.absolute(revenant:directory(), os.projectdir()))
    local modules = path.join(os.scriptdir(), "..", "..", "modules", "revenant", "apple")
    local architectures = import("architectures", {rootdir = modules, anonymous = true})
    local arch = "armv7"
    local head = {
        -- xmake splits a repository line at spaces, so the folder goes in rootdir.
        string.format("add_repositories(\"revenant .\", {rootdir = %q})", root),
        string.format("includes(%q)", path.join(root, "toolchain"))
    }
    -- The rc file is written last, so a folder a failed run leaves behind builds nothing.
    os.tryrm(path.join(directory, "revenant.bazelrc"))

    -- The application's module names come first: a refusal must not wait for the iOS packages and the overlay.
    run_in_project(path.join(directory, "bazel.project"), table.join(head, {
        "add_requires(\"revenant@bazel\", {alias = \"bazel\", system = false})",
        -- strip runs on this machine, so it is required here and not under the apple-ios toolchain.
        "add_requires(\"revenant@cctools-strip\", {alias = \"strip\", system = false})",
        "target(\"bazel\")",
        "    set_kind(\"phony\")",
        "    add_packages(\"bazel\", \"strip\")",
        "target_end()"
    }), installed.version, {}, {"repository", directory, workspace})

    local names = json.loadfile(path.join(directory, "modules.json"))
    local swift = {}
    if names.rules_swift then
        swift = {
            "add_requires(\"revenant@swift-runtime\", {alias = \"swift-runtime\"})",
            "add_requires(\"revenant@rules-swift\", {alias = \"rules-swift\", system = false})",
            -- Read for its flags only, which the swift rule adds when the target is configured.
            "target(\"swiftflags\")",
            "    set_kind(\"binary\")",
            "    add_rules(\"revenant::swift\")",
            "    add_packages(\"backports\")",
            "    add_files(\"flags.c\")",
            "target_end()"
        }
    end
    local apple = {}
    if names.rules_apple then
        apple = {
            "add_requires(\"revenant@apple-support\", {alias = \"apple-support\", system = false})",
            "add_requires(\"revenant@rules-apple\", {alias = \"rules-apple\", system = false})",
            -- lipo and bitcode_strip run on this machine, as strip does.
            "add_requires(\"revenant@cctools-lipo\", {alias = \"lipo\", system = false})",
            -- The programs which draw the images of an asset catalog.
            "add_requires(\"revenant@render-png\", {alias = \"render-png\", system = false})",
            "add_requires(\"revenant@resvg\", {alias = \"resvg\", system = false})",
            "target(\"apple\")",
            "    set_kind(\"phony\")",
            "    add_packages(\"apple-support\", \"rules-apple\", \"lipo\", \"render-png\", \"resvg\")",
            "target_end()"
        }
        -- The Metal compiler comes from an image which cannot be downloaded, and air2es builds LLVM's libraries, so
        -- only a run which is given the image requires them.
        if os.getenv("REVENANT_METAL_TOOLCHAIN_DMG") then
            table.join2(apple, {
                "add_requires(\"revenant@metal-toolchain\", {alias = \"metal-toolchain\", system = false})",
                "add_requires(\"revenant@air2es\", {alias = \"air2es\", system = false})",
                "target(\"metal\")",
                "    set_kind(\"phony\")",
                "    add_packages(\"metal-toolchain\", \"air2es\")",
                "target_end()"
            })
        end
    end
    local project = path.join(directory, "project")
    os.mkdir(project)
    for _, source in ipairs({"flags.c", "flags.cpp", "flags.m", "flags.mm", "flags.s"}) do
        io.writefile(path.join(project, source), "")
    end
    run_in_project(project, table.join(head, {
        string.format("set_config(\"apple_minimum\", %q)", architectures.device_release(arch)),
        string.format("includes(%q)", path.join(root, "toolchain", "includes", "apple-ios")),
        string.format("require_firmware(%q, %q)", arch, import("revenant.apple.bazel_toolchain", {anonymous = true}).checked_release()),
        -- Emulated TLS is in the libc++abi of this runtime alone, so every image links it, Swift or not.
        "add_requires(\"revenant@libcxx\", {alias = \"libcxx\"})",
        -- The package reads the list as its config libraries, and refuses a name it does not build.
        string.format("add_requires(\"revenant@backports\", {alias = \"backports\", configs = {libraries = %q}})",
                      option.get("backports")),
        "target(\"flags\")",
        "    set_kind(\"binary\")",
        "    add_rules(\"revenant::apple-ios\")",
        -- The Backports come first: the runtime exports symbols they provide too, and the linker takes the first.
        "    add_packages(\"backports\", \"libcxx\")",
        "    add_files(\"flags.c\", \"flags.cpp\", \"flags.m\", \"flags.mm\", \"flags.s\")",
        "target_end()",
        "set_defaultplat(\"iphoneos\")",
        string.format("set_defaultarchs(%q)", "iphoneos|" .. arch)
    }, swift, apple), installed.version, {"-p", "iphoneos", "-a", arch, "-m", "release"}, {"toolchain", directory})
end
