package("rules-apple")
    includes(path.join(os.scriptdir(), "port", "digest.lua"))
    add_configs("sources", {description = "The digest of this recipe, its patches and its port folder, so a changed patch or file is a different package.", default = rules_apple_sources_digest, type = "string", readonly = true})
    set_homepage("https://github.com/ali-fareed/rules_apple")
    set_description("The Bazel Apple application rules, with what bazel-toolchain needs and the rules give no setting for as patches")
    set_license("Apache-2.0")

    -- A fork: its commits over bazelbuild/rules_apple are part of what an application which pins it builds with.
    add_urls("https://github.com/ali-fareed/rules_apple/archive/$(version).tar.gz", {version = function (version)
        return ({["2026.09.14"] = "485016eb5b0948cc17307064e7977a6d68e94046"})[tostring(version)]
    end})
    add_versions("2026.09.14", "0d6387ee8ad5725b5789e37220a3f381236883c866fadf64b78cd473bcb9aa2d")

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
        for _, file in ipairs({"MODULE.bazel", "apple/ios.bzl", "apple/internal/BUILD"}) do
            assert(os.isfile(path.join(package:installdir(), file)), "the rules have no " .. file)
        end
    end)
