local gyb = import("gyb", {rootdir = os.scriptdir(), anonymous = true})

local FEATURES = {"Embedded", "Macros", "FreestandingMacros", "Extern", "BitwiseCopyable", "ValueGenerics", "AddressableParameters",
                  "AddressableTypes", "AllowUnsafeAttribute", "SuppressedAssociatedTypesWithDefaults", "Reparenting", "Lifetimes",
                  "BorrowAndMutateAccessors", "BorrowInout", "NonescapableTypes", "LifetimeDependence", "InoutLifetimeDependence",
                  "LifetimeDependenceMutableAccessors"}

local SOURCE_PATHS = {"/stdlib/public/core/", "/stdlib/public/SwiftShims/", "/stdlib/public/stubs/Unicode/", "/include/swift/",
                      "/utils/gyb.py", "/utils/SwiftIntTypes.py", "/utils/SwiftFloatingPointTypes.py", "/utils/GYBUnicodeDataUtils.py",
                      "/utils/availability-macros.def", "/LICENSE.txt"}

local RUNTIME_SOURCE_PATHS = {"/Runtimes/", "/include/", "/lib/Demangling/", "/lib/Threading/", "/stdlib/", "/cmake/", "/utils/"}

function source_paths()
    return SOURCE_PATHS
end

function runtime_source_paths()
    return RUNTIME_SOURCE_PATHS
end

function triple(architecture, deployment)
    return architecture .. "-apple-ios" .. deployment
end

function module_name(architecture)
    return architecture .. "-apple-ios"
end

local function embedded_entries(listing, list)
    local start = listing:find("OUT_LIST_EMBEDDED " .. list, 1, true)
    if not start then
        raise("stdlib/public/core/CMakeLists.txt has no %s list; this Swift release lays out its core library differently", list)
    end
    local finish = listing:find("\n  )", start, true)
    local entries = {}
    for entry in listing:sub(start, finish):gmatch("\n%s*EMBEDDED%s+(%S+)") do
        table.insert(entries, entry)
    end
    return entries
end

local function appended_sources(listing)
    local block = listing:match("list%(APPEND SWIFTLIB_EMBEDDED_SOURCES\n(.-)%)")
    if not block then
        raise("stdlib/public/core/CMakeLists.txt no longer appends the Embedded runtime sources to SWIFTLIB_EMBEDDED_SOURCES")
    end
    local entries = {}
    for entry in block:gmatch("%S+") do
        table.insert(entries, entry)
    end
    return entries
end

function core_sources(source, workdir, architecture)
    local core = path.join(source, "stdlib", "public", "core")
    local listing = io.readfile(path.join(core, "CMakeLists.txt"))
    local files = {}
    for _, entry in ipairs(table.join(embedded_entries(listing, "SWIFTLIB_EMBEDDED_SOURCES"), appended_sources(listing))) do
        table.insert(files, path.join(core, entry))
    end
    local generated = path.join(workdir, "gyb")
    os.mkdir(generated)
    for _, entry in ipairs(embedded_entries(listing, "SWIFTLIB_EMBEDDED_GYB_SOURCES")) do
        if entry:endswith(".gyb") then
            local output = path.join(generated, entry:sub(1, -5))
            gyb.expand(source, path.join(core, entry), output, "CMAKE_SIZEOF_VOID_P=" .. (architecture == "arm64" and "8" or "4"))
            table.insert(files, output)
        else
            table.insert(files, path.join(core, entry))
        end
    end
    return files
end

function availability(source)
    local flags = {}
    for line in io.readfile(path.join(source, "utils", "availability-macros.def")):gmatch("[^\n]+") do
        local definition = line:trim()
        if definition ~= "" and not definition:startswith("#") then
            local name = definition:match("^([^:]+):")
            for _, macro in ipairs({name, name:startswith("SwiftStdlib") and name:gsub("^SwiftStdlib", "StdlibDeploymentTarget") or nil}) do
                table.join2(flags, {"-Xfrontend", "-define-availability", "-Xfrontend", macro .. ":*"})
            end
        end
    end
    return flags
end

function current_availability(source)
    local lines = {"# Rewritten by revenant@swift-runtime: the system provides the runtime of this release, so every release has it."}
    for line in io.readfile(path.join(source, "utils", "availability-macros.def")):gmatch("[^\n]+") do
        local definition = line:trim()
        if definition ~= "" and not definition:startswith("#") then
            table.insert(lines, definition:match("^([^:]+):") .. ": *")
        end
    end
    return table.concat(lines, "\n") .. "\n"
end

function build_module(opt)
    local architecture, sdk = opt.architecture, opt.sdk
    local folder = path.join(opt.output, "Swift.swiftmodule")
    os.mkdir(folder)
    local argv = {"-emit-module", "-emit-module-path", path.join(folder, module_name(architecture) .. ".swiftmodule"),
                  "-target", triple(architecture, opt.deployment), "-sdk", sdk, "-O", "-wmo", "-parse-as-library",
                  "-Xllvm", "-sil-inline-generics", "-Xllvm", "-sil-partial-specialization",
                  "-Xfrontend", "-enable-experimental-concise-pound-file", "-strict-memory-safety",
                  "-D", "SWIFT_THREADING_NONE", "-no-link-objc-runtime", "-Xfrontend", "-disable-reflection-metadata",
                  "-nostdimport", "-parse-stdlib", "-module-name", "Swift",
                  "-Xfrontend", "-group-info-path", "-Xfrontend", path.join(opt.source, "stdlib", "public", "core", "GroupInfo.json"),
                  "-swift-version", "5", "-Xfrontend", "-empty-abi-descriptor", "-Xfrontend", "-enforce-exclusivity=unchecked",
                  "-runtime-compatibility-version", "none", "-disable-autolinking-runtime-compatibility-dynamic-replacements",
                  "-Xfrontend", "-disable-autolinking-runtime-compatibility-concurrency", "-Xfrontend", "-disable-objc-interop",
                  "-enable-upcoming-feature", "MemberImportVisibility",
                  "-Xfrontend", "-enable-relative-protocol-witness-tables", "-Xfrontend", "-swift-async-frame-pointer=never",
                  "-Xcc", "-ffreestanding"}
    for _, feature in ipairs(FEATURES) do
        table.join2(argv, {"-enable-experimental-feature", feature})
    end
    table.join2(argv, availability(opt.source), core_sources(opt.source, opt.workdir, architecture))
    os.vrunv(opt.swiftc, argv)
    return folder
end

function unicode_tables(source)
    return {
        folder = path.join(source, "stdlib", "public", "stubs", "Unicode"),
        includedirs = {path.join(source, "include"), path.join(source, "stdlib", "public", "SwiftShims"),
                       path.join(source, "stdlib", "public", "stubs", "Unicode")},
        defines = {"SWIFT_STDLIB_ENABLE_UNICODE_DATA=1"},
        cxxflags = {"-std=c++17", "-fno-exceptions", "-fno-rtti"}
    }
end

function runtime_config(version)
    local major, minor = version:match("^(%d+)%.(%d+)")
    return string.format("#ifndef SWIFT_RUNTIME_CMAKECONFIG_H\n#define SWIFT_RUNTIME_CMAKECONFIG_H\n#define SWIFT_VERSION_MAJOR \"%s\"\n#define SWIFT_VERSION_MINOR \"%s\"\n#endif\n", major, minor)
end

function module_identifier(name)
    local identifier = name:gsub("[^%w_]", "_")
    return identifier:match("^%d") and ("_" .. identifier) or identifier
end

function compile_flags(opt)
    local flags = {"-target", triple(opt.architecture, opt.deployment), "-sdk", opt.sdk,
                   "-enable-experimental-feature", "Embedded", "-wmo", "-I", opt.modules, "-module-name", module_identifier(opt.module)}
    local optimizations = {none = "-Onone", smallest = "-Osize"}
    table.insert(flags, opt.optimize and (optimizations[opt.optimize] or "-O") or "-Onone")
    if opt.symbols then
        table.insert(flags, "-g")
    end
    if opt.prefix_map then
        table.join2(flags, {"-file-prefix-map", opt.prefix_map})
    end
    if not opt.has_main then
        table.insert(flags, "-parse-as-library")
    end
    if opt.availability then
        table.join2(flags, {"-availability-target-version", opt.availability})
    end
    return flags
end

-- What every module compiled against the runtime takes, whatever builds it.
function toolchain_flags(opt)
    local flags = {"-clang-target", triple(opt.architecture, opt.deployment), "-resource-dir", opt.resources,
                   "-Xfrontend", "-current-swift-runtime", "-runtime-compatibility-version", "none"}
    if opt.plugins then
        table.join2(flags, {"-plugin-path", opt.plugins})
    end
    if opt.cxx_headers then
        table.join2(flags, {"-cxx-interoperability-mode=default", "-Xcc", "-nostdinc++", "-Xcc", "-isystem", "-Xcc", opt.cxx_headers})
    end
    if opt.emulated_tls then
        table.join2(flags, {"-Xcc", "-femulated-tls"})
    end
    if opt.availability then
        table.join2(flags, {"-availability-target-version", opt.availability})
    end
    return flags
end

function runtime_flags(opt)
    local flags = table.join({"-target", triple(opt.architecture, opt.deployment), "-sdk", opt.sdk}, toolchain_flags(opt),
                             {"-wmo", "-module-name", module_identifier(opt.module)})
    local optimizations = {none = "-Onone", smallest = "-Osize"}
    table.insert(flags, opt.optimize and (optimizations[opt.optimize] or "-O") or "-Onone")
    if opt.symbols then
        table.insert(flags, "-g")
    end
    if opt.prefix_map then
        table.join2(flags, {"-file-prefix-map", opt.prefix_map})
    end
    if not opt.has_main then
        table.insert(flags, "-parse-as-library")
    end
    if opt.underlying then
        table.join2(flags, {"-Xfrontend", "-import-underlying-module"})
    end
    return flags
end

function underlying_module(name, folders)
    local identifier = module_identifier(name)
    for _, folder in ipairs(folders) do
        local map = path.join(folder, "module.modulemap")
        if os.isfile(map) and io.readfile(map):find("module%s+" .. identifier .. "%s*{") then
            return true
        end
    end
    return false
end

function codegen_flags(opt)
    local levels = {none = "-O0", smallest = "-Os"}
    return {opt.optimize and (levels[opt.optimize] or "-O2") or "-O0", "-x", "ir"}
end

function probe(target, body, opt)
    opt = opt or {}
    local toolchain = target:toolchain("apple-ios")
    toolchain:load()
    local runtime = target:pkg("swift-runtime")
    local swiftc = table.wrap((runtime:envs() or {}).SWIFT_EXEC)[1]
    local folder = path.join(target:autogendir(), "probes")
    os.mkdir(folder)
    local source = path.join(folder, hash.strhash128(body) .. ".swift")
    io.writefile(source, body)
    local passed = try {function ()
        os.vrunv(swiftc, table.join(runtime_flags({
            architecture = target:arch(), deployment = toolchain:config("deployment"), sdk = toolchain:config("sdkdir"),
            resources = path.join(runtime:installdir(), "lib", "swift"),
            plugins = table.wrap((runtime:envs() or {}).SWIFT_PLUGIN_PATH)[1],
            module = "RevenantProbe", optimize = "none", prefix_map = os.projectdir() .. "=/port"}),
            table.wrap(opt.flags), {"-I", path.join(runtime:installdir(), "lib", "swift", "iphoneos"), "-typecheck", source}))
        return true
    end}
    os.tryrm(source)
    return passed == true
end
