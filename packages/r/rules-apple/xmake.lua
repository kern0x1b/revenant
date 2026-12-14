package("rules-apple")
    set_homepage("https://github.com/ali-fareed/rules_apple")
    set_description("The Bazel Apple application rules, with what bazel-toolchain needs and the rules give no setting for as patches")
    set_license("Apache-2.0")

    add_urls("https://github.com/revenant-ios/rules_apple/archive/$(version).tar.gz", {version = function (version)
        return ({["2026.09.14"] = "b4704dbff7401faed2e3b9081d102fe1ea8eac35"})[tostring(version)]
    end})
    add_versions("2026.09.14", "981abf00c21500581cd617332d0c4352dd4b1f8c8f2c2fa42a26a2b95d05c64f")

    on_fetch(function (package, opt)
        if opt.system then
            return false
        end
    end)

    on_install(function (package)
        os.vcp("*", package:installdir() .. "/", {symlink = true})
    end)
