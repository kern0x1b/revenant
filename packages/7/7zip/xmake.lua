package("7zip")
    set_kind("binary")
    set_homepage("https://www.7-zip.org")
    set_description("The 7-Zip archiver, as the 7zz binary of the official macOS release, which reads a disk image without mounting it")
    set_license("LGPL-2.1-or-later")
    set_policy("package.strict_compatibility", true)

    add_urls("https://github.com/ip7z/7zip/releases/download/$(version)-mac.tar.xz",
             {version = function (version) return version .. "/7z" .. tostring(version):gsub("%.", "") end})
    add_versions("25.01", "26aa75bc262bb10bf0805617b95569c3035c2c590a99f7db55c7e9607b2685e0")

    on_fetch(function (package, opt)
        if opt.system then
            return false
        end
    end)

    on_install("@macosx", function (package)
        os.cp("7zz", path.join(package:installdir("bin"), "7zz"))
        os.runv("chmod", {"755", path.join(package:installdir("bin"), "7zz")})
        os.cp("License.txt", path.join(package:installdir("licenses"), "License.txt"))
    end)

    on_test(function (package)
        local banner = os.iorunv(path.join(package:installdir("bin"), "7zz"), {})
        assert(banner:find(package:version_str(), 1, true), "7zz does not report " .. package:version_str() .. ": " .. banner)
    end)
