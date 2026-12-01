package("render-png")
    set_kind("toolchain")
    set_description("Draws a PDF page or a bitmap into an sRGB PNG with an alpha channel, through this machine's CoreGraphics")
    set_license("MIT")

    local source = path.join(os.scriptdir(), "..", "..", "..", "toolchain", "src", "render-png", "render-png.m")
    add_configs("recipe", {description = "The digest of this recipe and its source, so a changed program is a different package.", default = hash.strhash128(hash.sha256(path.join(os.scriptdir(), "xmake.lua")) .. hash.sha256(source)), type = "string", readonly = true})

    on_fetch(function (package, opt)
        if opt.system then
            return false
        end
    end)

    on_install("@macosx", function (package)
        local source = path.join(package:scriptdir(), "..", "..", "..", "toolchain", "src", "render-png", "render-png.m")
        os.mkdir(package:installdir("bin"))
        os.vrunv("cc", {"-O2", "-fobjc-arc", "-Wall", "-Wextra", "-Werror", source, "-o",
                        path.join(package:installdir("bin"), "render-png"), "-framework", "Foundation",
                        "-framework", "CoreGraphics", "-framework", "ImageIO"})
    end)

    on_test(function (package)
        local program = path.join(package:installdir("bin"), "render-png")
        local status = os.execv(program, {}, {try = true})
        assert(status == 64, "render-png without arguments exits with " .. tostring(status) .. ", not with its usage")
    end)
