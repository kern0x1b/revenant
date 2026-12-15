package("swift-runtime")
    set_homepage("https://www.swift.org")
    set_description("The Swift runtime an iOS older than Swift itself does not ship: the standard library, concurrency, synchronization, regular expressions and observation, built for the port's architecture and oldest release from the sources of the swift package")
    set_license("Apache-2.0 WITH Swift-exception")
    if is_mode("debug") then
        add_configs("debug", {description = "Build in the Debug configuration, which the debug mode of the project asks for.", default = true, readonly = true})
    end
    set_policy("package.strict_compatibility", true)

    -- The version names the Swift of the runtime: the archive is the commit 57d0c18 of the fork, the 6.4.0 release with the inlining fix,
    -- the one the 6.4.0 release was built from. patched/swift-5.4.3-RELEASE and 5.2.5-RELEASE are resources.
    add_urls("https://github.com/revenant-ios/swift/archive/57d0c181e82479265f74b0b1afafee1ff7ff3ebc.tar.gz")
    add_versions("6.4.0", "28e1545fc32098af6f226e3e9ca4e9a4ba6408a28aacaf6eba5391f5045a644a")
    add_resources("6.4.0", "overlays", "https://github.com/revenant-ios/swift/archive/6378e9214549c96539a0667950beab78c505a668.tar.gz",
                  "ce2fc6ce04517d06b7abb73d1672e3ab36850a92f6ae7f814b9584d375bb85b1")
    add_resources("6.4.0", "uikit", "https://github.com/revenant-ios/swift/archive/2747f783c253cafd3ceec914a4e91c809f093e36.tar.gz",
                  "fa740dc578ff9bbcec7b592b57f0e573fb3e07a051ca5155e649be9b2e7e2952")

    add_deps("toolchain@swift 6.4.0", {alias = "swift", host = true, private = true, system = false})

    local renamed = {"clock_gettime", "clock_getres", "dispatch_get_global_queue", "memset_s", "os_system_version_get_current_version"}

    local NSDATA_HARNESS = [[
import Foundation

final class Run {
    let bytes: UnsafeRawPointer
    let length: Int

    init(bytes: UnsafeRawPointer, length: Int) {
        self.bytes = bytes
        self.length = length
    }

    subscript(position: Int) -> UInt8 {
%s
    }
}

let sentinel: UInt8 = 0xAB
let payload: [UInt8] = [1, 2, 3, 4]
let margin = 16
let storage = UnsafeMutablePointer<UInt8>.allocate(capacity: margin + payload.count + margin)
storage.initialize(repeating: sentinel, count: margin + payload.count + margin)
for (index, byte) in payload.enumerated() {
    storage[margin + index] = byte
}
let run = Run(bytes: UnsafeRawPointer(storage + margin), length: payload.count)
for position in [-margin, -1, 0, 1, 2, 3, 4, payload.count + margin - 1] {
    print("\(position) \(run[position])")
}
]]
    local NSDATA_EXPECTED = {["-16"] = "0", ["-1"] = "0", ["0"] = "1", ["1"] = "2", ["2"] = "3", ["3"] = "4", ["4"] = "0", ["19"] = "0"}
    local NSDATA_SENTINEL = "171"

    on_source(function (package)
        import("@addon.toolchain.revenant.package_recipes", {anonymous = true}).own_cache(package)
    end)


    add_configs("library_evolution", {description = "Build the standard library, the runtime and concurrency with library evolution, for programs compiled by an SDK's Swift that bind to its resilient symbols. Writes no .swiftinterface, and an arm64 install stops after Darwin (the SDK has the other overlays); another build of its own, named by its own mark.", default = false, type = "boolean"})

    on_load("iphoneos", function (package)
        local toolchain = assert(package:toolchains(), "swift-runtime is built with the apple-ios toolchain")[1]
        local sdk = toolchain:config("sdk")
        local minimum = import("@addon.toolchain.revenant.apple.architectures", {anonymous = true}).deployment(package:arch(), toolchain:config("minimum"))
        local imports = import("@addon.toolchain.revenant.apple.firmware_pins", {anonymous = true}).pinned_firmware(package:arch(), minimum)
        if imports then
            package:add("deps", "toolchain@iphoneos-firmware " .. imports, {alias = "iphoneos-firmware", host = true, private = true})
        end
        package:add("deps", "revenant@apple-compat", {alias = "apple-compat", configs = {apple_sdk = sdk}})
        package:add("deps", "revenant@libcxx", {alias = "libcxx"})
        package:add("links", "swiftCore")
        local runtime = import("@addon.toolchain.revenant.apple.shared_runtime", {anonymous = true})
        for _, kind in ipairs({"swift-runtime", "swift-runtime-ui"}) do
            local layout = import("@addon.toolchain.revenant.apple.device_layout", {anonymous = true})
            package:add("linkdirs", layout.within(path.join("share", "root"), layout.lib(runtime.package_name(kind, runtime.identity(package)))))
        end
        package:data_set("mark", "revenant_swift_runtime_" .. package:buildhash())
    end)

    add_components("core", {default = true})
    add_components("ui", {deps = "core"})

    on_component(function (package, component)
        local ui = component:name() == "ui"
        local kind = ui and "swift-runtime-ui" or "swift-runtime"
        if package:config("shared") then
            local runtime = import("@addon.toolchain.revenant.apple.shared_runtime", {anonymous = true})
            local layout = import("@addon.toolchain.revenant.apple.device_layout", {anonymous = true})
            local staged = layout.within(path.join("share", "root"), layout.lib(runtime.package_name(kind, runtime.identity(package))))
            component:add("linkdirs", path.join(package:installdir(), staged))
        else
            component:add("linkdirs", path.join(package:installdir(), "lib", "swift", "iphoneos"))
        end
        if not ui then
            component:add("links", "swiftCore")
        end
    end)

    on_install("iphoneos", function (package)
        local swift = import("@addon.toolchain.revenant.apple.swift", {anonymous = true})
        local interfaces = import("@addon.toolchain.revenant.apple.swift_interface", {anonymous = true})
        local gyb = import("@addon.toolchain.revenant.apple.gyb", {anonymous = true})
        local cmake = import("@addon.toolchain.revenant.apple.cmake", {anonymous = true})
        local compat = import("@addon.toolchain.revenant.apple.compat", {anonymous = true})
        local compiler = assert(package:dep("swift"), "the runtime is built with toolchain@swift")
        if compiler:version_str() ~= package:version_str() then
            raise("swift-runtime %s is built with the compiler of Swift %s: a runtime and the compiler it is built with name one Swift version", package:version_str(), compiler:version_str())
        end
        local libcxx = assert(package:dep("libcxx"), "the runtime links the C++ runtime of revenant@libcxx")
        local shims = assert(package:dep("apple-compat"), "the runtime takes what the release lacks from revenant@apple-compat")
        local toolchain = cmake.toolchain(package)
        local minimum = toolchain:config("deployment")
        local triple = package:arch() .. "-apple-ios" .. minimum
        local swiftc = path.join(compiler:installdir("bin"), "swiftc")

        package:setenv("SWIFT_EXEC", swiftc)
        package:setenv("SWIFT_PLUGIN_PATH", path.join(compiler:installdir("lib"), "swift", "host", "plugins"))
        package:setenv("REVENANT_SWIFT_RUNTIME_MARK", package:data("mark"))
        local recipes = import("@addon.toolchain.revenant.package_recipes", {anonymous = true})
        local platform_root, overlays, uikit = os.curdir(), path.absolute("overlays"), path.absolute("uikit")
        recipes.place_resource(package, "overlays", overlays)
        recipes.place_resource(package, "uikit", uikit)
        local called, missing = {}, {}
        for name in io.readfile(path.join(overlays, "stdlib", "public", "SwiftShims", "DispatchOverlayShims.h")):gmatch("revenant_([%w_]+)") do
            called[name] = true
        end
        if #table.orderkeys(called) == 0 then
            raise("the Dispatch overlay's shim header names no revenant_ shim of apple-compat")
        end
        local provided = compat.provided("iOS")
        for _, name in ipairs(table.orderkeys(called)) do
            local symbol
            for _, candidate in ipairs({name, "dispatch_" .. name, "dispatch_" .. name .. "$V2", name .. "$V2"}) do
                if provided[candidate] ~= nil then
                    symbol = candidate
                    break
                end
            end
            if not symbol then
                table.insert(missing, "the Dispatch overlay calls revenant_" .. name .. ", which apple-compat does not provide")
            else
                for _, deployment in ipairs({"6.0", "8.0", "10.0"}) do
                    local linked = compat.needed(deployment)
                    if not table.contains(linked, symbol) then
                        table.insert(missing, "the Dispatch overlay calls revenant_" .. name .. ", so apple-compat must link " ..
                                     symbol .. " into an image built at iOS " .. deployment)
                    end
                end
            end
        end
        if #missing > 0 then
            raise("%s", table.concat(missing, "\n"))
        end
        local nsdata = path.join(overlays, "stdlib", "public", "Darwin", "Foundation", "NSData+DataProtocol.swift")
        local text = io.readfile(nsdata)
        local _, header = text:find("public subscript(position: Int) -> UInt8 {\n", 1, true)
        local fallback = header and text:match("^        guard #available%(macOS 10%.9, iOS 7%.0, %*%) else {\n(.-)\n        }\n", header + 1)
        if not fallback then
            raise("the NSData subscript of the Foundation overlay has no fallback for a release before iOS 7, so there is nothing to read")
        end
        local lines, unchecked = {}, {}
        for line in fallback:gmatch("[^\n]+") do
            table.insert(lines, line)
            if not line:find("guard position", 1, true) then
                table.insert(unchecked, line)
            end
        end
        local scratch = path.absolute("nsdata-check")
        os.mkdir(scratch)
        local function nsdata_reads(name, body)
            local source = path.join(scratch, name .. ".swift")
            io.writefile(source, string.format(NSDATA_HARNESS, table.concat(body, "\n")))
            local binary = path.join(scratch, name)
            os.vrunv("xcrun", {"swiftc", "-O", source, "-o", binary})
            local read = {}
            for position, value in os.iorunv(binary):gmatch("(%-?%d+) (%d+)") do
                read[position] = value
            end
            return read
        end
        local failures = {}
        local read = nsdata_reads("shipped", lines)
        for _, position in ipairs(table.orderkeys(NSDATA_EXPECTED)) do
            if read[position] ~= NSDATA_EXPECTED[position] then
                table.insert(failures, string.format("the fallback of NSData's subscript answers %s for position %s, not %s; outside the data it must answer 0 and not the byte next to it",
                                                     tostring(read[position]), position, NSDATA_EXPECTED[position]))
            end
        end
        if #unchecked == #lines then
            table.insert(failures, "the fallback has no bounds check, so the control that removes it would remove nothing")
        else
            local control = nsdata_reads("control", unchecked)
            if control["4"] ~= NSDATA_SENTINEL or control["-1"] ~= NSDATA_SENTINEL then
                table.insert(failures, "the fallback without its bounds check does not read the byte next to the data, so a missing check would go unnoticed")
            end
        end
        os.tryrm(scratch)
        if #failures > 0 then
            raise("%s", table.concat(failures, "\n"))
        end
        local parallel = import("@addon.toolchain.revenant.parallel", {anonymous = true})

        local marked = os.getenv("SWIFTRT_PROFILE") and {} or nil
        local phase = marked and os.mclock() or 0
        local function timed(name)
            if not marked then
                return
            end
            local now = os.mclock()
            marked[#marked + 1] = {name, (now - phase) / 1000}
            phase = now
            printf("swift-runtime: %-28s %8.1fs (so far)\n", name, marked[#marked][2])
        end
        local install = path.join(package:installdir("lib"), "swift")

        local source = path.absolute(os.curdir())
        local pointer_size = "CMAKE_SIZEOF_VOID_P=" .. (package:arch() == "arm64" and "8" or "4")
        local function expand(template, output)
            gyb.expand(source, template, output, pointer_size)
            return output
        end

        io.writefile(path.join(source, "utils", "availability-macros.def"), swift.current_availability(source))

        local overlay_shims = path.join(source, "stdlib", "public", "SwiftShims", "swift", "shims", "LibcOverlayShims.h")
        local renamed_shims, calls = io.readfile(overlay_shims):gsub("return openat%(", "return revenant_openat(")
        assert(calls == 1, "the shims of Swift " .. package:version_str() ..
               " no longer call openat exactly once, and this runtime would ship a header that does not say what it does")
        local declared, declarations = renamed_shims:gsub("(int static inline _swift_stdlib_openat)",
                                                          "extern int revenant_openat(int directory, const char *path, int flags, ...);\n%1", 1)
        assert(declarations == 1, "the shims of Swift " .. package:version_str() .. " no longer declare _swift_stdlib_openat as they did")
        io.writefile(overlay_shims, declared)

        os.vrunv("cmake", {"-DStringProcessing_ROOT_DIR=" .. compiler:installdir("share"), "-P",
                           path.join(source, "Runtimes", "Resync.cmake")})
        assert(os.isdir(path.join(source, "Runtimes", "Supplemental", "StringProcessing", "_RegexParser")),
               "the resync left the regular expression libraries without sources; the swift package installs them beside the release's")

        local mark = package:data("mark")
        io.writefile("mark.c", string.format("/* The build of the Swift runtime a program was compiled against. */\n__attribute__((visibility(\"default\")))\nconst char %s = 0;\n", mark))
        os.vrunv(toolchain:tool("cc"), {"-target", triple, "-miphoneos-version-min=" .. minimum, "-isysroot",
                 toolchain:config("sdkdir"), "-Os", "-c", "mark.c", "-o", path.absolute("mark.o")})
        timed("sources")

        local linker_version = toolchain:config("linker_version") and
                               {"-Xclang-linker", "-mlinker-version=" .. toolchain:config("linker_version")} or {}
        local objc_linker = toolchain:config("linker_version") and {"-mlinker-version=" .. toolchain:config("linker_version")} or {}

        local use_ld = {}
        for _, flag in ipairs(table.wrap(toolchain:get("shflags"))) do
            if flag:startswith("-fuse-ld=") then
                use_ld = {"-use-ld=" .. flag:sub(#"-fuse-ld=" + 1)}
            end
        end

        local includes = compat.force_includes(shims, renamed)
        local shim_library = os.isfile(path.join(shims:installdir("lib"), "libapple-compat.a")) and
                             {"-L" .. shims:installdir("lib"), "-lapple-compat"} or {}
        local runtime_flags = table.join({"-clang-target", triple, "-availability-target-version", "26.2", "-Xfrontend", "-current-swift-runtime",
                                          "-runtime-compatibility-version", "none",
                                          "-disable-autolinking-runtime-compatibility-dynamic-replacements",
                                          "-Xfrontend", "-disable-autolinking-runtime-compatibility-concurrency",
                                          "-tools-directory", path.directory(toolchain:tool("cc")),
                                          "-sdk", toolchain:config("sdkdir"),
                                          "-Xclang-linker", "-nostdlib++"}, linker_version, {
                                          "-L" .. libcxx:installdir("lib"), "-lc++", "-lc++abi"}, shim_library)
        local linked = table.join({"-nostdlib++", "-L" .. libcxx:installdir("lib"), "-lc++", "-lc++abi", "-Wl,-headerpad_max_install_names"}, shim_library)

        local function toolchain_file(name, extra)
            extra = extra or {}
            return cmake.toolchain_file(package, {
                system = "Darwin", builddir = path.absolute(path.join("build", name)),
                cflags = includes, cxxflags = table.join(includes, extra.cxxflags or {}), ldflags = linked,
                shflags = extra.shflags or {},
                swift = {compiler = swiftc, flags = table.join(runtime_flags, extra.swiftflags or {})}})
        end

        local ninja = assert(import("lib.detect.find_tool")("ninja"), "ninja builds the Swift runtime").program
        local dylib_version_xlinker = {"-Xlinker", "-current_version", "-Xlinker", "1.0.0", "-Xlinker", "-compatibility_version", "-Xlinker", "1.0.0"}
        local function configure(name, sourcedir, extra, configs)
            extra = table.copy(extra or {})
            extra.shflags = table.join(extra.shflags or {}, dylib_version_xlinker)
            local builddir = path.absolute(path.join("build", name))
            os.vrunv("cmake", table.join({"-G", "Ninja", "-S", sourcedir, "-B", builddir,
                "-DCMAKE_TOOLCHAIN_FILE=" .. toolchain_file(name, extra), "-DCMAKE_POLICY_DEFAULT_CMP0195=NEW",
                "-DCMAKE_BUILD_TYPE=Release", "-DBUILD_SHARED_LIBS=ON", "-DCMAKE_INSTALL_PREFIX=" .. package:installdir(),
                "-DCMAKE_INSTALL_LIBDIR=lib", "-DCMAKE_MAKE_PROGRAM=" .. ninja, "-DPython3_EXECUTABLE=" .. gyb.python()}, configs))
            os.vrunv(ninja, table.join({"-C", builddir}, parallel.ninja(8, ninja)))
            os.vrunv("cmake", {"--install", builddir, "--prefix", package:installdir()})
        end

        local no_interface = "-DSwiftCore_NO_MODULE_INTERFACE=" .. (package:config("library_evolution") and "ON" or "OFF")

        configure("core", path.join(source, "Runtimes", "Core"), {
            cxxflags = {"-DSWIFT_CLASS_IS_SWIFT_MASK=1ULL"},
            swiftflags = {"-Xfrontend", "-disable-legacy-type-info"},
            shflags = table.join({path.absolute("mark.o")},
                                 package:is_arch("arm64") and {"-Xlinker", "-U", "-Xlinker", "_xl_guest_image_low",
                                                               "-Xlinker", "-U", "-Xlinker", "_xl_guest_image_high",
                                                               "-Xlinker", "-U", "-Xlinker", "_xl_guest_arena_low",
                                                               "-Xlinker", "-U", "-Xlinker", "_xl_guest_arena_high"} or {})
        }, {
            "-DSwiftCore_SWIFTC_SOURCE_DIR=" .. source,
            "-DSwiftCore_ARCH_SUBDIR=" .. package:arch(), "-DSwiftCore_PLATFORM_SUBDIR=iphoneos",
            "-DSwiftCore_MODULE_TRIPLE=" .. package:arch() .. "-apple-ios",
            "-Ddispatch_IMPLIB=" .. path.join(toolchain:config("sdkdir"), "usr", "lib", "libSystem.tbd"),
            "-Ddispatch_INCLUDE_DIR=" .. path.join(toolchain:config("sdkdir"), "usr", "include"),
            "-DSwiftCore_ENABLE_CRASH_REPORTER_CLIENT=OFF", "-DSwiftCore_ENABLE_BACKTRACING=OFF",
            "-DSwiftCore_ENABLE_STDLIB_TRACING=OFF", "-DSwiftCore_ENABLE_CONCURRENCY=ON",
            "-DSwiftCore_ENABLE_STRICT_AVAILABILITY=OFF", "-DSwiftCore_ENABLE_LIBRARY_EVOLUTION=" .. (package:config("library_evolution") and "ON" or "OFF"),
            no_interface,
            "-DSwiftCore_ENABLE_OBJC_INTEROP=ON", "-DSwiftCore_ENABLE_TYPE_PRINTING=ON", "-DSwiftCore_ENABLE_REFLECTION=ON",
            "-DSwiftCore_ENABLE_VECTOR_TYPES=ON",
            "-DSwiftCore_INSTALL_NESTED_SUBDIR=OFF"})
        timed("stdlib")

        local resources = path.absolute(path.join("build", "resources"))
        local platform = path.join(resources, "iphoneos")
        os.mkdir(platform)
        os.ln(path.join(install, "shims"), path.join(resources, "shims"))
        for _, entry in ipairs({"clang", "apinotes", "module.modulemap"}) do
            os.ln(path.join(compiler:installdir("lib"), "swift", entry), path.join(resources, entry))
        end
        local function offer(pattern)
            for _, built in ipairs(os.filedirs(pattern)) do
                os.tryrm(path.join(platform, path.filename(built)))
                os.ln(built, path.join(platform, path.filename(built)))
            end
        end
        offer(path.join(install, "*.swiftmodule"))
        offer(path.join(install, "*.dylib"))
        local legacy_layouts = path.join(source, "stdlib", "toolchain", "legacy_layouts", "iphoneos", "layouts-" .. package:arch() .. ".yaml")
        os.vcp(legacy_layouts, platform .. "/")
        os.mkdir(path.join(install, "iphoneos"))
        os.vcp(legacy_layouts, path.join(install, "iphoneos") .. "/")

        for _, library in ipairs({"Synchronization", "Observation"}) do
            local core_include = path.absolute(path.join("build", "core", "include"))
            configure(library:lower(), path.join(source, "Runtimes", "Supplemental", library),
                      {swiftflags = {"-resource-dir", resources, "-Xcc", "-I" .. core_include}, cxxflags = {"-I" .. core_include}}, {
                "-DSwiftCore_DIR=" .. path.absolute(path.join("build", "core", "cmake", "SwiftCore")),
                "-DCMAKE_FIND_PACKAGE_PREFER_CONFIG=YES", no_interface})
            offer(path.join(install, "*.swiftmodule"))
            offer(path.join(install, "iphoneos", "*.swiftmodule"))
            offer(path.join(install, "iphoneos", package:arch(), "*.dylib"))
            timed("supplemental:" .. library)
        end

        local platform_source = path.join(overlays, "stdlib", "public", "Platform")
        local generated = path.absolute(path.join("build", "overlay"))
        local module_cache = path.join(generated, "module-cache")
        os.mkdir(module_cache)
        os.mkdir(generated)
        local overlay_sources = {}
        local darwin_parts = package:is_arch("arm64") and {"Darwin"} or {"Darwin", "tgmath"}
        for _, name in ipairs(darwin_parts) do
            table.insert(overlay_sources, expand(path.join(platform_source, name .. ".swift.gyb"), path.join(generated, name .. ".swift")))
        end
        for _, name in ipairs({"Platform.swift", "TiocConstants.swift", "MachError.swift"}) do
            table.insert(overlay_sources, path.join(platform_source, name))
        end
        local darwin_overlay = path.join(package:scriptdir(), "..", "..", "..", "frameworks", "SwiftRuntime", "src", "swift-runtime", "overlay")
        for _, name in ipairs({"Reexports.swift", "DurationTime.swift"}) do
            table.insert(overlay_sources, path.join(darwin_overlay, "Darwin", name))
        end
        local overlay_flags = table.join({"-target", triple, "-resource-dir", resources, "-I", install, "-module-name", "Darwin", "-module-cache-path", module_cache,
                                          "-D", "SWIFT_STDLIB_HAS_ENVIRON", "-Xcc", "-DSWIFT_STDLIB_HAS_ENVIRON",
                                          "-parse-as-library", "-swift-version", "5", "-O", "-wmo", "-enable-library-evolution",
                                          "-Xfrontend", "-disable-implicit-concurrency-module-import",
                                          "-Xfrontend", "-disable-implicit-string-processing-module-import",
                                          "-Xfrontend", "-disable-objc-attr-requires-foundation-module"}, use_ld,
                                         runtime_flags, swift.availability(source))
        for _, foundation in ipairs({{"_DarwinFoundation1", {"POSIXErrorCode.swift", "_DarwinFoundation1.swift"}},
                                     {"_DarwinFoundation2", {"_DarwinFoundation2.swift"}}}) do
            local name = foundation[1]
            local foundation_sources = {}
            for _, file in ipairs(foundation[2]) do
                table.insert(foundation_sources, path.join(darwin_overlay, name, file))
            end
            local foundation_module = path.join(install, name .. ".swiftmodule")
            os.mkdir(foundation_module)
            local library = "lib" .. "swift" .. name .. ".dylib"
            os.vrunv(swiftc, table.join(overlay_flags, {"-module-name", name, "-module-abi-name", "Darwin", "-module-link-name", "swift" .. name,
                     "-emit-module", "-emit-module-path", path.join(foundation_module, package:arch() .. "-apple-ios.swiftmodule"),
                     "-emit-library", "-o", path.join(install, library),
                     "-Xlinker", "-install_name", "-Xlinker", "@rpath/" .. library, "-Xlinker", "-headerpad_max_install_names",
                     "-L" .. install, "-lswiftCore"}, dylib_version_xlinker, foundation_sources))
        end
        local darwin_module = path.join(install, "Darwin.swiftmodule")
        os.mkdir(darwin_module)
        os.vrunv(swiftc, table.join(overlay_flags, {"-emit-module", "-emit-module-path",
                 path.join(darwin_module, package:arch() .. "-apple-ios.swiftmodule"),
                 "-emit-object", "-module-link-name", "swiftDarwin", "-o", path.join(generated, "Darwin.o")}, overlay_sources))
        os.vrunv(swiftc, table.join(overlay_flags, {"-emit-library", "-o", path.join(install, "libswiftDarwin.dylib"),
                 path.join(generated, "Darwin.o"), "-Xlinker", "-install_name", "-Xlinker", "@rpath/libswiftDarwin.dylib"}, dylib_version_xlinker, {"-Xlinker", "-headerpad_max_install_names",
                 "-L" .. install, "-lswiftCore"}))
        offer(path.join(install, "Darwin.swiftmodule"))
        offer(path.join(install, "libswiftDarwin.dylib"))
        local foundation3_source = path.join(generated, "_DarwinFoundation3.swift")
        io.writefile(foundation3_source, "")
        os.vrunv(swiftc, table.join(overlay_flags, {"-module-name", "_DarwinFoundation3", "-emit-library",
                 "-o", path.join(install, "libswift_DarwinFoundation3.dylib"), "-Xlinker", "-install_name", "-Xlinker", "@rpath/libswift_DarwinFoundation3.dylib",
                 "-Xlinker", "-reexport-lswiftDarwin", "-L" .. install}, dylib_version_xlinker, {foundation3_source}))
        offer(path.join(install, "libswift_DarwinFoundation*.dylib"))
        offer(path.join(install, "_DarwinFoundation*.swiftmodule"))
        local expected_abi = {}
        for symbol in io.readfile(path.join(package:scriptdir(), "abi", "darwin-foundation.txt")):gmatch("[^\n]+") do
            expected_abi[symbol] = true
        end
        local exported_abi = {}
        for _, library in ipairs({"libswiftDarwin.dylib", "libswift_DarwinFoundation1.dylib", "libswift_DarwinFoundation2.dylib"}) do
            for line in os.iorunv("xcrun", {"nm", "-gU", path.join(install, library)}):gmatch("[^\n]+") do
                local symbol = line:match("(%S+)$"):gsub("^_", ""):gsub("^%$s6Darwin", "")
                exported_abi[symbol] = true
            end
        end
        local missing_abi = {}
        for symbol in pairs(expected_abi) do
            if not exported_abi[symbol] then
                table.insert(missing_abi, symbol)
            end
        end
        assert(#missing_abi == 0, "the Darwin dylibs miss " .. #missing_abi .. " symbols of the SDK interfaces: " .. table.concat(missing_abi, " "))
        timed("darwin")

        local foundation_links = {}
        local foundation_cache = path.join(generated, "module-cache-lowered")
        os.mkdir(foundation_cache)
        local uikit_cache = path.join(generated, "module-cache-lowered-uikit")
        os.mkdir(uikit_cache)
        local quartzcore_cache = path.join(generated, "module-cache-lowered-quartzcore")
        os.mkdir(quartzcore_cache)
        local coregraphics_cache = path.join(generated, "module-cache-lowered-coregraphics")
        os.mkdir(coregraphics_cache)

        local function build_overlay(name, overlay_sources, links, objects, opt)
            local module = path.join(install, name .. ".swiftmodule")
            os.mkdir(module)
            local flags = table.join({"-target", triple, "-resource-dir", resources, "-I", install, "-module-name", name, "-module-cache-path", opt and opt.module_cache or module_cache,
                                      "-parse-as-library", "-swift-version", "5", "-O", "-wmo",
                                      "-Xfrontend", "-disable-implicit-string-processing-module-import",
                                      "-Xcc", "-Rmodule-build", "-Xcc", "-Rmodule-import"}, use_ld,
                                     opt and opt.extra_flags or {},
                                     (opt and opt.concurrency) and {} or {"-Xfrontend", "-disable-implicit-concurrency-module-import"},
                                     {"-enable-library-evolution"},
                                     runtime_flags, swift.availability(source))
            local object = path.join(generated, name .. ".o")
            local linked = {}
            for _, link in ipairs(links) do
                local library = link:match("^%-l(swift.+)$")
                table.insert(linked, library and path.join(install, "lib" .. library .. ".dylib") or link)
            end
            os.vrunv(swiftc, table.join(flags, {"-emit-module", "-emit-module-path",
                     path.join(module, package:arch() .. "-apple-ios.swiftmodule"),
                     "-emit-object", "-module-link-name", "swift" .. name, "-o", object}, overlay_sources))
            os.vrunv(swiftc, table.join(flags, {"-emit-library", "-o", path.join(install, "libswift" .. name .. ".dylib"),
                     object, table.unpack(objects or {})}, {"-Xlinker", "-install_name", "-Xlinker", "@rpath/libswift" .. name .. ".dylib"}, dylib_version_xlinker, {"-Xlinker", "-headerpad_max_install_names",
                     "-L" .. install, "-lswiftCore"}, linked))
            offer(module)
            offer(path.join(install, "libswift" .. name .. ".dylib"))
            timed("overlay:" .. name)
        end

        do
            local arm64 = package:is_arch("arm64")
            local runtime_reads = import("@addon.toolchain.revenant.apple.runtime_reads", {anonymous = true})
            local lookup_check = runtime_reads.lookup_check()
            import("@addon.toolchain.revenant.apple.lowered", {anonymous = true}).swift_overlays(overlays, nil, lookup_check.note)

            local installed_shims = path.join(install, "shims")
            local shim_modules = path.join(installed_shims, "module.modulemap")
            for _, name in ipairs({"ObjectiveC", "Dispatch", "CoreFoundation", "Foundation"}) do
                os.vcp(path.join(overlays, "stdlib", "public", "SwiftShims", name .. "OverlayShims.h"), installed_shims .. "/")
                local module = "_Swift" .. name .. "OverlayShims"
                if not io.readfile(shim_modules):find(module, 1, true) then
                    io.writefile(shim_modules, io.readfile(shim_modules) ..
                                 string.format("\nmodule %s {\n  header \"%sOverlayShims.h\"\n}\n", module, name))
                end
            end
            local shim_headers = table.join(os.files(path.join(overlays, "stdlib", "public", "SwiftShims", "NS*Shims.h")),
                                            os.files(path.join(overlays, "stdlib", "public", "SwiftShims", "CF*Shims.h")))
            for _, header in ipairs(shim_headers) do
                os.vcp(header, installed_shims .. "/")
            end
            os.vcp(path.join(overlays, "stdlib", "public", "SwiftShims", "FoundationShimSupport.h"), installed_shims .. "/")
            local revenant_overlay = path.join(package:scriptdir(), "..", "..", "..", "frameworks", "SwiftRuntime", "src", "swift-runtime", "overlay")
            if not arm64 then
                import("@addon.toolchain.revenant.apple.lowered", {anonymous = true}).lower_swift_overlay_folder(uikit, "AVFoundation", nil, lookup_check.note)
                os.vcp(path.join(uikit, "stdlib", "public", "SwiftShims", "UIKitOverlayShims.h"), installed_shims .. "/")
                if not io.readfile(shim_modules):find("_SwiftUIKitOverlayShims", 1, true) then
                    io.writefile(shim_modules, io.readfile(shim_modules) ..
                                 "\nmodule _SwiftUIKitOverlayShims {\n  header \"UIKitOverlayShims.h\"\n}\n")
                end
                local revenant_shims = {{"_SwiftRevenantOSOverlayShims", "os", "RevenantOSOverlayShims.h"},
                                        {"_SwiftRevenantFoundationOverlayShims", "Foundation", "RevenantFileHandleShims.h"},
                                        {"_SwiftRevenantUIKitOverlayShims", "UIKit", "RevenantUIKitOverlayShims.h"}}
                for _, entry in ipairs(revenant_shims) do
                    os.vcp(path.join(revenant_overlay, entry[2], entry[3]), installed_shims .. "/")
                    if entry[2] == "os" then
                        os.vcp(path.join(revenant_overlay, "os", "RevenantOSLogRender.h"), installed_shims .. "/")
                    end
                    if not io.readfile(shim_modules):find(entry[1], 1, true) then
                        io.writefile(shim_modules, io.readfile(shim_modules) ..
                                     string.format("\nmodule %s {\n  header \"%s\"\n}\n", entry[1], entry[3]))
                    end
                end
            end
            lookup_check.finish(not arm64)
            local function overlay_sources_of(name, files)
                local found = {}
                for _, file in ipairs(files) do
                    table.insert(found, path.join(overlays, "stdlib", "public", "Darwin", name, file))
                end
                return found
            end
            if not arm64 then
                local cxx = path.join(source, "stdlib", "public", "Cxx")
                for _, header in ipairs({"libcxxshim.h", "libcxxstdlibshim.h"}) do
                    os.vcp(path.join(cxx, "cxxshim", header), installed_shims .. "/")
                end
                for _, entry in ipairs({{"CxxShim", "libcxxshim.h"}, {"CxxStdlibShim", "libcxxstdlibshim.h"}}) do
                    if not io.readfile(shim_modules):find(entry[1], 1, true) then
                        io.writefile(shim_modules, io.readfile(shim_modules) ..
                                     string.format("\nmodule %s {\n  header \"%s\"\n  requires cplusplus\n}\n", entry[1], entry[2]))
                    end
                end
                local cxx_flags = {"-cxx-interoperability-mode=default", "-strict-memory-safety", "-Xfrontend", "-empty-abi-descriptor",
                                   "-Xcc", "-nostdinc++"}
                for _, feature in ipairs({"AllowUnsafeAttribute", "SuppressedAssociatedTypesWithDefaults", "NonescapableTypes",
                                          "LifetimeDependence", "InoutLifetimeDependence", "LifetimeDependenceMutableAccessors", "Lifetimes"}) do
                    table.join2(cxx_flags, {"-enable-experimental-feature", feature})
                end
                local cxx_sources = {}
                for _, file in ipairs({"CxxConvertibleToBool.swift", "CxxConvertibleToCollection.swift", "CxxDictionary.swift", "CxxPair.swift",
                                       "CxxOptional.swift", "CxxSet.swift", "CxxRandomAccessCollection.swift", "CxxSequence.swift",
                                       "CxxBorrowingSequence.swift", "CxxVector.swift", "CxxSpan.swift", "UnsafeCxxIterators.swift"}) do
                    table.insert(cxx_sources, path.join(cxx, file))
                end
                build_overlay("Cxx", cxx_sources, {}, nil, {extra_flags = table.join(cxx_flags,
                              {"-enable-experimental-feature", "BuiltinModule", "-enable-upcoming-feature", "MemberImportVisibility"})})
                local std_sources = {}
                for _, file in ipairs({"std.swift", "Chrono.swift", "String.swift"}) do
                    table.insert(std_sources, path.join(cxx, "std", file))
                end
                build_overlay("CxxStdlib", std_sources, {"-lswiftCxx"}, nil, {extra_flags = table.join(cxx_flags,
                              {"-enable-experimental-feature", "AssumeResilientCxxTypes", "-disable-upcoming-feature", "MemberImportVisibility",
                               "-Xfrontend", "-module-interface-preserve-types-as-written",
                               "-Xfrontend", "-disable-module-selectors-in-module-interface",
                               "-Xcc", "-isystem", "-Xcc", libcxx:installdir("include", "c++", "v1")})})
            end
            build_overlay("ObjectiveC", overlay_sources_of("ObjectiveC", {"ObjectiveC.swift"}), {"-lswiftDarwin"})
            local dispatch_object = path.join(generated, "Dispatch.mm.o")
            os.vrunv(toolchain:tool("cc"), table.join({"-target", triple, "-miphoneos-version-min=" .. minimum, "-isysroot",
                     toolchain:config("sdkdir"), "-Os", "-DOS_OBJECT_SWIFT3=1", "-c",
                     path.join(overlays, "stdlib", "public", "Darwin", "Dispatch", "Dispatch.mm"),
                     "-o", dispatch_object}, objc_linker))
            build_overlay("Dispatch", overlay_sources_of("Dispatch", {"Dispatch.swift", "Block.swift", "Data.swift", "IO.swift",
                                                                      "Private.swift", "Queue.swift", "Source.swift", "Time.swift"}),
                          {"-lswiftDarwin", "-lswiftObjectiveC"}, {dispatch_object})
            build_overlay("CoreFoundation", overlay_sources_of("CoreFoundation", {"CoreFoundation.swift"}),
                          {"-lswiftDarwin", "-framework", "CoreFoundation"})
            local lowered = import("@addon.toolchain.revenant.apple.lowered", {anonymous = true})
            local lowered_headers = lowered.overlay(toolchain:config("sdkdir"), path.absolute("lowered"), nil, {}, nil, triple, runtime_reads.allowed_headers())
            local flat = import("@addon.toolchain.revenant.apple.flat_classes", {anonymous = true})
            local flat_flags = flat.link_flags(flat.stub_directory(toolchain:config("sdkdir"), path.join(generated, "flat-stubs")))
            local lowered_include = lowered.include_directory(path.absolute("lowered"))
            local graphics = expand(path.join(overlays, "stdlib", "public", "Darwin", "CoreGraphics", "CGFloat.swift.gyb"),
                                    path.join(generated, "CGFloat.swift"))
            local transform_members = path.join(revenant_overlay, "CoreGraphics", "CGAffineTransformMembers.swift")
            build_overlay("CoreGraphics", table.join({graphics, transform_members}, overlay_sources_of("CoreGraphics", {"CoreGraphics.swift", "Geometry.swift"})),
                          {"-lswiftDarwin", "-lswiftObjectiveC", "-lswiftCoreFoundation",
                           "-framework", "CoreGraphics", "-framework", "CoreFoundation"},
                          nil, {module_cache = coregraphics_cache, extra_flags = {"-Xcc", "-ivfsoverlay", "-Xcc", lowered_headers, "-Xcc", "-I", "-Xcc", lowered_include}})
            if not arm64 then
                build_overlay("os", {path.join(revenant_overlay, "os", "os.swift")},
                              {"-Xlinker", "-U", "-Xlinker", "_revenant_os_log_named", "-Xlinker", "-U", "-Xlinker", "_revenant_os_log_send",
                               "-Xlinker", "-U", "-Xlinker", "_revenant_os_log_type_enabled"})
            end

            local foundation = path.join(overlays, "stdlib", "public", "Darwin", "Foundation")
            local presentation_intent = path.join(package:scriptdir(), "..", "..", "..", "frameworks", "SwiftRuntime", "src", "swift-runtime", "overlay", "Foundation", "PresentationIntent.swift")
            local locale_language = path.join(package:scriptdir(), "..", "..", "..", "frameworks", "SwiftRuntime", "src", "swift-runtime", "overlay", "Foundation", "LocaleLanguage.swift")
            local attributed_string_markdown = path.join(package:scriptdir(), "..", "..", "..", "frameworks", "SwiftRuntime", "src", "swift-runtime", "overlay", "Foundation", "AttributedStringMarkdown.swift")
            local date_format_style = path.join(package:scriptdir(), "..", "..", "..", "frameworks", "SwiftRuntime", "src", "swift-runtime", "overlay", "Foundation", "DateFormatStyle.swift")
            local url_session_web_socket_task = path.join(package:scriptdir(), "..", "..", "..", "frameworks", "SwiftRuntime", "src", "swift-runtime", "overlay", "Foundation", "URLSessionWebSocketTask.swift")
            local url_percent_encoded = path.join(package:scriptdir(), "..", "..", "..", "frameworks", "SwiftRuntime", "src", "swift-runtime", "overlay", "Foundation", "URLPercentEncoded.swift")
            local url_components_encoded = path.join(package:scriptdir(), "..", "..", "..", "frameworks", "SwiftRuntime", "src", "swift-runtime", "overlay", "Foundation", "URLComponentsEncoded.swift")
            local url_directories = path.join(package:scriptdir(), "..", "..", "..", "frameworks", "SwiftRuntime", "src", "swift-runtime", "overlay", "Foundation", "URLDirectories.swift")
            local url_invalid_characters = path.join(package:scriptdir(), "..", "..", "..", "frameworks", "SwiftRuntime", "src", "swift-runtime", "overlay", "Foundation", "URLInvalidCharacters.swift")
            local file_handle = path.join(package:scriptdir(), "..", "..", "..", "frameworks", "SwiftRuntime", "src", "swift-runtime", "overlay", "Foundation", "FileHandle.swift")
            local values = expand(path.join(foundation, "NSValue.swift.gyb"), path.join(generated, "NSValue.swift"))
            local foundation_objects = {}
            for _, file in ipairs({"DataThunks.m", "BundleLookup.mm"}) do
                local object = path.join(generated, file .. ".o")
                os.vrunv(toolchain:tool("cc"), table.join({"-target", triple, "-miphoneos-version-min=" .. minimum, "-isysroot",
                         toolchain:config("sdkdir"), "-Os", "-I" .. path.join(source, "stdlib", "public", "SwiftShims"),
                         "-c", path.join(foundation, file), "-o", object}, objc_linker))
                table.insert(foundation_objects, object)
            end
            build_overlay("Foundation", table.join({values}, overlay_sources_of("Foundation", {
                "AffineTransform.swift", "Boxing.swift", "Calendar.swift", "CharacterSet.swift",
                "CheckClass.swift", "Codable.swift", "Collections+DataProtocol.swift", "ContiguousBytes.swift",
                "Data.swift", "DataProtocol.swift", "Date.swift", "DateComponents.swift", "DateInterval.swift",
                "Decimal.swift", "DispatchData+DataProtocol.swift", "FileManager.swift", "Foundation.swift",
                "IndexPath.swift", "IndexSet.swift", "JSONEncoder.swift", "Locale.swift", "Measurement.swift",
                "Notification.swift", "NSArray.swift", "NSCoder.swift", "NSData+DataProtocol.swift",
                "NSDate.swift", "NSDictionary.swift", "NSError.swift", "NSExpression.swift",
                "NSFastEnumeration.swift", "NSGeometry.swift", "NSIndexSet.swift", "NSItemProvider.swift",
                "NSNumber.swift", "NSObject.swift", "NSOrderedCollectionDifference.swift", "NSPredicate.swift",
                "NSRange.swift", "NSSet.swift", "NSSortDescriptor.swift", "NSString.swift", "NSStringAPI.swift",
                "NSStringEncodings.swift", "NSTextCheckingResult.swift", "NSUndoManager.swift", "NSURL.swift",
                "PersonNameComponents.swift", "PlistEncoder.swift", "Pointers+DataProtocol.swift",
                "Progress.swift", "ReferenceConvertible.swift", "Scanner.swift", "String.swift", "TimeZone.swift",
                "URL.swift", "URLCache.swift", "URLComponents.swift", "URLRequest.swift", "URLSession.swift",
                "UUID.swift"}), table.join({presentation_intent, locale_language, attributed_string_markdown, date_format_style, url_session_web_socket_task, url_percent_encoded, url_components_encoded, url_directories, url_invalid_characters},
                                           not arm64 and {file_handle} or {})),
                          table.join(flat_flags, {"-lswiftDarwin", "-lswiftObjectiveC", "-lswiftDispatch", "-lswiftCoreFoundation", "-lswiftCoreGraphics",
                           "-framework", "Foundation", "-framework", "CoreFoundation"}), foundation_objects,
                          {concurrency = true, module_cache = foundation_cache,
                           extra_flags = table.join({"-enable-experimental-feature", "Lifetimes", "-enable-experimental-feature", "AddressableTypes",
                                                     "-enable-experimental-feature", "BuiltinModule",
                                                     "-Xcc", "-ivfsoverlay", "-Xcc", lowered_headers, "-Xcc", "-I", "-Xcc", lowered_include},
                                                    package:is_arch("arm64") and {"-Xfrontend", "-disable-building-interface"} or {})})

            if not arm64 then
                local function generated_from(folder, name)
                    return expand(path.join(uikit, "stdlib", "public", "Darwin", folder, name .. ".gyb"), path.join(generated, name))
                end
                foundation_links = table.join(flat_flags, {"-lswiftDarwin", "-lswiftObjectiveC", "-lswiftDispatch", "-lswiftCoreFoundation",
                                    "-lswiftCoreGraphics", "-lswiftFoundation", "-framework", "Foundation", "-framework", "CoreFoundation"})
                build_overlay("QuartzCore", {generated_from("QuartzCore", "NSValue.swift"), path.join(revenant_overlay, "QuartzCore", "CAFrameRateRange.swift")},
                              table.join(foundation_links, {"-framework", "QuartzCore"}), nil,
                              {module_cache = quartzcore_cache, extra_flags = {"-Xcc", "-ivfsoverlay", "-Xcc", lowered_headers, "-Xcc", "-I", "-Xcc", lowered_include}})
                local coremedia_cache = path.join(generated, "module-cache-coremedia")
                os.mkdir(coremedia_cache)
                local lowered_cc = {"-Xcc", "-ivfsoverlay", "-Xcc", lowered_headers, "-Xcc", "-I", "-Xcc", lowered_include}
                local coremedia = path.join(uikit, "stdlib", "public", "Darwin", "CoreMedia")
                build_overlay("CoreMedia", {path.join(coremedia, "CMTime.swift"), path.join(coremedia, "CMTimeRange.swift"),
                                            path.join(revenant_overlay, "CoreMedia", "CMTimeHashable.swift"),
                                            path.join(revenant_overlay, "CoreMedia", "CMAttachmentBearer.swift"),
                                            path.join(revenant_overlay, "CoreMedia", "CMSampleBuffer.swift")},
                              table.join(foundation_links, {"-framework", "CoreMedia"}), nil,
                              {module_cache = coremedia_cache, extra_flags = lowered_cc})
                local avfoundation_cache = path.join(generated, "module-cache-avfoundation")
                os.mkdir(avfoundation_cache)
                local avfoundation = path.join(uikit, "stdlib", "public", "Darwin", "AVFoundation")
                local avfoundation_nsvalue = expand(path.join(avfoundation, "NSValue.swift.gyb"), path.join(generated, "AVFoundation-NSValue.swift"))
                local notification_names = interfaces.interface_blocks(interfaces.sdk_interface(toolchain:config("sdkdir"), "AVFoundation"),
                                                                       "extension Foundation.NSNotification.Name {")
                assert(#notification_names > 0, "the AVFoundation interface of the SDK at " .. toolchain:config("sdkdir") ..
                       " carries no extension of Foundation.NSNotification.Name, and the notification names its headers rename would be lost")
                local avfoundation_notifications = path.join(generated, "AVFoundation-NotificationNames.swift")
                io.writefile(avfoundation_notifications, "import Foundation\n\n" .. table.concat(notification_names, "\n") .. "\n")
                build_overlay("AVFoundation", {avfoundation_nsvalue, path.join(avfoundation, "AVCaptureDevice.swift"),
                                               path.join(avfoundation, "AVCapturePhotoOutput.swift"),
                                               path.join(avfoundation, "AVCaptureVideoDataOutput.swift"),
                                               path.join(avfoundation, "AVMetadataObject.swift"),
                                               path.join(revenant_overlay, "AVFoundation", "AVCaptureRefinements.swift"),
                                               avfoundation_notifications},
                              table.join(foundation_links, {"-lswiftCoreMedia", "-framework", "AVFoundation"}), nil,
                              {module_cache = avfoundation_cache, extra_flags = lowered_cc})
                local photos_cache = path.join(generated, "module-cache-photos")
                os.mkdir(photos_cache)
                local photos = path.join(uikit, "stdlib", "public", "Darwin", "Photos")
                local gated_phchange, gated = io.readfile(path.join(photos, "PHChange.swift")):gsub(
                    "@available%(iOS [%d%.]+, [^%)]*%)\nextension PHChange {", "@available(iOS " .. minimum .. ", *)\nextension PHChange {")
                assert(gated == 1, "PHChange.swift no longer declares its extension with an iOS availability the backport gate expects")
                io.writefile(path.join(generated, "PHChange.swift"), gated_phchange)
                build_overlay("Photos", {path.join(generated, "PHChange.swift"), path.join(photos, "PHProjectChangeRequest.swift")},
                              table.join(foundation_links, {"-lswiftCoreMedia", "-Xlinker", "-weak_framework", "-Xlinker", "Photos"}), nil,
                              {module_cache = photos_cache, extra_flags = lowered_cc})
                local mediaplayer_cache = path.join(generated, "module-cache-mediaplayer")
                os.mkdir(mediaplayer_cache)
                local mediaplayer = path.join(uikit, "stdlib", "public", "Darwin", "MediaPlayer")
                build_overlay("MediaPlayer", {path.join(mediaplayer, "MPMusicPlayerPlayParameters.swift")},
                              table.join(foundation_links, {"-framework", "MediaPlayer"}), nil,
                              {module_cache = mediaplayer_cache, extra_flags = lowered_cc})
                local coreaudio_cache = path.join(generated, "module-cache-coreaudio")
                os.mkdir(coreaudio_cache)
                local coreaudio = path.join(uikit, "stdlib", "public", "Darwin", "CoreAudio")
                build_overlay("CoreAudio", {path.join(coreaudio, "CoreAudio.swift")}, {"-framework", "CoreAudio"}, nil,
                              {module_cache = coreaudio_cache, extra_flags = lowered_cc})
                local callkit_cache = path.join(generated, "module-cache-callkit")
                os.mkdir(callkit_cache)
                build_overlay("CallKit", {path.join(revenant_overlay, "CallKit", "CXProviderConfiguration.swift")},
                              table.join(foundation_links, {"-Xlinker", "-weak_framework", "-Xlinker", "CallKit"}), nil,
                              {module_cache = callkit_cache, extra_flags = lowered_cc})
                local initializers = path.join(generated, "DesignatedInitializers.mm.o")
                os.vrunv(toolchain:tool("cc"), table.join({"-target", triple, "-miphoneos-version-min=" .. minimum, "-isysroot",
                         toolchain:config("sdkdir"), "-Os", "-c", path.join(uikit, "stdlib", "public", "Darwin", "UIKit", "DesignatedInitializers.mm"),
                         "-o", initializers}, objc_linker))
                local symbols_cache = path.join(generated, "module-cache-symbols")
                os.mkdir(symbols_cache)
                local symbols_sources = os.files(path.join(revenant_overlay, "Symbols", "*.swift"))
                table.sort(symbols_sources)
                build_overlay("Symbols", symbols_sources, table.join(foundation_links, {"-Xlinker", "-weak_framework", "-Xlinker", "Symbols"}), nil,
                              {module_cache = symbols_cache, extra_flags = lowered_cc})
                local uikit_cache = path.join(generated, "module-cache-lowered-uikit")
                os.mkdir(uikit_cache)
                build_overlay("UIKit", {path.join(uikit, "stdlib", "public", "Darwin", "UIKit", "UIKit.swift"),
                                        generated_from("UIKit", "UIKit_FoundationExtensions.swift"),
                                        path.join(revenant_overlay, "UIKit", "UIKitRevenant.swift"),
                                        path.join(revenant_overlay, "UIKit", "UIKitPointer.swift"),
                                        path.join(revenant_overlay, "UIKit", "UIKitSliderTrackConfiguration.swift"),
                                        path.join(revenant_overlay, "UIKit", "UIKitSymbolEffects.swift")},
                              table.join(foundation_links, {"-lswiftQuartzCore", "-lswiftSymbols", "-framework", "QuartzCore", "-framework", "UIKit"}), {initializers},
                              {module_cache = uikit_cache, extra_flags = {"-Xcc", "-ivfsoverlay", "-Xcc", lowered_headers, "-Xcc", "-I", "-Xcc", lowered_include}})
                local photosui_cache = path.join(generated, "module-cache-photosui")
                os.mkdir(photosui_cache)
                build_overlay("PhotosUI", {path.join(revenant_overlay, "PhotosUI", "PhotosUI.swift")},
                              table.join(foundation_links, {"-lswiftPhotos", "-lswiftUIKit", "-framework", "UIKit", "-Xlinker", "-weak_framework", "-Xlinker", "PhotosUI"}), nil,
                              {module_cache = photosui_cache, extra_flags = lowered_cc})

                local coredata = path.join(uikit, "stdlib", "public", "Darwin", "CoreData")
                local conformances = path.join(generated, "CoreData.mm.o")
                os.vrunv(toolchain:tool("cc"), table.join({"-target", triple, "-miphoneos-version-min=" .. minimum, "-isysroot",
                         toolchain:config("sdkdir"), "-Os", "-c", path.join(coredata, "CoreData.mm"), "-o", conformances}, objc_linker))
                build_overlay("CoreData", {path.join(coredata, "CocoaError.swift"), path.join(coredata, "NSManagedObjectContext.swift")},
                              table.join(foundation_links, {"-framework", "CoreData"}), {conformances})
            end
        end

        for _, library in ipairs({"StringProcessing"}) do
            local core_include = path.absolute(path.join("build", "core", "include"))
            configure(library:lower(), path.join(source, "Runtimes", "Supplemental", library),
                      {swiftflags = {"-resource-dir", resources, "-Xcc", "-I" .. core_include}, cxxflags = {"-I" .. core_include}}, {
                "-DSwiftCore_DIR=" .. path.absolute(path.join("build", "core", "cmake", "SwiftCore")),
                "-DCMAKE_FIND_PACKAGE_PREFER_CONFIG=YES", no_interface})
            offer(path.join(install, "*.swiftmodule"))
            offer(path.join(install, "iphoneos", "*.swiftmodule"))
            offer(path.join(install, "iphoneos", package:arch(), "*.dylib"))
            timed("supplemental:" .. library)
        end

        if not package:is_arch("arm64") then
            local simd = path.absolute("simd")
            os.mkdir(simd)
            local simd_module = os.files(path.join(toolchain:config("sdkdir"), "usr", "lib", "swift", "simd.swiftmodule", "*-apple-ios.swiftinterface"))
            assert(#simd_module > 0, "the SDK at %s carries no simd.swiftmodule; the Swift half of simd cannot be built",
                   toolchain:config("sdkdir"))
            table.sort(simd_module, function (a, b) return path.basename(a) < path.basename(b) end)
            os.vcp(simd_module[1], path.join(simd, "simd.swift"))
            local simd_text = {}
            for line in io.readfile(path.join(simd, "simd.swift")):gmatch("[^\n]+") do
                if not line:startswith("// swift-") and not line:startswith("// swift-module-flags-ignorable") then
                    table.insert(simd_text, line)
                end
            end
            io.writefile(path.join(simd, "simd.swift"), table.concat(simd_text, "\n") .. "\n")
            local simd_release = toolchain:config("sdkdir"):match("iPhoneOS([%d%.]+)%.sdk$")
            assert(simd_release, "the SDK at " .. toolchain:config("sdkdir") .. " is not an iPhoneOS SDK the simd patches name")
            local simd_patches = os.files(path.join(os.scriptdir(), "patches", "simd", simd_release, "*.patch"))
            assert(#simd_patches > 0, "the simd overlay has no patch for the iPhoneOS " .. simd_release .. " SDK; add patches/simd/" .. simd_release)
            table.sort(simd_patches)
            for _, patch in ipairs(simd_patches) do
                os.vrunv("patch", {"-p1", "-i", patch}, {curdir = simd})
            end
            local simd_links = {"-lswiftDarwin", "-lswiftObjectiveC", "-framework", "Foundation", "-framework", "CoreFoundation"}
            build_overlay("simd", {path.join(simd, "simd.swift")}, simd_links, nil)
        end

        local platform_dir = path.join(install, "iphoneos")
        os.mkdir(platform_dir)
        for _, built in ipairs(table.join(os.filedirs(path.join(install, "*.swiftmodule")), os.files(path.join(install, "*.dylib")),
                                          os.files(path.join(platform_dir, package:arch(), "*.dylib")))) do
            os.vmv(built, path.join(platform_dir, path.filename(built)))
        end
        os.tryrm(path.join(platform_dir, package:arch()))
        for _, entry in ipairs({"clang", "apinotes", "module.modulemap"}) do
            os.tryrm(path.join(install, entry))
            os.vcp(path.join(compiler:installdir("lib"), "swift", entry), path.join(install, entry))
        end
        os.vcp(path.join(platform_root, "LICENSE.txt"), package:installdir("licenses") .. "/")
        timed("install:layout")
        local own = os.files(path.join(platform_dir, "*.dylib"))
        if #own > 0 then
            local deps = {}
            for _, dep in ipairs(package:orderdeps()) do
                if not dep:is_binary() and not dep:is_toolchain() then
                    table.join2(deps, os.files(path.join(dep:installdir(), "**.dylib")))
                end
            end
            import("@addon.toolchain.revenant.apple.library_versions", {anonymous = true}).check(table.join(own, deps))
        end
        local runtime = import("@addon.toolchain.revenant.apple.shared_runtime", {anonymous = true})
        local name, ui = runtime.package_name("swift-runtime", runtime.identity(package)), runtime.package_name("swift-runtime-ui", runtime.identity(package))
        local version = runtime.package_version(runtime.identity(package))
        local libraries, ui_libraries = {}, {}
        for _, library in ipairs(os.files(path.join(platform_dir, "*.dylib"))) do
            table.insert(({libswiftQuartzCore = ui_libraries, libswiftUIKit = ui_libraries})[path.basename(library)] or libraries, library)
        end
        local cxx = runtime.package_name("libcxx", runtime.identity(libcxx))
        local depends, ui_depends = {string.format("%s (= %s)", cxx, runtime.package_version(runtime.identity(libcxx)))}, {string.format("%s (= %s)", name, version)}
        runtime.stage({packages = {{name = name, version = version, title = "Swift runtime " .. runtime.identity(package):sub(1, 8),
                                    description = "The Swift runtime and the overlays of one build of Revenant's revenant@swift-runtime,",
                                    depends = depends,
                                    libraries = libraries},
                                   {name = ui, version = version, title = "Swift runtime UI " .. runtime.identity(package):sub(1, 8),
                                    description = "The overlays of QuartzCore and UIKit of one build of Revenant's revenant@swift-runtime,",
                                    depends = ui_depends,
                                    libraries = ui_libraries}},
                       root = path.join(package:installdir("share"), "root"),
                       metadata = path.join(package:installdir("share"), "shared-packages"), strip = {"-x"}})
        for _, library in ipairs(table.join(libraries, ui_libraries)) do
            os.rm(library)
        end
        package:setenv("REVENANT_SHARED_PACKAGE", name .. "=" .. cxx .. ";" .. ui .. "=" .. name)
        timed("package")
        if marked then
            print("swift-runtime: where the install went, every phase in the order it ran:")
            local total = 0
            for _, row in ipairs(marked) do
                printf("swift-runtime:   %-26s %8.1fs\n", row[1], row[2])
                total = total + row[2]
            end
            printf("swift-runtime:   %-26s %8.1fs\n", "total", total)
        end
    end)

    on_install("macosx", function (package)
        raise("%s is the Swift runtime of iOS, so configure the project for iOS before requiring it: xmake f -P . -p iphoneos -a armv7 --component=Swift", package:name())
    end)

    on_test(function (package)
        local swift = import("@addon.toolchain.revenant.apple.swift", {anonymous = true})
        local resources = path.join(package:installdir("lib"), "swift")
        local install = path.join(resources, "iphoneos")
        local shared = import("@addon.toolchain.revenant.apple.shared_runtime", {anonymous = true})
        local libraries = path.join(package:installdir("share"), "root", shared.folder_of(shared.package_name("swift-runtime", shared.identity(package))))
        local ui = path.join(package:installdir("share"), "root", shared.folder_of(shared.package_name("swift-runtime-ui", shared.identity(package))))
        if package:is_arch("arm64") then
            for _, library in ipairs({"swiftCore", "swift_Concurrency", "swiftDarwin", "swiftObjectiveC", "swiftDispatch",
                                      "swiftCoreFoundation", "swiftCoreGraphics", "swiftFoundation"}) do
                assert(os.isfile(path.join(libraries, "lib" .. library .. ".dylib")),
                       "the arm64 runtime has no lib" .. library .. ".dylib")
            end
            return
        end
        for _, kind in ipairs({"swift-runtime", "swift-runtime-ui"}) do
            assert(os.isfile(path.join(package:installdir("share"), "shared-packages", shared.package_name(kind, shared.identity(package)) .. ".json")),
                   "the runtime left no description of its " .. kind .. " package")
        end
        for _, library in ipairs({"swiftQuartzCore", "swiftUIKit"}) do
            assert(os.isfile(path.join(ui, "lib" .. library .. ".dylib")), "the UI package has no lib" .. library .. ".dylib")
            assert(not os.isfile(path.join(libraries, "lib" .. library .. ".dylib")), "lib" .. library .. ".dylib is in the runtime package too")
        end
        assert(#os.files(path.join(install, "*.dylib")) == 0, "the runtime keeps a second copy of its libraries")
        local installed = os.files(path.join(ui, "*.dylib"))
        table.join2(installed, os.files(path.join(libraries, "*.dylib")))
        for _, library in ipairs({"swiftCore", "swift_Concurrency", "swiftDarwin", "swiftSynchronization", "swiftObservation",
                                  "swift_StringProcessing", "swift_RegexParser", "swiftRegexBuilder"}) do
            assert(os.isfile(path.join(libraries, "lib" .. library .. ".dylib")), "the runtime has no lib" .. library .. ".dylib")
        end
        for _, module in ipairs({"Swift", "_Concurrency", "Darwin", "Synchronization", "Observation", "_StringProcessing"}) do
            assert(os.isdir(path.join(install, module .. ".swiftmodule")) or os.isfile(path.join(install, module .. ".swiftmodule")),
                   "the runtime has no " .. module .. " module")
        end
        local linked = {}
        for _, alias in ipairs({"libcxx"}) do
            local dep = package:dep(alias)
            if dep then
                table.join2(linked, os.files(path.join(dep:installdir("lib"), "*.dylib")))
            end
        end
        local dyld = import("@addon.toolchain.revenant.apple.dyld", {anonymous = true})
        local read = dyld.image_imports(installed, linked, package:arch())
        local found = {}
        for _, library in ipairs(table.orderkeys(read.imports)) do
            local names = {}
            for symbol, weak in pairs(read.imports[library]) do
                if weak and not read.exported[symbol] and not read.flat[library][symbol] then
                    names[symbol] = true
                end
            end
            found[library] = table.orderkeys(names)
        end
        local toolchain = assert(package:toolchains(), "the runtime is built with the apple-ios toolchain")[1]
        toolchain:load()

        local minimum = toolchain:config("deployment")
        local firmware = import("@addon.toolchain.revenant.apple.firmware", {anonymous = true})
        local pinned = package:dep("iphoneos-firmware") or raise("the imports of the %s runtime for iOS %s are checked against the libraries of that release, and no %s firmware of iOS %s is pinned in the toolchain's firmware pins (module revenant.apple.firmware_pins)", package:arch(), minimum, package:arch(), minimum)
        local cachefile = firmware.shared_cache(firmware.rootfs(pinned), package:arch())
        local cache = dyld.load(cachefile)
        local differs = import("@addon.toolchain.revenant.apple.runtime_guards", {anonymous = true}).compare(found, {
            imports = read.imports, exported = read.exported,
            minimum = minimum,
            minimum_exports = function (symbol) return dyld.exported_at(cache, symbol) end})
        assert(#differs == 0, "the runtime's imports and its guard table differ at " .. toolchain:config("deployment") ..
               ":\n  " .. table.concat(differs, "\n  "))

        dyld.check(cachefile, table.join(installed, linked), package:installdir(),
                   {exempt = linked, runtime = installed, guards = import("@addon.toolchain.revenant.apple.runtime_guards", {anonymous = true}).guards()})

        for _, entry in ipairs({"shims", "clang", "apinotes", "module.modulemap"}) do
            assert(os.exists(path.join(resources, entry)),
                   "the runtime installs no " .. entry .. ", and a port could not use it as a resource directory")
        end
        local exported = os.iorunv("xcrun", {"nm", "-gU", path.join(libraries, "libswiftCore.dylib")})
        assert(exported:find("%s_" .. package:data("mark") .. "%s"),
               "libswiftCore.dylib does not carry the mark of the build it is, so a program could be linked against another")

        local compiler = assert(package:dep("swift"), "the runtime is built with toolchain@swift")
        local source = os.tmpfile() .. ".swift"
        io.writefile(source, "import Darwin\nimport Synchronization\npublic func held() -> Int32 { return Darwin.getpid() }\n")
        local _, loaded = os.iorunv(path.join(compiler:installdir("bin"), "swiftc"),
                                 {"-target", package:arch() .. "-apple-ios" .. toolchain:config("deployment"),
                                  "-clang-target", package:arch() .. "-apple-ios" .. toolchain:config("deployment"),
                                  "-sdk", toolchain:config("sdkdir"), "-resource-dir", resources, "-Rmodule-loading",
                                  "-Xfrontend", "-current-swift-runtime", "-typecheck", source})
        for _, module in ipairs({"Darwin", "Synchronization", "Swift"}) do
            local from = loaded:match("loaded module '" .. module .. "'; source: '([^']*)'")
            assert(from and from:startswith(resources),
                   "a port would compile against " .. module .. " from " .. (from or "nowhere") .. ", not against this runtime's own")
        end
        os.tryrm(source)

        local folder = os.tmpfile() .. ".dir"
        os.mkdir(folder)
        io.writefile(path.join(folder, "port.c"), "int main(void) { return 0; }\n")
        local common = {"-target", package:arch() .. "-apple-ios", "-miphoneos-version-min=" .. toolchain:config("deployment"),
                        "-isysroot", toolchain:config("sdkdir"), "-Wno-incompatible-sysroot"}
        for _, flag in ipairs(table.wrap(toolchain:get("shflags"))) do
            if flag:startswith("-fuse-ld=") or flag:startswith("-mlinker-version=") then
                table.insert(common, flag)
            end
        end
        local function links(mark)
            return try { function ()
                os.vrunv(toolchain:tool("cc"), table.join(common, {path.join(folder, "port.c"), "-L" .. libraries, "-lswiftCore",
                         "-Wl,-u,_" .. mark, "-o", path.join(folder, "port")}))
                return true
            end }
        end
        assert(links(package:data("mark")), "a port must link against the runtime it was built against, by its mark")
        assert(not links("revenant_swift_runtime_not_this_build"),
               "a port must not link against a runtime whose mark it does not name; the mark is what keeps builds apart")
        os.tryrm(folder)
    end)
