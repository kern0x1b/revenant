package("farmdec")
    set_homepage("https://github.com/okitec/farmdec")
    set_description("farmdec, the AArch64 decoder rellume lifts with: okitec's tree at a commit, with our decoding fixes as commits on a patched branch")
    set_license("BSD-3-Clause")

    local commit = "fff2f4bbdcf831f171f3809f50b24f7dfd3db64a"
    add_urls("https://github.com/revenant-ios/farmdec/archive/" .. commit .. ".tar.gz")
    add_versions("2022.02.08", "5885248af02c480c3847fe962db98a8960ef3b0b31b8d2a3b242bb4a301d90fb")
    local digests = {"xmake.lua=" .. hash.sha256(path.join(os.scriptdir(), "xmake.lua"))}
    add_configs("recipe", {description = "The digest of this recipe, so a changed recipe is a different build.", default = hash.strhash128(table.concat(digests, ";")), type = "string", readonly = true})

    on_install(function (package)
        io.writefile("xmake.lua", [[
add_rules("mode.release")
target("farmdec")
    set_kind("static")
    add_files("decode.c")
    add_headerfiles("farmdec.h")
]])
        import("package.tools.xmake").install(package)
        os.cp("LICENSE", package:installdir("licenses") .. "/")
    end)

    on_test(function (package)
        assert(package:has_cfuncs("fad_decode", {includes = {"stdint.h", "farmdec.h"}}))
    end)
