import("core.base.hashset")
import("core.base.json")
import("core.base.task")
import("core.project.project")
import("core.tool.compiler")
import("core.tool.linker")
import("byteorder", {rootdir = path.join(os.scriptdir(), "..")})

local NAME = "revenant_ios"
local MODULES = {"rules_cc", "platforms"}
local STARLARK = {"BUILD.bazel", "cc_toolchain_config.bzl"}

local function toolchain_module(name)
    return import(name, {rootdir = path.join(os.scriptdir(), ".."), anonymous = true})
end

-- A Starlark literal and a JSON one are written alike for a string and a list of strings.
local function assignment(name, value)
    return name .. " = " .. json.encode(value):replace("\\/", "/", {plain = true})
end

-- The repository's Starlark, with the modules under the names the application's root module gives them.
local function write_repository(directory, workspace)
    task.run("config", {}, {disable_dump = true})
    local bazel = toolchain_module("bazel")
    local program = path.join(project.required_package("bazel"):installdir(), "bin", "bazel")
    local startup = bazel.startup_options(workspace .. ".out")
    local function shutdown()
        os.vrunv(program, table.join(startup, {"shutdown"}), {curdir = workspace})
    end
    local mapping
    try {
        function ()
            mapping = os.iorunv(program, table.join(startup, {"mod", "--lockfile_mode=off", "dump_repo_mapping", ""}),
                                {curdir = workspace})
        end,
        catch {
            function (errors)
                shutdown()
                raise(errors)
            end
        }
    }
    shutdown()
    local names, absent = bazel.repository_names(json.decode(mapping), MODULES)
    if #absent > 0 then
        raise("the root module of %s does not name %s as its own dependency: add bazel_dep(name = \"%s\", ...) to its MODULE.bazel",
              workspace, table.concat(absent, " and "), table.concat(absent, "\", ...) and bazel_dep(name = \""))
    end
    local repository = path.join(directory, "repository")
    os.tryrm(repository)
    os.mkdir(repository)
    io.writefile(path.join(repository, "REPO.bazel"), "")
    local strip = path.join(project.required_package("strip"):installdir(), "bin", "strip")
    io.writefile(path.join(repository, "strip.bzl"), assignment("STRIP", strip) .. "\n")
    local sources = path.join(os.scriptdir(), "..", "..", "src", "bazel")
    for _, file in ipairs(STARLARK) do
        local text = io.readfile(path.join(sources, file))
        for _, module in ipairs(MODULES) do
            text = text:replace("\"@" .. module .. "//", "\"@" .. names[module] .. "//", {plain = true})
        end
        io.writefile(path.join(repository, file), text)
    end
end

-- The flags of one compilation, as Bazel takes them: it names the source and its prefix itself, and a framework is
-- the link's to name.
local function compile_flags(target, source, neon, copied_neon)
    local flags = {}
    local given = compiler.compflags(source, {target = target})
    local index = 1
    while index <= #given do
        local flag = given[index]
        if flag == "-framework" then
            index = index + 2
        else
            if not flag:startswith("-ffile-prefix-map=") then
                table.insert(flags, path.is_absolute(flag) and path.normalize(flag) == neon and copied_neon or flag)
            end
            index = index + 1
        end
    end
    return flags
end

local function value_after(flags, option)
    for index, flag in ipairs(flags) do
        if flag == option then
            return flags[index + 1]
        end
    end
    raise("the addon's flags name no %s, so the toolchain cannot tell what it reads", option)
end

local function files_digest(folders, listing)
    local lines = {}
    for _, folder in ipairs(folders) do
        local files = os.files(path.join(folder, "**"))
        byteorder.sort(files)
        for _, file in ipairs(files) do
            table.insert(lines, path.relative(file, folder) .. " " .. hash.sha256(file))
        end
    end
    io.writefile(listing, table.concat(lines, "\n") .. "\n")
    return hash.sha256(listing)
end

local function write_toolchain(directory)
    task.run("config", {}, {disable_dump = true})
    project.load_targets()
    local target = project.target("flags")
    local toolchain = target:toolchain("apple-ios")
    toolchain:load()
    local clang = toolchain:tool("cc")
    local archiver = path.join(path.directory(clang), "llvm-libtool-darwin")
    if not os.isfile(archiver) then
        raise("%s, which makes the static libraries, is not there; reinstall the llvm package", archiver)
    end

    local repository = path.join(directory, "repository")
    local neon = path.normalize(path.join(os.scriptdir(), "..", "..", "..", "neon", "include"))
    local copied_neon = path.join(repository, "neon")
    os.cp(neon, copied_neon)

    local flags = {}
    for variable, source in pairs({C_FLAGS = "flags.c", CXX_FLAGS = "flags.cpp", OBJC_FLAGS = "flags.m",
                                   OBJCXX_FLAGS = "flags.mm", ASM_FLAGS = "flags.s"}) do
        flags[variable] = compile_flags(target, source, neon, copied_neon)
    end
    flags.LINK_FLAGS = linker.linkflags(target:kind(), target:sourcekinds(), {target = target})

    -- What the actions read by absolute path, which Bazel accepts from a compilation only under these folders.
    local overlay = path.directory(value_after(flags.C_FLAGS, "-ivfsoverlay"))
    local stubs = value_after(flags.LINK_FLAGS, "-F")
    local resources = os.iorunv(clang, {"-print-resource-dir"}):trim()
    local includes = hashset.new()
    local directories = {}
    for _, folder in ipairs({path.join(resources, "include"), toolchain:config("sdkdir"), path.directory(overlay), copied_neon}) do
        if not includes:has(folder) then
            includes:insert(folder)
            table.insert(directories, folder)
        end
    end

    local values = table.join(flags, {
        AR = archiver,
        BUILTIN_INCLUDE_DIRECTORIES = directories,
        CLANG = clang,
        INPUTS_DIGEST = files_digest({overlay, stubs, copied_neon}, path.join(repository, "inputs.sha256"))
    })
    local lines = {"# Written by xmake bazel-toolchain: the paths of this machine's store, and the addon's flags."}
    for _, name in ipairs(byteorder.keys(values)) do
        table.insert(lines, assignment(name, values[name]))
    end
    io.writefile(path.join(repository, "paths.bzl"), table.concat(lines, "\n") .. "\n")

    local rc = path.join(directory, "revenant.bazelrc")
    io.writefile(rc, table.concat({
        string.format("common:revenant \"--inject_repository=%s=%s\"", NAME, repository),
        string.format("common:revenant --extra_toolchains=@%s//:all", NAME),
        string.format("common:revenant --platforms=@%s//:ios_armv7", NAME),
        ""
    }, "\n"))
    print(rc)
end

function main(step, directory, workspace)
    if step == "repository" then
        write_repository(directory, workspace)
    else
        write_toolchain(directory)
    end
end
