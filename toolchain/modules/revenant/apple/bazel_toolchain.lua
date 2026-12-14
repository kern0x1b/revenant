import("core.base.hashset")
import("core.base.json")
import("core.base.task")
import("core.project.project")
import("core.tool.compiler")
import("core.tool.linker")
import("located")
import("byteorder", {rootdir = path.join(os.scriptdir(), "..")})

local NAME = "revenant_ios"
local MODULES = {"rules_cc", "platforms"}
-- Served only when the root module names it.
local SWIFT_MODULE = "rules_swift"
-- An application is served when the root module names rules_apple, and then apple_support too, whose flag and rules
-- the rc file and the repository name.
local APPLE_MODULE = "rules_apple"
local APPLE_SUPPORT_MODULE = "apple_support"
local STARLARK = {"BUILD.bazel", "cc_toolchain_config.bzl", "exec/BUILD.bazel", "check/BUILD.bazel",
                  "check/imports.bzl"}
local SWIFT_STARLARK = {"swift/BUILD.bazel"}
local APPLE_STARLARK = {"apple/BUILD.bazel", "apple/imports.bzl"}
-- The script which copies the runtime into an application and what it imports, from the addon's modules folder. The
-- repository holds a copy of them, laid out alike, as the inputs of the action.
local RUNTIME_COPY = {"apple/runtime_copy.lua", "apple/macho.lua", "byteorder.lua"}
-- The check of the imports and what it imports, copied alike. dyld.lua is the check of `xmake build`.
local IMPORT_CHECK = {"apple/check_imports.lua", "apple/runtime_copy.lua", "apple/runtime_guards.lua", "apple/dyld.lua",
                      "apple/macho.lua", "apple/compat.lua", "apple/flat_classes.lua", "byteorder.lua", "workspace.lua",
                      "cache.lua", "retention.lua"}
-- The script which signs a bundle with ldid and what it imports, copied alike. signing.lua signs for `xmake build`.
local BUNDLE_SIGNING = {"apple/sign_bundle.lua", "apple/signing.lua"}
-- The script which compiles asset catalogs into loose files and what it imports, copied alike.
local ASSET_CATALOG = {"apple/compile_asset_catalog.lua", "apple/asset_catalog.lua", "byteorder.lua"}
-- The script which copies a PNG file into a bundle as it is. It needs nothing of the addon besides itself.
local PNG_COPY = {"apple/copy_png.lua"}
-- The script which compiles Metal sources and translates them for the Metal port. It needs nothing of the addon besides
-- itself.
local METAL_COMPILE = {"apple/compile_metal.lua"}
-- The release whose libraries a Bazel build is checked against: the last release of the phones revenant targets.
local CHECKED_RELEASE = "6.1.3"
-- bazel_tools, apple_support and rules_cc then configure no toolchain of their own, which would run Xcode's tools.
local NO_DETECTION = {"BAZEL_DO_NOT_DETECT_CPP_TOOLCHAIN=1", "BAZEL_NO_APPLE_CPP_TOOLCHAIN=1"}

local function toolchain_module(name)
    return import(name, {rootdir = path.join(os.scriptdir(), ".."), anonymous = true})
end

-- A Starlark literal and a JSON one are written alike for a string and a list of strings.
local function assignment(name, value)
    return name .. " = " .. json.encode(value):replace("\\/", "/", {plain = true})
end

local function write_paths(folder, comment, values)
    local lines = {comment}
    for _, name in ipairs(byteorder.keys(values)) do
        table.insert(lines, assignment(name, values[name]))
    end
    io.writefile(path.join(folder, "paths.bzl"), table.concat(lines, "\n") .. "\n")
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
    local decoded = json.decode(mapping)
    local names, absent = bazel.repository_names(decoded, MODULES)
    if #absent > 0 then
        raise("the root module of %s does not name %s as its own dependency: add bazel_dep(name = \"%s\", ...) to its MODULE.bazel",
              workspace, table.concat(absent, " and "), table.concat(absent, "\", ...) and bazel_dep(name = \""))
    end
    names[SWIFT_MODULE] = bazel.repository_names(decoded, {SWIFT_MODULE})[SWIFT_MODULE]
    names[APPLE_MODULE] = bazel.repository_names(decoded, {APPLE_MODULE})[APPLE_MODULE]
    if names[APPLE_MODULE] then
        names[APPLE_SUPPORT_MODULE] = bazel.repository_names(decoded, {APPLE_SUPPORT_MODULE})[APPLE_SUPPORT_MODULE]
        if not names[APPLE_SUPPORT_MODULE] then
            raise("the root module of %s names %s and not %s: add bazel_dep(name = \"%s\", ...) to its MODULE.bazel",
                  workspace, APPLE_MODULE, APPLE_SUPPORT_MODULE, APPLE_SUPPORT_MODULE)
        end
    end
    json.savefile(path.join(directory, "modules.json"), names)
    local repository = path.join(directory, "repository")
    os.tryrm(repository)
    os.mkdir(repository)
    io.writefile(path.join(repository, "REPO.bazel"), "")
    local strip = located.strip_program()
    io.writefile(path.join(repository, "strip.bzl"), assignment("STRIP", strip) .. "\n")
    local sources = path.join(os.scriptdir(), "..", "..", "..", "src", "bazel")
    for _, file in ipairs(table.join(STARLARK, names[SWIFT_MODULE] and SWIFT_STARLARK or {},
                                     names[APPLE_MODULE] and APPLE_STARLARK or {})) do
        local text = io.readfile(path.join(sources, file))
        for module, name in pairs(names) do
            text = text:replace("\"@" .. module .. "//", "\"@" .. name .. "//", {plain = true})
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

local function host_tool(arguments)
    return os.iorunv("xcrun", table.join({"--sdk", "macosx"}, arguments)):trim()
end

-- The programs the build runs are built by this machine's own developer tools and SDK. They are found once, here,
-- and the actions name them by absolute path.
local function write_exec_toolchain(folder, constraints, cpu, strip)
    local clang = host_tool({"--find", "clang"})
    local sdk = host_tool({"--show-sdk-path"})
    local includes = hashset.new()
    local directories = {}
    local function include(directory)
        if not includes:has(directory) then
            includes:insert(directory)
            table.insert(directories, directory)
        end
    end
    include(sdk)
    for _, language in ipairs({"c++", "objective-c++"}) do
        local _, verbose = os.iorunv(clang, {"-isysroot", sdk, "-E", "-v", "-x", language, os.nuldev()})
        local listed = verbose:match("#include <%.%.%.> search starts here:\n(.-)End of search list%.")
        if not listed then
            raise("%s -v lists no header folders:\n%s", clang, verbose)
        end
        for line in listed:gmatch("[^\n]+") do
            include((line:trim():gsub(" %(framework directory%)$", "")))
        end
    end

    local identity = path.join(folder, "inputs.sha256")
    io.writefile(identity, os.iorunv(clang, {"--version"}) .. hash.sha256(path.join(sdk, "SDKSettings.json")) .. "\n")
    local sysroot = {"-isysroot", sdk}
    write_paths(folder, "# Written by xmake bazel-toolchain: this machine's developer tools and SDK.", {
        AR = host_tool({"--find", "libtool"}),
        BUILTIN_INCLUDE_DIRECTORIES = directories,
        CLANG = clang,
        COMPILE_FLAGS = sysroot,
        CONSTRAINTS = constraints,
        CPU = cpu,
        CXX_FLAGS = table.join(sysroot, {"-std=c++17"}),
        INPUTS_DIGEST = hash.sha256(identity),
        LINK_FLAGS = table.join(sysroot, {"-lc++"}),
        STRIP = strip,
        SYSTEM_NAME = "local"
    })
end

local function without(flags, dropped)
    local known = hashset.from(dropped)
    return table.remove_if(table.clone(flags), function (_, flag)
        return known:has(flag)
    end)
end

local function without_option(flags, option)
    local kept = {}
    local index = 1
    while index <= #flags do
        if flags[index] == option then
            index = index + 2
        else
            table.insert(kept, flags[index])
            index = index + 1
        end
    end
    return kept
end

-- The store's swiftc with its runtime, as the addon's swift rule gives them to a target. What rules_swift names itself
-- (the target, the SDK, the module, the module cache) is left to it.
local function swift_values(c_link_flags)
    local target = project.target("swiftflags")
    local toolchain = target:toolchain("apple-ios")
    toolchain:load()
    local runtime = target:pkg("swift-runtime")
    local envs = runtime:envs() or {}
    local swiftc = table.wrap(envs.SWIFT_EXEC)[1]
    if not swiftc or not os.isfile(swiftc) then
        raise("swift-runtime at %s names no compiler its Swift was built with; reinstall it", runtime:installdir())
    end
    local swift = toolchain_module("apple.swift")
    local modules, plugins = toolchain_module("apple.swift_search").search_flags(target)
    local copts = table.join(swift.toolchain_flags({
        architecture = target:arch(),
        deployment = toolchain:config("deployment"),
        resources = path.join(runtime:installdir(), "lib", "swift"),
        plugins = table.wrap(envs.SWIFT_PLUGIN_PATH)[1],
        emulated_tls = toolchain:config("emulated_tls")
    }), modules, plugins, without_option(table.wrap(target:values("swift.flags")), "-module-cache-path"))
    local linkopts = without(linker.linkflags(target:kind(), target:sourcekinds(), {target = target}), c_link_flags)
    return {
        COPTS = copts,
        LINKOPTS = linkopts,
        ROOT = path.directory(path.directory(swiftc)),
        SDKROOT = toolchain:config("sdkdir"),
        VERSION = runtime:get("version")
    }
end

-- The versions rules_apple merges into an Info.plist, of the store's SDK: its own rule asks xcrun and xcodebuild for
-- them. DTXcode, DTXcodeBuild and BuildMachineOSBuild are left out, there being no Xcode in the build.
local function environment_plist(sdk, settings)
    local system = path.join(sdk, "System", "Library", "CoreServices", "SystemVersion.plist")
    local build = json.decode(os.iorunv("plutil", {"-convert", "json", "-o", "-", system})).ProductBuildVersion
    local lines = {
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
        "<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">",
        "<plist version=\"1.0\">",
        "<dict>"
    }
    for _, one in ipairs({{"DTCompiler", settings.DefaultProperties.DEFAULT_COMPILER}, {"DTPlatformBuild", build},
                          {"DTPlatformVersion", settings.Version}, {"DTSDKBuild", build}}) do
        table.insert(lines, string.format("\t<key>%s</key>\n\t<string>%s</string>", one[1], one[2]))
    end
    return table.concat(table.join(lines, {"</dict>", "</plist>", ""}), "\n")
end

-- Where the runtime's packages hold the images a build carries.
local function library_folders(swift)
    local folders = {path.join(project.required_package("libcxx"):installdir(), "lib")}
    if swift then
        table.insert(folders, path.join(project.required_package("swift-runtime"):installdir(), "lib", "swift", "iphoneos"))
    end
    return folders
end

local function copy_modules(files, folder)
    local modules = path.join(os.scriptdir(), "..")
    for _, file in ipairs(files) do
        os.cp(path.join(modules, file), path.join(folder, file))
    end
end

-- What the validation action of a link runs: the store's xmake, the addon's check, and the libraries it is checked
-- against. The libraries of the release are named whether they are held or not: the action fails naming them.
local function write_import_check(repository, swift)
    copy_modules(IMPORT_CHECK, path.join(repository, "check", "tools"))
    local dyld = toolchain_module("apple.dyld")
    local backports = toolchain_module("apple.device_layout").within(path.join(project.required_package("backports"):installdir(), "share", "root"), toolchain_module("apple.device_layout").lib("org.revenant.backports"))
    local cache = path.join(dyld.root(), CHECKED_RELEASE, "dyld_shared_cache_armv7")
    write_paths(path.join(repository, "check"), "# Written by xmake bazel-toolchain: what the imports are checked with.",
                {BACKPORTS = backports, CACHE = cache, LIBRARY_FOLDERS = library_folders(swift), XMAKE = os.programfile()})
    if not os.isfile(cache) then
        wprint("the imports of a build are checked against iOS %s, whose libraries are not at %s: run `xmake firmware --arch=armv7 fetch %s`, without which the check fails",
               CHECKED_RELEASE, cache, CHECKED_RELEASE)
    end
end

-- The program of a package the project required, or an empty string for one it did not: the Metal toolchain and air2es
-- are required only where the task was given the toolchain's image.
local function optional_program(name, program)
    local package = project.required_package(name)
    return package and path.join(package:installdir(), program) or ""
end

-- The commands with which rules_apple copies the runtime an application loads, signs a bundle, compiles its asset
-- catalogs, copies its PNG files and compiles its Metal sources: the store's xmake running the addon's scripts, with the
-- folders the images are taken from, the store's ldid, the programs which draw the images and the Metal tools.
local function write_bundling_commands(repository, swift)
    copy_modules(table.join(RUNTIME_COPY, BUNDLE_SIGNING, ASSET_CATALOG, PNG_COPY, METAL_COMPILE),
                 path.join(repository, "apple", "tools"))
    local ldid = path.join(project.required_package("ldid"):installdir(), "bin", "ldid")
    local cctools = path.join(project.required_package("lipo"):installdir(), "bin")
    write_paths(path.join(repository, "apple"), "# Written by xmake bazel-toolchain: the store's xmake, tools and runtime.",
                {BITCODE_STRIP = path.join(cctools, "bitcode_strip"), LDID = ldid, LIBRARY_FOLDERS = library_folders(swift),
                 LIPO = path.join(cctools, "lipo"), XMAKE = os.programfile(),
                 RENDER_PNG = path.join(project.required_package("render-png"):installdir(), "bin", "render-png"),
                 RESVG = path.join(project.required_package("resvg"):installdir(), "bin", "resvg"),
                 METAL = optional_program("metal-toolchain", "usr/bin/metal"),
                 METALLIB = optional_program("metal-toolchain", "usr/bin/metallib"),
                 AIR2ES = optional_program("air2es", "bin/air2es")})
end

-- What rules_apple needs besides the toolchain. Its transition derives --platforms from the architectures and
-- apple_support's platform flags, so those name the repository's platform too.
local function write_apple(repository, toolchain, names, lines)
    local sdk = toolchain:config("sdkdir")
    local settings = json.loadfile(path.join(sdk, "SDKSettings.json"))
    io.writefile(path.join(repository, "apple", "environment.plist"), environment_plist(sdk, settings))
    write_bundling_commands(repository, names[SWIFT_MODULE])
    table.insert(lines, string.format("common:revenant --@%s//apple/internal:swift_runtime_copy=@%s//apple:runtime_copy",
                                      names[APPLE_MODULE], NAME))
    table.insert(lines, string.format("common:revenant --@%s//apple/internal:asset_catalog_command=@%s//apple:compile_asset_catalog",
                                      names[APPLE_MODULE], NAME))
    table.insert(lines, string.format("common:revenant --@%s//apple/internal:signing_command=@%s//apple:sign_bundle",
                                      names[APPLE_MODULE], NAME))
    table.insert(lines, string.format("common:revenant --@%s//apple/internal:png_command=@%s//apple:copy_png",
                                      names[APPLE_MODULE], NAME))
    table.insert(lines, string.format("common:revenant --@%s//apple/internal:metal_command=@%s//apple:compile_metal",
                                      names[APPLE_MODULE], NAME))
    table.insert(lines, string.format("common:revenant --@%s//apple/internal:slice_tools=@%s//apple:slice_tools",
                                      names[APPLE_MODULE], NAME))
    table.insert(lines, string.format("common:revenant --@%s//apple/internal:environment_plist_ios=@%s//apple:environment.plist",
                                      names[APPLE_MODULE], NAME))
    for _, one in ipairs({{APPLE_SUPPORT_MODULE, "apple-support"}, {APPLE_MODULE, "rules-apple"}}) do
        table.insert(lines, string.format("common:revenant \"--override_module=%s=%s\"", one[1],
                                          project.required_package(one[2]):installdir()))
    end
    table.insert(lines, "common:revenant --ios_multi_cpus=armv7")
    table.insert(lines, string.format("common:revenant --@%s//platforms:ios_armv7_platform=@%s//:ios_armv7",
                                      names[APPLE_SUPPORT_MODULE], NAME))
    table.insert(lines, string.format("common:revenant --xcode_version_config=@%s//apple:no_xcode", NAME))
    table.insert(lines, "common:revenant --ios_sdk_version=" .. settings.Version)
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
    local neon = path.normalize(path.join(os.scriptdir(), "..", "..", "..", "..", "neon", "include"))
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
    local names = json.loadfile(path.join(directory, "modules.json"))
    local swift = names[SWIFT_MODULE] and swift_values(flags.LINK_FLAGS)
    local resources = os.iorunv(clang, {"-print-resource-dir"}):trim()
    local includes = hashset.new()
    local directories = {}
    local searched = {path.join(resources, "include"), toolchain:config("sdkdir"), path.directory(overlay), copied_neon}
    -- The headers of the runtime's packages, which C++ is compiled against.
    for index, flag in ipairs(flags.CXX_FLAGS) do
        if flag == "-isystem" then
            table.insert(searched, flags.CXX_FLAGS[index + 1])
        end
    end
    for _, folder in ipairs(searched) do
        if not includes:has(folder) then
            includes:insert(folder)
            table.insert(directories, folder)
        end
    end

    local read = {overlay, stubs, copied_neon}
    if swift then
        local swift_overlay = path.directory(value_after(swift.COPTS, "-vfsoverlay"))
        if swift_overlay ~= overlay then
            table.insert(read, swift_overlay)
        end
    end
    write_paths(repository, "# Written by xmake bazel-toolchain: the paths of this machine's store, and the addon's flags.",
                table.join(flags, {
        AR = archiver,
        BUILTIN_INCLUDE_DIRECTORIES = directories,
        CLANG = clang,
        INPUTS_DIGEST = files_digest(read, path.join(repository, "inputs.sha256")),
        SYSTEM_NAME = "armv7-apple-ios" .. toolchain:config("deployment")
    }))

    local platforms = names.platforms
    local arm = os.arch() == "arm64"
    local constraints = {"@" .. platforms .. "//os:macos", "@" .. platforms .. (arm and "//cpu:arm64" or "//cpu:x86_64")}
    write_exec_toolchain(path.join(repository, "exec"), constraints, arm and "darwin_arm64" or "darwin_x86_64", located.strip_program())

    local toolchains = {string.format("@%s//:all", NAME), string.format("@%s//exec:all", NAME)}
    local lines = {}
    for _, variable in ipairs(NO_DETECTION) do
        table.insert(lines, "common:revenant --repo_env=" .. variable)
    end
    table.insert(lines, string.format("common:revenant \"--inject_repository=%s=%s\"", NAME, repository))
    if swift then
        write_paths(path.join(repository, "swift"), "# Written by xmake bazel-toolchain: the store's swiftc and Swift runtime.",
                    table.join(swift, {EXEC_CONSTRAINTS = constraints}))
        table.insert(toolchains, string.format("@%s//swift:all", NAME))
        table.insert(lines, string.format("common:revenant \"--override_module=%s=%s\"", SWIFT_MODULE,
                                          project.required_package("rules-swift"):installdir()))
    end
    table.insert(lines, "common:revenant --extra_toolchains=" .. table.concat(toolchains, ","))
    table.insert(lines, string.format("common:revenant --platforms=@%s//:ios_armv7", NAME))
    if names[APPLE_MODULE] then
        write_apple(repository, toolchain, names, lines)
        table.insert(lines, string.format("common:revenant --aspects=@%s//apple:imports.bzl%%bundled_imports", NAME))
    end
    write_import_check(repository, swift)
    table.insert(lines, string.format("common:revenant --aspects=@%s//check:imports.bzl%%linked_imports", NAME))

    local rc = path.join(directory, "revenant.bazelrc")
    io.writefile(rc, table.concat(lines, "\n") .. "\n")
    print(rc)
end

function main(step, directory, workspace)
    if step == "repository" then
        write_repository(directory, workspace)
    else
        write_toolchain(directory)
    end
end
