package("resvg")
    set_kind("binary")
    set_homepage("https://github.com/linebender/resvg")
    set_description("The SVG renderer, as the binary of the official macOS release")
    set_license("Apache-2.0 OR MIT")
    set_policy("package.strict_compatibility", true)

    local machine = os.arch() == "arm64" and "aarch64" or "x86_64"
    add_urls("https://github.com/linebender/resvg/releases/download/v$(version)/resvg-macos-" .. machine .. ".zip")
    add_versions("0.50.0", os.arch() == "arm64" and "8155b569f2b93723ba3645b53536eead3b591c8faf62bdaafd3033ba37838837"
                                                 or "f47150b41b41842c629ea9c397ce0f3373451549f47ea1c44f950866a992363f")

    on_fetch(function (package, opt)
        if opt.system then
            return false
        end
    end)

    on_install("@macosx", function (package)
        local resvg = path.join(package:installdir("bin"), "resvg")
        os.cp("resvg", resvg)
        os.runv("chmod", {"755", resvg})
    end)

    on_test(function (package)
        local version = os.iorunv(path.join(package:installdir("bin"), "resvg"), {"--version"}):trim()
        assert(version == package:version_str(), "resvg reports " .. version .. ", not " .. package:version_str())
    end)
