package("render-png")
    set_kind("binary")
    set_homepage("https://github.com/kern0x1b/revenant/tree/main/toolchain")
    set_description("render-png: draws a PDF page or a bitmap into an sRGB PNG with an alpha channel, through this machine's CoreGraphics")
    set_license("MIT")

    local digests = {}
    for _, file in ipairs(os.files(path.join(os.scriptdir(), "..", "..", "..", "toolchain", "src", "render-png", "**"))) do
        table.insert(digests, path.filename(file) .. "=" .. hash.sha256(file))
    end
    table.sort(digests)
    add_configs("sources", {description = "The digest of the tool's sources, so a changed source is a different package.", default = hash.strhash128(table.concat(digests, ";")), type = "string", readonly = true})

    on_fetch(function (package, opt)
        if opt.system then
            return false
        end
    end)

    on_install("@macosx", function (package)
        -- the toolchain modules come from the project that installs this package: it includes revenant.lua at its top level
        local recipes = try { function () return import("package_recipes", {anonymous = true}) end }
        if not recipes then
            raise("%s needs the revenant toolchain modules: the project that requires it must include <revenant>/toolchain/includes/revenant.lua", package:name())
        end
        local project = path.join(recipes.build_folder(package), "project")
        os.mkdir(project)
        io.writefile(path.join(project, "xmake.lua"), table.concat({
            "set_project(\"render-png\")",
            "set_xmakever(\"3.1.2\")",
            "add_rules(\"mode.release\", \"mode.debug\")",
            "set_defaultmode(\"release\")",
            "option(\"component\", {type = \"string\", default = \"\"})",
            "includes(\"" .. import("data", {anonymous = true}).src("render-png") .. "\")",
            ""}, "\n"))
        os.vrunv(os.programfile(), {"f", "-P", project, "-p", "macosx", "-a", os.arch(), "-m", "release", "-y"}, {curdir = project})
        os.vrunv(os.programfile(), {"build", "-P", project, "-y", "render-png"}, {curdir = project})
        os.vrunv(os.programfile(), {"install", "-P", project, "-y", "-o", package:installdir(), "render-png"}, {curdir = project})
        os.vcp(import("data", {anonymous = true}).licence(), package:installdir("licenses"))
    end)

    on_test(function (package)
        local program = path.join(package:installdir("bin"), "render-png")
        local status = os.execv(program, {}, {try = true})
        assert(status == 64, "render-png without arguments exits with " .. tostring(status) .. ", not with its usage")
    end)
