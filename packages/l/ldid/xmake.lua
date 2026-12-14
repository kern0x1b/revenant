package("ldid")
    set_kind("binary")
    set_homepage("https://github.com/ProcursusTeam/ldid")
    set_description("Signs Mach-O binaries with a code signature and entitlements, the way a jailbroken device accepts them")
    set_license("AGPL-3.0-or-later")

    add_urls("https://github.com/revenant-ios/ldid/archive/$(version).tar.gz", {version = function (version)
        return ({["2.1.5-procursus7+23.gaf86971"] = "0bdaae0d1edc8bd7fb8684622aa8e55e010bdf9d"})[tostring(version)]
    end})
    add_versions("2.1.5-procursus7+23.gaf86971", "5f5416abc4f9fc701b2dc45f04b194aa28cbc0995b283cdc3f9780588bc8f181")
    add_deps("revenant@libplist 2.7.0", {host = true})
    add_deps("revenant@openssl-host 4.0.2", {host = true})

    on_install("@macosx", function (package)
        local recipes = import("revenant.package_recipes", {anonymous = true})
        local cflags, ldflags = {}, {}
        for _, name in ipairs({"libplist", "openssl-host"}) do
            local flags = recipes.dependency_flags(package:dep(name))
            for _, folder in ipairs(flags.includedirs) do
                table.insert(cflags, "-I" .. folder)
            end
            for _, define in ipairs(flags.defines) do
                table.insert(cflags, "-D" .. define)
            end
            for _, folder in ipairs(flags.linkdirs) do
                table.insert(ldflags, "-L" .. folder)
            end
            for _, link in ipairs(flags.links) do
                table.insert(ldflags, "-l" .. link)
            end
        end
        os.vrunv("make", {"ldid", "LIBPLIST_INCLUDES=", "LIBPLIST_LIBS=", "LIBCRYPTO_INCLUDES=", "LIBCRYPTO_LIBS="},
                 {envs = {CPPFLAGS = table.concat(cflags, " "), LDFLAGS = table.concat(ldflags, " ")}})
        os.cp("ldid", package:installdir("bin"))
        os.cp("COPYING", package:installdir("licenses"))
    end)

    on_test(function (package)
        os.vrunv(path.join(package:installdir("bin"), "ldid"), {"-h"})
    end)
