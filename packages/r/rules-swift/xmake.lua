package("rules-swift")
    set_homepage("https://github.com/bazelbuild/rules_swift")
    set_description("The Bazel Swift rules, with what bazel-toolchain needs and the rules give no setting for as patches")
    set_license("Apache-2.0")

    add_urls("https://github.com/revenant-ios/rules_swift/archive/$(version).tar.gz", {version = function (version)
        return ({["2026.09.09"] = "70a7c9c56f55ffbbf7aa23b163c5ec98b168fc2c"})[tostring(version)]
    end})
    add_versions("2026.09.09", "685f9ee90e891e02b0addca87f1d57f8dc91849b2763deaaf4a2cd492b007852")

    on_fetch(function (package, opt)
        if opt.system then
            return false
        end
    end)

    on_install(function (package)
        os.vcp("*", package:installdir() .. "/", {symlink = true})
    end)
