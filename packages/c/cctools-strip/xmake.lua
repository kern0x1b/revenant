package("cctools-strip")
    set_kind("toolchain")
    set_homepage("https://github.com/tpoechtrager/cctools-port")
    set_description("Apple's strip from cctools-port, which strips linked images; it does not strip object files")
    set_license("APSL-2.0")

    add_urls("https://github.com/revenant-ios/cctools-port/archive/$(version).tar.gz", {version = function (version)
        return ({["1030.6.3"] = "e29e9d270f33b3f1a6cc1f27a5387e53aedd937d"})[tostring(version)]
    end})
    add_versions("1030.6.3", "5007049642e4e974249069723b45e5d5aec72e330c3cb9b81d2713c6adfdefda")

    local digests = {"xmake.lua=" .. hash.sha256(path.join(os.scriptdir(), "xmake.lua"))}
    for _, file in ipairs(os.files(path.join(os.scriptdir(), "patches", "*.patch"))) do
        table.insert(digests, path.filename(file) .. "=" .. hash.sha256(file))
    end
    table.sort(digests)
    add_configs("recipe", {description = "The digest of this recipe and its patches, so a changed strip is a different package.", default = hash.strhash128(table.concat(digests, ";")), type = "string", readonly = true})

    on_fetch(function (package, opt)
        if opt.system then
            return false
        end
    end)

    on_install("@macosx", function (package)
        local cctools = path.absolute("cctools")
        os.vrunv("./configure", {"--target=arm-apple-darwin11", "--disable-lto-support", "--disable-xar-support",
                                 "--disable-tapi-support", "CC=cc", "CXX=c++"}, {curdir = cctools})
        local parallel = import("revenant.parallel", {anonymous = true})
        for _, part in ipairs({{"libstuff"}, {"libmacho"}, {"misc", "strip"}}) do
            parallel.hold(nil, function (width)
                os.vrunv("make", table.join({"-C"}, part, {"-j" .. width}), {curdir = cctools})
            end)
        end
        os.vcp(path.join(cctools, "misc", "strip"), path.join(package:installdir("bin"), "strip"))
        os.vcp(path.join(cctools, "APPLE_LICENSE"), package:installdir("licenses", "cctools"))
    end)

    on_test(function (package)
        local program = path.join(package:installdir("bin"), "strip")
        local stripped = path.absolute("stripped-itself")
        os.tryrm(stripped)
        os.vrunv(program, {"-S", "-o", stripped, program})
        assert(os.isfile(stripped))
        os.rm(stripped)
    end)
