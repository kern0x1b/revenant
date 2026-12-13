if is_plat("iphoneos") then
    includes("packages")
    return
end

if get_config("component") ~= "" then
    return
end

includes("codegen")

local addon = path.join(os.scriptdir(), "addon")
local toolchain = path.directory(os.scriptdir())
add_requires("revenant@ld64 956.6", {alias = "ld64"})
add_requires("revenant@ldid 2.1.5-procursus7+23.gaf86971", {alias = "ldid"})
add_requires("revenant@iphoneos-sdk 26.2", {alias = "iphoneos-sdk"})
add_requires("revenant@llvm 23.1.3", {alias = "llvm", configs = {libraries = true}})
add_requires("revenant@bazel 9.3.3", {alias = "bazel", system = false})
add_requires("revenant@cctools-lipo 1030.6.3", {alias = "lipo", system = false})
add_requires("revenant@cctools-strip 1030.6.3", {alias = "strip", system = false})
add_requires("revenant@render-png", {alias = "render-png", system = false})
add_requires("revenant@resvg 0.50.0", {alias = "resvg", system = false})

local light = {"assets_extract_test", "backports_link_test", "backports_requirement_test", "backports_selection_test", "backports_versions_test", "binding_test", "cache_test", "ccache_test", "clone_copy_test", "checkout_test", "cmake_debug_test", "compat_test", "compile_metal_test", "deb_check_test", "descriptions_test", "analysis_cache_test", "device_guard_test", "slice_lock_test", "concurrent_scratch_test", "fresh_worktree_test", "stale_clone_test", "dyld_caches_test", "digest_test", "emulator_boot_test", "emulator_run_test", "emulator_source_test", "exclusive_test", "firmware_test", "golden_generation_test", "host_install_test", "host_load_test", "install_failure_test", "kernelcache_test", "pin_regress_test", "process_wait_test", "requires_sources_test", "runtime_guards_test",
               "data_test", "dependency_keys_test", "launch_test", "library_versions_test", "llvm_inputs_test", "locale_order_test", "located_test", "lock_test", "lowered_device_macros_test", "lowered_doc_comment_test", "lowered_overlay_introduced_test", "nested_project_test", "nsdata_fallback_test", "os_log_fallback_test", "runtime_reads_test", "rust_test", "sdk_rule_test", "sdk_store_test", "own_store_test", "shared_store_test", "sdkstubs_test", "sources_test", "swiftui_package_test", "coverage_test", "export_bundle_test", "touch_test", "app_assets_test", "isolate_test", "retention_test", "clean_busy_test", "source_lock_test", "store_install_test", "store_retention_test", "swift_flags_test", "swift_interface_blocks_test", "swift_rule_test", "vfs_directory_test", "wrapper_test", "workspace_test", "recompiler_fresh_test", "light_suites_test", "tmp_use_test", "sandbox_profile_test", "blur_lifecycle_test", "universal_runtime_test"}

local packaged = {"application_test", "architectures_test", "atomics_test", "availability_floor_test", "backports_package_test", "blocks_test", "carried_test", "checks_test", "device_test",
                  "debian_test", "dyld_test", "gdb_test", "headerpad_test", "lowered_import_test", "lowered_link_test", "lowered_options_test", "macho_test", "objc_bool_test", "objc_test", "operators_test",
                  "optimisation_test", "order_file_test", "overlay_cache_test", "overlay_content_test", "overlay_stubs_test", "platform_libraries_test", "rebind_test", "shared_runtime_test", "thumb_sectdiff_test", "tls_test", "toolchain_check_test", "vision_text_test", "weak_test", "webkit_engine_package_test"}

local device = {"callkit_screen_test", "compat_device_test", "emulator_test", "launchd_home_test", "overlay_enums_test", "port_test", "swift_cxx_test", "swift_cxx_thread_local_test", "swift_link_test", "swift_sdk_test", "swift_test", "swift_underlying_module_test", "tweak_test"}

if get_config("tests") == "device" then
    local compiler = "6.4.0"
    add_requires("revenant@swift " .. compiler, {alias = "swift", system = false})
    add_requires("revenant@swift-bootstrap " .. compiler, {alias = "swift-bootstrap", host = true, system = false, optional = true})
end

local install_hints = {
    ["iphoneos-sdk"] = "configure the project with ./xmakew f -P . first, which installs it",
}

local function suites(name, list, packages, group, own)
    target(name)
        set_kind("phony")
        set_default(false)
        if group then
            set_group(group)
        end
        if #packages > 0 then
            add_packages(table.unpack(packages))
        end
        for _, needed in pairs(own or {}) do
            add_packages(table.unpack(needed))
        end
        for _, suite in ipairs(list) do
            add_tests(suite)
        end
        on_test(function (target, opt)
            local suite = path.filename(opt.name)
            for _, name in ipairs(table.join(packages, own and own[suite] or {})) do
                if not target:pkg(name) then
                    raise("%s is not installed on this machine, so %s cannot run; %s", name, suite,
                          install_hints[name] or "install it from the requirement of that name in toolchain/tests/xmake.lua")
                end
            end
            local arguments = {modules = path.join(toolchain, "modules")}
            if #packages > 0 then
                table.join2(arguments, {
                    ld64 = path.join(target:pkg("ld64"):installdir(), "bin", "ld"),
                    ldid = path.join(target:pkg("ldid"):installdir(), "bin", "ldid"),
                    strip = path.join(target:pkg("strip"):installdir(), "bin", "strip"),
                    clang = path.join(target:pkg("llvm"):installdir(), "bin", "clang"),
                    sdk = os.dirs(path.join(target:pkg("iphoneos-sdk"):installdir(), "Developer.app", "Contents", "Developer",
                                            "Platforms", "iPhoneOS.platform", "Developer", "SDKs", "iPhoneOS*.sdk"))[1]
                })
            end
            if target:pkg("bazel") then
                arguments.bazel = target:pkg("bazel"):installdir()
                arguments.bazel_version = import("core.project.project").required_package("bazel"):requirestr():match("%s(%S+)$")
            end
            if target:pkg("lipo") then
                arguments.lipo = path.join(target:pkg("lipo"):installdir(), "bin", "lipo")
            end
            for name, program in pairs({["render-png"] = "render_png", resvg = "resvg"}) do
                if target:pkg(name) then
                    arguments[program] = path.join(target:pkg(name):installdir(), "bin", name)
                end
            end
            if target:pkg("swift") then
                arguments.swift = target:pkg("swift"):installdir()
            end
            if target:pkg("swift-bootstrap") then
                arguments.swift_bootstrap = target:pkg("swift-bootstrap"):installdir()
            end
            local failures = {}
            try {
                function ()
                    failures = import(suite, {rootdir = addon, anonymous = true}).failures(arguments)
                end,
                catch {
                    function (raised)
                        failures = {"the suite raised an error: " .. tostring(raised)}
                    end
                }
            }
            for _, failure in ipairs(failures) do
                cprint("${red}%s: %s", suite, failure)
            end
            return #failures == 0
        end)
    target_end()
end

local packages = {"ld64", "ldid", "iphoneos-sdk", "llvm", "strip"}

suites("toolchain_light", light, {})
suites("toolchain_packages", packaged, packages)
suites("toolchain_packages", {"sincospi_test"}, packages)
suites("toolchain_packages", {"bazel_test"}, packages, nil, {bazel_test = {"bazel"}})
suites("toolchain_asset_catalog", {"asset_catalog_test"}, {}, nil, {asset_catalog_test = {"render-png", "resvg"}})
if get_config("tests") == "device" then
    suites("toolchain_device", device, table.join(packages, {"swift"}), "device", {swift_sdk_test = {"swift-bootstrap"}})
    suites("toolchain_device", {"bazel_imports_test"}, packages, "device", {bazel_imports_test = {"bazel"}})
    suites("toolchain_device", {"bazel_metal_test"}, packages, "device", {bazel_metal_test = {"bazel"}})
    -- These install the Backports package, whose generator reads the iOS 6.1.3 class inventory of the firmware.
    suites("toolchain_firmware", {"flat_classes_test", "dependency_images_test"}, packages, "device")
    suites("toolchain_firmware", {"bazel_toolchain_test"}, packages, "device", {bazel_toolchain_test = {"bazel", "lipo"}})

    local bench = path.join(os.scriptdir(), "bench")
    local workloads = {"msgsend", "alloc", "collections", "strings", "compute"}
    target("bench")
        set_kind("phony")
        set_default(false)
        set_group("device")
        add_packages(table.unpack(packages))
        for _, name in ipairs(workloads) do
            add_tests(name)
        end
        on_test(function (target, opt)
            local name = path.filename(opt.name)
            local sdk = os.dirs(path.join(target:pkg("iphoneos-sdk"):installdir(), "Developer.app", "Contents", "Developer",
                                          "Platforms", "iPhoneOS.platform", "Developer", "SDKs", "iPhoneOS*.sdk"))[1]
            local failures = import("run", {rootdir = bench, anonymous = true}).check(name, {
                clang = path.join(target:pkg("llvm"):installdir(), "bin", "clang"),
                ld64 = path.join(target:pkg("ld64"):installdir(), "bin", "ld"),
                ld64_version = import("core.project.project").required_package("ld64"):requirestr():match("%s(%S+)$"),
                ldid = path.join(target:pkg("ldid"):installdir(), "bin", "ldid"),
                sdk = sdk
            })
            for _, failure in ipairs(failures) do
                cprint("${red}bench/%s: %s", name, failure)
            end
            return #failures == 0
        end)
    target_end()
end
