import("core.base.bit")
import("core.base.json")
import("core.base.task")
import("core.project.project")
import("core.tool.compiler")
import("core.tool.linker")

local IDENTIFIER = "revenant-ios"

-- A list, not a split of runtime_flags: swift.lua is hashed into every store package's toolchain, so editing it rebuilds them all.
local PER_MODULE = {["-wmo"] = 1, ["-module-name"] = 2, ["-module-cache-path"] = 2, ["-Onone"] = 1}

local SET_BY_THE_SDK = {["-sdk"] = 2, ["-resource-dir"] = 2, ["-isysroot"] = 2}

-- SwiftPM writes "@loader_path", which the dyld of iOS 6 does not expand: it takes the form with the trailing slash only.
local BESIDE_THE_PRODUCT = {"-Xlinker", "-rpath", "-Xlinker", "@loader_path/"}

local function without(flags, dropped)
    local kept = {}
    local index = 1
    while index <= #flags do
        local taken = dropped[flags[index]]
        if not taken then
            table.insert(kept, flags[index])
        end
        index = index + (taken or 1)
    end
    return kept
end

local function compiler_flags(target, source, neon, triple)
    local kept = {}
    local flags = without(compiler.compflags(path.join(os.projectdir(), source), {target = target}), SET_BY_THE_SDK)
    local index = 1
    while index <= #flags do
        local flag = flags[index]
        if flag == "-target" then
            table.join2(kept, {"-target", triple})
            index = index + 1
        elseif flag == "-isystem" and path.normalize(flags[index + 1]) == neon then
            index = index + 1
        elseif not flag:startswith("-ffile-prefix-map=") and not flag:startswith("-miphoneos-version-min=") then
            table.insert(kept, flag)
        end
        index = index + 1
    end
    return kept
end

-- Of two equal definitions ld takes the one of the library named first, so the Backports are named first; a stronger one wins
-- anyway, as the runtime's does for the symbols libFoundationBackports shares with it today, weak there. The runtime is named
-- ahead of every other flag of the link, so a symbol it shares with a library named later is its own too.
local function in_link_order(target, linked, runtime)
    local backported = {}
    for _, name in ipairs(import("backports", {rootdir = os.scriptdir(), anonymous = true}).package_names()) do
        local package = target:pkg(name)
        for _, link in ipairs(package and table.wrap(package:get("links")) or {}) do
            backported["-l" .. link] = true
        end
    end
    local first, rest = {}, {}
    for _, flag in ipairs(linked) do
        if backported[flag] then
            table.join2(first, {"-Xclang-linker", flag})
        elseif not flag:startswith("-miphoneos-version-min=") then
            table.join2(rest, {"-Xclang-linker", flag})
        end
    end
    return table.join(first, runtime, rest)
end

local function swift_flags(target, runtime_flags)
    local toolchain = target:toolchain("apple-ios")
    toolchain:load()
    local runtime = target:pkg("swift-runtime")
    local swift = import("swift", {rootdir = os.scriptdir(), anonymous = true})
    local flags = without(without(table.join(swift.runtime_flags({
        architecture = target:arch(),
        deployment = toolchain:config("deployment"),
        sdk = toolchain:config("sdkdir"),
        resources = path.join(runtime:installdir(), "lib", "swift"),
        emulated_tls = toolchain:config("emulated_tls"),
        plugins = table.wrap(runtime:envs().SWIFT_PLUGIN_PATH)[1],
        module = target:name(), has_main = true
    }), table.wrap(target:values("swift.flags"))), PER_MODULE), SET_BY_THE_SDK)
    local modules, plugins = import("swift_search", {rootdir = os.scriptdir(), anonymous = true}).search_flags(target)
    table.join2(flags, modules, plugins)
    local linked = without(linker.linkflags(target:kind(), target:sourcekinds(), {target = target}),
                           table.join({["-target"] = 2}, SET_BY_THE_SDK))
    return table.join(flags, in_link_order(target, linked, runtime_flags))
end

local function link(source, destination)
    if not os.exists(source) then
        raise("the bundle links %s, which is not there; reinstall the package it belongs to", source)
    end
    os.ln(source, destination)
end

-- The runtime is on the line of every link, whatever the package imports. The bundle cannot know which libraries those are: it
-- names a copy of every one, marked MH_DEAD_STRIPPABLE_DYLIB so that ld records only those the product takes a symbol from. The
-- copies are for linking only: their file names are not those of the runtime, so -l finds no other library, and the product
-- records the install names, which are unchanged. The symbols the SDK's frameworks also export are moved to the runtime by the
-- framework stubs of overlay_stubs, which the target's link flags carry.
local function runtime_libraries(runtime)
    local shared = import("shared_runtime", {rootdir = os.scriptdir(), anonymous = true})
    local root = path.join(runtime:installdir("share"), "root")
    local libraries = {}
    for _, kind in ipairs({"swift-runtime", "swift-runtime-ui"}) do
        table.join2(libraries, os.files(path.join(root, shared.folder_of(shared.package_name(kind, shared.identity(runtime))), "*.dylib")))
    end
    return libraries
end

local function runtime_link_flags(libraries, folder)
    local flags = {}
    os.mkdir(folder)
    for _, library in ipairs(libraries) do
        local data = io.readfile(library, {encoding = "binary"})
        if data:sub(1, 4) ~= "\xce\xfa\xed\xfe" then
            raise("the bundle marks %s for linking, which is not a thin 32-bit Mach-O", library)
        end
        -- MH_DEAD_STRIPPABLE_DYLIB, 0x00400000, in the third byte of the little-endian flags at offset 24 of mach_header.
        local name = "linkonly_" .. path.basename(library):sub(4)
        local marked = data:sub(1, 26) .. string.char(bit.bor(data:byte(27), 0x40)) .. data:sub(28)
        io.writefile(path.join(folder, "lib" .. name .. ".dylib"), marked, {encoding = "binary"})
        table.join2(flags, {"-Xclang-linker", "-l" .. name})
    end
    return flags
end

function main(directory)
    task.run("config", {}, {disable_dump = true})
    project.load_targets()
    local target = project.target("bundle")
    local toolchain = target:toolchain("apple-ios")
    toolchain:load()
    local runtime = target:pkg("swift-runtime")
    local swiftc = table.wrap(runtime:envs().SWIFT_EXEC)[1]
    local swift = path.directory(path.directory(swiftc))
    local llvm = path.directory(toolchain:tool("cc"))
    local ld64 = path.join(project.required_package("ld64"):installdir(), "bin")

    local bundle = path.join(directory, IDENTIFIER .. ".artifactbundle")
    local sdk = path.join(bundle, "sdk")
    local tools = path.join(sdk, "bin")
    os.tryrm(bundle)
    os.mkdir(tools)
    local runtime_flags = runtime_link_flags(runtime_libraries(runtime), path.join(sdk, "link-only"))
    for _, name in ipairs({"swiftc", "swift", "swift-driver", "swift-frontend", "swift-plugin-server"}) do
        link(path.join(swift, "bin", name), path.join(tools, name))
    end
    for name, program in pairs({clang = "clang", ["clang++"] = "clang++", libtool = "llvm-libtool-darwin"}) do
        link(path.join(llvm, program), path.join(tools, name))
    end
    link(path.join(ld64, "ld"), path.join(tools, "ld"))
    link(path.join(swift, "lib"), path.join(sdk, "lib"))
    link(path.join(runtime:installdir(), "lib", "swift"), path.join(sdk, "resources"))

    json.savefile(path.join(bundle, "info.json"), {
        schemaVersion = "1.0",
        artifacts = {[IDENTIFIER] = {type = "swiftSDK", version = "1.0.0",
                                     variants = {{path = "sdk", supportedTriples = {os.arch() .. "-apple-macosx"}}}}}
    })
    local triple = import("swift", {rootdir = os.scriptdir(), anonymous = true}).triple(target:arch(), toolchain:config("deployment"))
    -- The SDK by its store path, not through a link: the overlay names the headers it replaces by that path, and clang compares them as text.
    json.savefile(path.join(sdk, "swift-sdk.json"), {
        schemaVersion = "4.0",
        targetTriples = {[triple] = {sdkRootPath = toolchain:config("sdkdir"), swiftResourcesPath = "resources", toolsetPaths = {"toolset.json"},
                                     includeSearchPaths = {"neon"}, librarySearchPaths = {"link-only"}}}
    })
    local neon = path.normalize(path.join(os.scriptdir(), "..", "..", "..", "..", "neon", "include"))
    os.cp(neon, path.join(sdk, "neon"))
    json.savefile(path.join(sdk, "toolset.json"), {
        schemaVersion = "1.0",
        rootPath = "bin",
        swiftCompiler = {extraCLIOptions = table.join(swift_flags(target, runtime_flags), BESIDE_THE_PRODUCT)},
        cCompiler = {extraCLIOptions = compiler_flags(target, "bundle.c", neon, triple)},
        cxxCompiler = {extraCLIOptions = compiler_flags(target, "bundle.cpp", neon, triple)}
    })
    print(bundle)
end
