package("apple-support")
    includes(path.join(os.scriptdir(), "port", "digest.lua"))
    add_configs("sources", {description = "The digest of this recipe, its patches and its port folder, so a changed patch or file is a different package.", default = apple_support_sources_digest, type = "string", readonly = true})
    set_homepage("https://github.com/bazelbuild/apple_support")
    set_description("The Bazel helpers and platforms of Apple builds, with what bazel-toolchain needs and the rules give no setting for as patches")
    set_license("Apache-2.0")

    add_urls("https://github.com/bazelbuild/apple_support/archive/$(version).tar.gz", {version = function (version)
        return ({["2026.08.21"] = "872de7149cfbcaaf854c7867e98b6d4798ba0d27"})[tostring(version)]
    end})
    add_versions("2026.08.21", "2017d9a9b75db491b1fb8bd7ffc6a1f1b53dc10a6d2f84a929edd4fd526d8f76")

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
        local patches = os.files(path.join(package:scriptdir(), "patches", "*.patch"))
        table.sort(patches)
        for _, patch in ipairs(patches) do
            os.vrunv("patch", {"-p1", "-i", patch})
        end
        os.vcp("*", package:installdir() .. "/", {symlink = true})
    end)

    on_test(function (package)
        for _, file in ipairs({"MODULE.bazel", "lib/apple_support.bzl", "platforms/BUILD"}) do
            assert(os.isfile(path.join(package:installdir(), file)), "the module has no " .. file)
        end
    end)
