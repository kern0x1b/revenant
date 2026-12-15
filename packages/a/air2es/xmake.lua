package("air2es")
    set_kind("binary")
    set_homepage("https://github.com/revenant-ios/revenant/tree/main/frameworks/Backports/src/air2es")
    set_description("air2es: translates the AIR of a Metal render library into the OpenGL ES 2 folder (<metallib>.es2/) which the Metal port loads")
    set_license("MIT")
    set_policy("package.strict_compatibility", true)
    add_deps("toolchain@llvm 21.1.6", {alias = "llvm", host = true})

    on_fetch(function (package, opt)
        if opt.system then
            return false
        end
    end)

    on_install("@macosx", function (package)
        local recipes = import("@addon.toolchain.revenant.package_recipes", {anonymous = true})
        local project = path.join(recipes.build_folder(package), "project")
        os.mkdir(project)
        local root = path.normalize(path.join(package:scriptdir(), "..", "..", ".."))
        io.writefile(path.join(project, "xmake.lua"), table.concat({
            "set_project(\"air2es\")",
            "set_xmakever(\"3.1.2\")",
            "add_rules(\"mode.release\", \"mode.debug\")",
            "set_defaultmode(\"release\")",
            "includes(\"" .. path.join(root, "frameworks", "Backports", "src", "air2es") .. "\")",
            ""}, "\n"))
        os.vrunv(os.programfile(), {"f", "-P", project, "-p", "macosx", "-a", os.arch(), "-m", "release", "-y",
                                    "--air2es_llvm=" .. package:dep("llvm"):installdir()}, {curdir = project})
        os.vrunv(os.programfile(), {"build", "-P", project, "-y", "air2es"}, {curdir = project})
        os.vrunv(os.programfile(), {"install", "-P", project, "-y", "-o", package:installdir(), "air2es"}, {curdir = project})
        os.vcp(path.join(root, "LICENSE"), path.join(package:installdir("licenses"), "LICENSE"))
    end)

    on_test(function (package)
        local program = path.join(package:installdir("bin"), "air2es")
        local status = os.execv(program, {}, {try = true})
        assert(status == 2, "air2es without arguments exits with " .. tostring(status) .. ", not with its usage")
    end)
