package("cctools-lipo")
    set_kind("toolchain")
    set_homepage("https://github.com/tpoechtrager/cctools-port")
    set_description("Apple's lipo and bitcode_strip from cctools-port, which thin a linked image and take its bitcode out")
    set_license("APSL-2.0")

    -- The cctools-port commit that packages/l/ld64 builds the linker from.
    add_urls("https://github.com/tpoechtrager/cctools-port/archive/$(version).tar.gz", {version = function (version)
        return ({["1030.6.3"] = "904de2a71d4da6a9b30d2efaf912a10ddc7d9ddb"})[tostring(version)]
    end})
    add_versions("1030.6.3", "6809ba18b6b4f4646b17b1baba48f9a0cb94425cc334272918ba944fd7399b32")

    add_configs("recipe", {description = "The digest of this recipe, so changed tools are a different package.", default = hash.sha256(path.join(os.scriptdir(), "xmake.lua")), type = "string", readonly = true})

    on_fetch(function (package, opt)
        if opt.system then
            return false
        end
    end)

    on_install("@macosx", function (package)
        local cctools = path.absolute("cctools")
        os.vrunv("./configure", {"--target=arm-apple-darwin11", "--disable-lto-support", "--disable-xar-support",
                                 "--disable-tapi-support", "CC=cc", "CXX=c++"}, {curdir = cctools})
        local parallel = import("@addon.revenant.parallel", {anonymous = true})
        for _, part in ipairs({{"libstuff"}, {"libmacho"}, {"misc", "lipo", "bitcode_strip"}}) do
            parallel.hold(nil, function (width)
                os.vrunv("make", table.join({"-C"}, part, {"-j" .. width}), {curdir = cctools})
            end)
        end
        for _, tool in ipairs({"lipo", "bitcode_strip"}) do
            os.vcp(path.join(cctools, "misc", tool), path.join(package:installdir("bin"), tool))
        end
        os.vcp(path.join(cctools, "APPLE_LICENSE"), package:installdir("licenses", "cctools"))
    end)

    on_test(function (package)
        local lipo = path.join(package:installdir("bin"), "lipo")
        local described = os.iorunv(lipo, {"-info", lipo})
        assert(described:find("architecture", 1, true), described)
        local copy = path.absolute("without-bitcode")
        os.tryrm(copy)
        os.vrunv(path.join(package:installdir("bin"), "bitcode_strip"), {lipo, "-r", "-o", copy})
        assert(os.isfile(copy))
        os.rm(copy)
    end)
