local TESTS = os.scriptdir()
local toolchain = path.directory(TESTS)
local addon = path.join(TESTS, "addon")

function suites_addon()
    return addon
end

local install_hints = {
    ["iphoneos-sdk"] = "configure the project with xmake f -P . first, which installs it",
}

function suites(name, list, packages, group, own, folder)
    local dir = folder or addon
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
            local arguments = {modules = path.join(toolchain, "modules", "revenant"), toolchain = toolchain, addon = addon}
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
            if target:pkg("emulator") then
                arguments.emulator = path.join(target:pkg("emulator"):installdir(), "bin", "emulator")
            end
            local failures = {}
            try {
                function ()
                    failures = import(suite, {rootdir = dir, anonymous = true}).failures(arguments)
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
