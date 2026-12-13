package("rules-swift")
    includes(path.join(os.scriptdir(), "port", "digest.lua"))
    add_configs("sources", {description = "The digest of this recipe, its patches and its port folder, so a changed patch or file is a different package.", default = rules_swift_sources_digest, type = "string", readonly = true})
    set_homepage("https://github.com/bazelbuild/rules_swift")
    set_description("The Bazel Swift rules, with what bazel-toolchain needs and the rules give no setting for as patches")
    set_license("Apache-2.0")

    add_urls("https://github.com/bazelbuild/rules_swift/archive/$(version).tar.gz", {version = function (version)
        return ({["2026.09.09"] = "dd10a2497a691237eb9716586acee1a9c4fe3e59"})[tostring(version)]
    end})
    add_versions("2026.09.09", "0693d53bda53bcf078f5c909570ea8bbdbc8405c5d9ff5dd42bf9bcba4f3ba40")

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
        for _, file in ipairs({"MODULE.bazel", "swift/swift_library.bzl", "tools/worker/BUILD"}) do
            assert(os.isfile(path.join(package:installdir(), file)), "the rules have no " .. file)
        end
    end)
