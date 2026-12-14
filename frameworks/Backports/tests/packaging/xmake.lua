local here = os.scriptdir()
local toolchain = path.join(os.projectdir(), "toolchain")
local addon = path.join(toolchain, "tests", "addon")

if is_plat("iphoneos") then
    target("backports_install")
        set_kind("phony")
        set_default(false)
        add_tests("install")
        on_test(function (target, opt)
            local modules = path.join(toolchain, "modules", "revenant")
            local packages = import("apple.backports", {rootdir = modules, anonymous = true}).framework_packages()
            local failures = {}
            for _, framework in ipairs(table.orderkeys(packages)) do
                local name = packages[framework]
                local scratch = import("fixtures", {rootdir = addon, anonymous = true}).scratch()
                for _, failure in ipairs(import("backports_install", {rootdir = here, anonymous = true}).failures({
                    package = name, xmake = os.programfile(), root = os.projectdir(), scratch = scratch})) do
                    table.insert(failures, failure)
                end
            end
            for _, failure in ipairs(failures) do
                cprint("${red}%s", failure)
            end
            return #failures == 0
        end)
    target_end()
    return
end

includes(path.join(toolchain, "tests", "suites.lua"))

local packages = {"ld64", "ldid", "iphoneos-sdk", "llvm", "strip"}

suites("backports_packages", {"backports_package_test"}, packages, nil, nil, here)

if get_config("tests") == "device" then
    suites("backports_device", {"callkit_screen_test", "swift_link_test"}, table.join(packages, {"swift"}), "device", nil, here)
    suites("backports_firmware", {"flat_classes_test", "bazel_toolchain_test"}, packages, "device",
           {bazel_toolchain_test = {"bazel", "lipo"}}, here)
end
