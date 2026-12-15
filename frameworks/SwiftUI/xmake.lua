option("swiftui_snapshot_only", {default = "", showmenu = true,
                                 description = "Have the snapshot bundle render only the scenario of this name."})
option("swiftui_perf", {default = false, showmenu = true,
                        description = "Have the demo application run its timing scenarios after launch and quit."})

local component = get_config("component")
if component ~= "" and component ~= "SwiftUI" and component ~= "SwiftUIDemo" then
    return
end

if is_plat("iphoneos") then
    if component == "SwiftUI" or component == "SwiftUIDemo" then
        add_requires("revenant@swift-runtime", {alias = "swift-runtime"})
        add_requires("revenant@libcxx", {alias = "libcxx"})
        add_requires("revenant@combine", {alias = "combine"})
    end

    local foundation = (os.getenv("REVENANT_BACKPORTS_LIBRARIES") or "") == ""
    if foundation then
        add_requires("revenant@backports", {alias = "backports"})
    end
    local function foundation_packages()
        if foundation then
            add_packages("backports")
        end
    end

    local function weak_import_waiver()
        add_values("revenant.waive.weak-imports",
                   "every weak import is reached only behind #available or carried by the backports: the runtime's overlays built with availability checking on, Combine's run-loop timer tolerance, compiler-rt's version check")
    end

    local function relink_after_backports()
        before_build(function (target)
            local out = target:targetfile()
            if not os.isfile(out) then
                return
            end
            for _, dep in pairs(target:deps()) do
                if dep:kind() == "shared" and string.find(dep:name(), "Backports$") and os.isfile(dep:targetfile())
                   and os.mtime(dep:targetfile()) > os.mtime(out) then
                    os.rm(out)
                    return
                end
            end
        end)
    end

    local function demo_application(identifier, name, ...)
        add_rules("revenant::app", "revenant::swift")
        add_deps("SwiftUI")
        add_packages("combine")
        foundation_packages()
        add_files("examples/showcase/*.swift")
        add_deps("UIKitBackports", "CoreDataBackports")
        relink_after_backports()
        add_frameworks("UIKit", "Foundation", "CoreGraphics", "QuartzCore", "CoreData")
        set_optimize("fastest")
        set_values("app.plist-file", "examples/showcase/Info.plist")
        set_values("app.plist", "CFBundleIdentifier=" .. identifier, "CFBundleDisplayName=" .. name, ...)
        set_values("revenant.control", "examples/showcase/control")
        set_values("revenant.version", "1.0.0")
        weak_import_waiver()
    end

    local function probe_daemon(control, ...)
        add_rules("revenant::daemon", "revenant::swift")
        add_deps("SwiftUI")
        add_packages("combine")
        foundation_packages()
        add_files(...)
        add_deps("UIKitBackports", "CoreDataBackports")
        relink_after_backports()
        add_frameworks("UIKit", "Foundation", "CoreGraphics", "QuartzCore", "CoreData")
        set_optimize("fastest")
        set_values("revenant.control", control)
        set_values("revenant.version", "1.0.0")
        weak_import_waiver()
    end

    target("SwiftUI")
        set_kind("static")
        add_rules("revenant::swift")
        add_packages("combine", {public = true})
        foundation_packages()
        set_optimize("fastest")
        add_files("src/*.swift")
        set_values("swift.cxx_interop", "off")
        add_deps("MapKitBackports")
        add_values("swift.flags", "-enforce-exclusivity=unchecked", "-suppress-warnings", "-module-link-name", "SwiftUI")
        add_frameworks("UIKit", "QuartzCore", "CoreGraphics", "CoreData", "Foundation", "CoreFoundation", "MapKit", "CoreLocation")

    if component == "SwiftUI" then
        return
    end

    target("SwiftUIDemo")
        demo_application("space.kern0x1b.swiftui.demo", "SwiftUI")
        if has_config("swiftui_perf") then
            add_values("app.plist", "SwiftUIPerf=YES")
        end

    target("SwiftUISnapshots")
        demo_application("space.kern0x1b.swiftui.snapshots", "SwiftUISnapshots", "SwiftUISnapshots=YES", "SwiftUISnapshotImages=YES")
        local only = get_config("swiftui_snapshot_only")
        if only and only ~= "" then
            add_values("app.plist", "SwiftUISnapshotOnly=" .. only)
        end

    includes("examples/showcase/device")

    if component == "SwiftUIDemo" then
        return
    end

    target("SwiftUITests")
        probe_daemon("tests/control", "tests/main.swift")
        set_values("swift.flags", "-disable-availability-checking")

    target("SwiftUITypeChecks")
        set_kind("phony")
        set_default(false)
        add_deps("SwiftUI")
        add_tests("tables-positive", {source = "tests/typechecks/tables/positive.swift"})
        add_tests("tables-negative", {source = "tests/typechecks/tables/negative.swift", rejected = "conform to 'TableRowContent'"})
        add_tests("tables-negative-widget-bundle", {source = "tests/typechecks/tables/negative-widget-bundle.swift",
                                                    rejected = "could not be inferred", swiftflags = {"-disable-availability-checking"}})
        add_tests("tables-negative-widget-concrete", {source = "tests/typechecks/tables/negative-widget-concrete.swift",
                                                      rejected = "could not be inferred", swiftflags = {"-disable-availability-checking"}})
        add_tests("tabs-positive", {source = "tests/typechecks/tabs/positive.swift"})
        add_tests("tabs-negative", {source = "tests/typechecks/tabs/negative.swift", rejected = "conform to specified type 'TabContent'"})
        add_tests("geometry-positive", {source = "tests/typechecks/geometry/positive.swift"})
        add_tests("hosting-positive", {source = "tests/typechecks/hosting/positive.swift"})
        add_tests("combine-positive", {source = "tests/typechecks/combine/positive.swift"})
        add_tests("combine-negative", {source = "tests/typechecks/combine/negative.swift", rejected = "cannot find type 'AnyCancellable' in scope"})
        add_tests("maps-positive", {source = "tests/typechecks/maps/positive.swift"})
        add_tests("maps-negative", {source = "tests/typechecks/maps/negative.swift", rejected = "conform to 'View'"})
        on_test(function (target, opt)
            local swift = import("revenant.apple.swift")
            local module = target:dep("SwiftUI")
            local toolchain = module:toolchain("apple-ios")
            toolchain:load()
            local runtime = assert(module:pkg("swift-runtime"), "SwiftUI is compiled against revenant@swift-runtime")
            local swiftc = assert(table.wrap((runtime:envs() or {}).SWIFT_EXEC)[1], "swift-runtime names no compiler; reinstall it")
            local modules = {"-I", module:data("swift.moduledir")}
            for _, dependency in ipairs(module:orderpkgs()) do
                for _, folder in ipairs(table.wrap((dependency:envs() or {}).REVENANT_SWIFT_MODULES)) do
                    table.join2(modules, {"-I", folder})
                end
            end
            for _, dependency in ipairs(module:orderdeps()) do
                if dependency:data("swift.moduledir") then
                    table.join2(modules, {"-I", dependency:data("swift.moduledir")})
                end
                for _, folder in ipairs(table.wrap(dependency:get("includedirs", {interface = true}))) do
                    table.join2(modules, {"-I", folder})
                end
            end
            local argv = table.join(swift.runtime_flags({
                architecture = module:arch(), deployment = toolchain:config("deployment"), sdk = toolchain:config("sdkdir"),
                resources = path.join(runtime:installdir(), "lib", "swift"),
                plugins = table.wrap((runtime:envs() or {}).SWIFT_PLUGIN_PATH)[1], module = "TypeChecks"}),
                modules, table.wrap(module:values("swift.flags")), table.wrap(opt.swiftflags),
                {"-module-cache-path", path.join(target:autogendir(), "mc"), "-typecheck", path.join(target:scriptdir(), opt.source)})
            local log = path.join(target:autogendir(), opt.name .. ".log")
            os.mkdir(path.directory(log))
            local file = io.open(log, "w")
            local status = os.execv(swiftc, argv, {stdout = file, stderr = file, try = true})
            file:close()
            local output = io.readfile(log)
            local first = output:match("[^\n]*error:[^\n]*")
            if not opt.rejected then
                if status == 0 and output == "" then
                    return true
                end
                print("%s: it should compile, and %s", opt.name, first or ("the compiler exited " .. status .. " without saying why"))
                return false
            end
            if status ~= 0 and first and first:find(opt.rejected, 1, true) then
                return true
            end
            print("%s: a rejection naming %s was expected, and %s", opt.name, opt.rejected, first or (status == 0 and "it compiled" or "the compiler said nothing"))
            return false
        end)

    target("SwiftUIABI")
        set_kind("phony")
        set_default(false)
        add_deps("SwiftUI")
        add_tests("apple-interface")
        on_test(function (target, opt)
            local abi = import("check", {rootdir = path.join(os.scriptdir(), "tests", "abi"), anonymous = true})
            local module = target:dep("SwiftUI")
            local toolchain = module:toolchain("apple-ios")
            toolchain:load()
            local runtime = assert(module:pkg("swift-runtime"), "SwiftUI is compiled against revenant@swift-runtime")
            local swiftc = assert(table.wrap((runtime:envs() or {}).SWIFT_EXEC)[1], "swift-runtime names no compiler; reinstall it")
            local sdk = toolchain:config("sdkdir")
            local version = json.loadfile(path.join(sdk, "SDKSettings.json")).Version
            local providers = {module:targetfile()}
            for _, pattern in ipairs({path.join(runtime:installdir(), "**.a"), path.join(runtime:installdir(), "**.dylib")}) do
                table.join2(providers, os.files(pattern))
            end
            for _, dependency in ipairs(module:orderdeps()) do
                if dependency:kind() == "shared" then
                    table.insert(providers, dependency:targetfile())
                end
            end
            abi.main(swiftc, "arm64e-apple-ios" .. version, sdk, table.unpack(providers))
            return true
        end)
end

if is_plat("macosx") then
    add_requires("toolchain@iphoneos-sdk 26.2", {alias = "swiftui-abi-sdk", host = true})
    add_requires("toolchain@swift 6.4.0", {alias = "swiftui-abi-swift", host = true})
    target("SwiftUIABIHost")
        set_kind("phony")
        set_default(false)
        add_packages("swiftui-abi-sdk", "swiftui-abi-swift")
        add_tests("host-interface")
        on_test(function (target, opt)
            local abi = import("check", {rootdir = path.join(os.scriptdir(), "tests", "abi"), anonymous = true})
            local workspace = import("revenant.workspace", {anonymous = true})
            local swiftc = path.join(target:pkg("swiftui-abi-swift"):installdir(), "usr", "bin", "swiftc")
            local sdk = path.join(target:pkg("swiftui-abi-sdk"):installdir(), "Developer.app", "Contents", "Developer", "Platforms", "iPhoneOS.platform", "Developer", "SDKs", "iPhoneOS26.2.sdk")
            local triple = "arm64e-apple-ios26.2"
            local output = workspace.run("swiftui", "abi", "module")
            os.mkdir(output)
            local object = path.join(output, "SwiftUI.o")
            os.vrunv(swiftc, table.join({"-c", "-wmo", "-target", triple, "-sdk", sdk, "-parse-as-library", "-enable-library-evolution", "-module-name", "SwiftUI", "-suppress-warnings", "-o", object}, os.files(path.join(os.scriptdir(), "src", "*.swift"))))
            local providers = {object, path.join(sdk, "System", "Library", "Frameworks", "SwiftUI.framework", "SwiftUI.tbd"),
                                path.join(sdk, "System", "Library", "Frameworks", "SwiftUICore.framework", "SwiftUICore.tbd"),
                                path.join(sdk, "System", "Library", "Frameworks", "Foundation.framework", "Foundation.tbd")}
            table.join2(providers, os.files(path.join(sdk, "usr", "lib", "swift", "*.tbd")))
            table.join2(providers, os.files(path.join(sdk, "usr", "lib", "libobjc.tbd")))
            table.join2(providers, os.files(path.join(sdk, "usr", "lib", "libSystem.tbd")))
            abi.main(swiftc, triple, sdk, table.unpack(providers))
            return true
        end)
end
