package("emulator-guest")
    set_homepage("https://github.com/revenant-ios/revenant/tree/main/toolchain")
    set_description("revenant-runner, the daemon that starts a test inside an emulated device and writes its verdict, and revenant-sblaunch, which has SpringBoard launch an application, and revenant-shot, which writes the screen as a PNG, built by Revenant's own rules for the port's architecture and minimum release")
    set_license("MIT")

    on_install("iphoneos", function (package)
        local toolchain = assert(package:toolchains(), "emulator-guest is built with the apple-ios toolchain")[1]
        toolchain:load()
        local root = path.translate(path.join(package:scriptdir(), "..", "..", ".."))
        local recipes = import("@addon.toolchain.revenant.package_recipes", {anonymous = true})
        local wrapper = import("@addon.toolchain.revenant.apple.wrapper", {anonymous = true})
        local project = path.join(recipes.build_folder(package), "guest")
        os.mkdir(project)
        local lines = wrapper.preamble(package)
        table.join2(lines, {
            "option(\"component\", {type = \"string\", default = \"\"})",
            "includes(\"" .. path.join(root, "frameworks", "EmulatorGuest", "src", "guest") .. "\")",
            "set_defaultplat(\"iphoneos\")",
            "set_defaultarchs(\"iphoneos|" .. package:arch() .. "\")",
            ""})
        io.writefile(path.join(project, "xmake.lua"), table.concat(lines, "\n"))
        os.vrunv(os.programfile(), {"f", "-P", project, "-p", "iphoneos", "-a", package:arch(), "-m", "release", "-y"}, {curdir = project})
        os.vrunv(os.programfile(), {"build", "-P", project, "-y", "revenant-runner", "revenant-sblaunch", "revenant-shot"}, {curdir = project, envs = {REVENANT_RELEASE = "1"}})
        os.vrunv(os.programfile(), {"install", "-P", project, "-y", "-o", package:installdir(), "revenant-runner", "revenant-sblaunch", "revenant-shot"}, {curdir = project})
        os.vcp(import("@addon.toolchain.revenant.data", {anonymous = true}).licence(), package:installdir("licenses"))
    end)
