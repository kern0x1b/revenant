package("dynarmic")
    set_homepage("https://github.com/MC-XiaoXiao/dynarmic")
    set_description("Dynarmic, the ARM dynamic recompiler the emulator runs a guest's CPU on: MC-XiaoXiao's tree at a commit, with our arm64 backend and test hooks as commits in revenant-ios/dynarmic")
    set_license("0BSD")

    local commit = "511706a59a23528d175ab3024249845d26ded660"
    add_urls("https://github.com/revenant-ios/dynarmic/archive/" .. commit .. ".tar.gz")
    add_versions("6.7.0", "ea176c38e892319882578b18878f843d45638b1000aa83e5bc30cc6f5526bdd7")

    local identity = {commit}
    local digests = {"xmake.lua=" .. hash.sha256(path.join(os.scriptdir(), "xmake.lua"))}
    add_defines("DYNARMIC_BUILD_FINGERPRINT=0x" .. hash.strhash128(table.concat(identity, "\n")):sub(1, 16) .. "ULL")
    add_configs("recipe", {description = "The digest of this recipe, so a changed flag is a different build; the patches it applies are in the build hash.", default = hash.strhash128(table.concat(digests, ";")), type = "string", readonly = true})

    add_configs("test_emit_failure", {description = "Compile the fault-injection hooks of the portable emitter, for tests.", default = false, type = "boolean"})

    add_deps("cmake", "ninja", {kind = "binary", host = true})
    add_deps("revenant@boost 1.81.0")
    add_links("dynarmic", "mcl", "fmt")

    on_install("macosx|arm64", function (package)
        local boost = package:dep("boost"):installdir("include")
        local configs = {"-DCMAKE_BUILD_TYPE=Release",
                         "-DBUILD_SHARED_LIBS=OFF",
                         "-DDYNARMIC_FRONTENDS=A32",
                         "-DDYNARMIC_TESTS=OFF",
                         "-DDYNARMIC_ENABLE_TEST_EMIT_FAILURE=" .. (package:config("test_emit_failure") and "ON" or "OFF"),
                         "-DDYNARMIC_USE_BUNDLED_EXTERNALS=ON",
                         "-DDYNARMIC_USE_LLVM=OFF",
                         "-DDYNARMIC_WARNINGS_AS_ERRORS=OFF",
                         "-DDYNARMIC_USE_PRECOMPILED_HEADERS=OFF",
                         "-DBoost_NO_SYSTEM_PATHS=ON",
                         "-DBOOST_ROOT=" .. boost,
                         "-DBoost_INCLUDE_DIR=" .. boost}
        import("package.tools.cmake").install(package, configs, {cmake_generator = "Ninja"})
        os.cp("src/dynarmic/**.inc", package:installdir("include"), {rootdir = "src"})
        os.cp("LICENSE.txt", package:installdir("licenses") .. "/")
    end)

    on_test(function (package)
        assert(package:has_cxxincludes("dynarmic/interface/A32/a32.h", {configs = {languages = "c++20"}}))
    end)
