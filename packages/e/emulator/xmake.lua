package("emulator")
    set_kind("binary")
    set_homepage("https://github.com/revenant-ios/emulator")
    set_description("Revenant's emulator for an iPhone OS or iOS firmware's own userland: it boots the firmware over an emulated XNU on macOS arm64 hosts, for the devices and releases Revenant emulates. Provenance and required attribution in the emulator's NOTICE.")
    set_license("MPL-2.0")

    add_urls("https://github.com/revenant-ios/emulator.git")
    add_versions("2026.12.14", "91b4b142d8757ae7d4a3485c4cf55a10a217fafd")

    add_configs("sdl", {description = "Build the SDL2 window backend, for watching a guest on the desktop.", default = false, type = "boolean"})
    add_configs("ffmpeg", {description = "Build the FFmpeg audio decoder, for a guest that plays compressed audio.", default = false, type = "boolean"})

    on_install("macosx|arm64", function (package)
        local project = path.absolute(".")
        os.vrunv(os.programfile(), {"f", "-P", project, "-p", "macosx", "-a", "arm64", "-m", "release", "-y",
                                    "--emulator_sdl=" .. (package:config("sdl") and "y" or "n"),
                                    "--emulator_ffmpeg=" .. (package:config("ffmpeg") and "y" or "n")})
        os.vrunv(os.programfile(), {"build", "-P", project, "-y", "emulator"})
        os.vrunv(os.programfile(), {"install", "-P", project, "-o", package:installdir(), "-y", "emulator"})
        local binary = path.join(package:installdir("bin"), "emulator")
        local allowed = {"/usr/lib/", "/System/", "@rpath/libvulkan", path.translate(os.getenv("XMAKE_GLOBALDIR") or path.join(os.getenv("HOME"), ".xmake"))}
        local linked = os.iorunv("otool", {"-L", binary})
        for line in linked:gmatch("[^\n]+") do
            local library = line:match("^%s+(%S+)")
            local known = false
            for _, prefix in ipairs(allowed) do
                known = known or (library and library:startswith(prefix))
            end
            if library and not known then
                raise("the emulator links %s, which is neither a system library nor one of its packages; the build found a library outside Revenant", library)
            end
        end
        local licenses = package:installdir("licenses")
        os.mkdir(licenses)
        os.cp(path.join("LICENSE"), path.join(licenses, "LICENSE"))
        os.cp(path.join("docs", "reference", "notice.md"), path.join(licenses, "NOTICE"))
    end)

    on_test(function (package)
        local listed = os.iorunv(path.join(package:installdir("bin"), "emulator"), {"profile", "--list"})
        assert(listed:find("iPhone3,1", 1, true))
    end)
