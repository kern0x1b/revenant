set_project("firmware-tools")
set_xmakever("3.1.3")
add_rules("mode.release", "mode.debug")
add_rules("plugin.compile_commands.autoupdate", {outputdir = "build"})
set_defaultmode("release")

target("revenant-firmware")
    set_kind("binary")
    add_files("src/revenant-firmware.swift")
    add_tests("kernelcache")
    on_test(function (target, opt)
        import("kernelcache", {rootdir = path.join(os.scriptdir(), "tests")})(target:targetfile())
        return true
    end)
