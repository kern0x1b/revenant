package("apple-support")
    set_homepage("https://github.com/bazelbuild/apple_support")
    set_description("The Bazel helpers and platforms of Apple builds, with what bazel-toolchain needs and the rules give no setting for as patches")
    set_license("Apache-2.0")

    add_urls("https://github.com/revenant-ios/apple_support/archive/$(version).tar.gz", {version = function (version)
        return ({["2026.08.21"] = "3750057e2820468e3dc34a69a28035ac17206a80"})[tostring(version)]
    end})
    add_versions("2026.08.21", "5d82f865de848818d0d7bad35c000cbd0dd103290a439fb0a979d4a953e5e69a")

    local digests = {"xmake.lua=" .. hash.sha256(path.join(os.scriptdir(), "xmake.lua"))}
    for _, file in ipairs(os.files(path.join(os.scriptdir(), "patches", "*.patch"))) do
        table.insert(digests, path.filename(file) .. "=" .. hash.sha256(file))
    end
    table.sort(digests)
    add_configs("recipe", {description = "The digest of this recipe and its patches, so changed rules are a different package.", default = hash.strhash128(table.concat(digests, ";")), type = "string", readonly = true})

    on_fetch(function (package, opt)
        if opt.system then
            return false
        end
    end)

    on_install(function (package)
        os.vcp("*", package:installdir() .. "/", {symlink = true})
    end)
