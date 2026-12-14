package("tesseract")
    set_kind("library")
    set_homepage("https://github.com/tesseract-ocr/tesseract")
    set_description("Tesseract 5.5.3, the LSTM text recognizer behind Vision's VNRecognizeTextRequest: the static library without training tools, graphics or the legacy engine")
    set_license("Apache-2.0")
    if is_mode("debug") then
        add_configs("debug", {description = "Build in the Debug configuration, which the debug mode of the project asks for.", default = true, readonly = true})
    end
    set_policy("package.strict_compatibility", true)

    add_urls("https://github.com/revenant-ios/tesseract/archive/1c3c2b91e1d33300eef055216beb436e7790e1b6.tar.gz")
    add_versions("5.5.3", "db18500cd3719f42bc7f3f2076e5b0496e7f0df5e84f271d0acf517806df44f2")
    add_deps("cmake", "ninja", {kind = "binary"})
    add_links("tesseract")

    local digests = {"xmake.lua=" .. hash.sha256(path.join(os.scriptdir(), "xmake.lua"))}
    add_configs("recipe", {description = "The digest of this recipe, so a changed recipe is a different build.",
                           default = hash.strhash128(table.concat(digests, ";")), type = "string", readonly = true})

    local configs = {
        "-DBUILD_SHARED_LIBS=OFF",
        "-DBUILD_TESTS=OFF",
        "-DBUILD_TRAINING_TOOLS=OFF",
        "-DDISABLED_LEGACY_ENGINE=ON",
        "-DDISABLE_ARCHIVE=ON",
        "-DDISABLE_CURL=ON",
        "-DDISABLE_TIFF=ON",
        "-DENABLE_LTO=OFF",
        "-DENABLE_NATIVE=OFF",
        "-DGRAPHICS_DISABLED=ON",
        "-DINSTALL_CONFIGS=OFF",
        "-DLEPT_TIFF_COMPILE_SUCCESS=TRUE",
        "-DLEPT_TIFF_RESULT=1",
        "-DOPENMP_BUILD=OFF"
    }

    on_load(function (package)
        package:add("deps", "revenant@leptonica", {alias = "leptonica"})
        if package:is_plat("iphoneos") then
            package:add("deps", "revenant@libcxx", {alias = "libcxx"})
        end
    end)

    on_install("iphoneos", function (package)
        local cmake = import("revenant.apple.cmake", {anonymous = true})
        cmake.install(package, configs, {deps = {"libcxx", "leptonica"}, licenses = "LICENSE"})
    end)

    on_install("macosx", function (package)
        import("package.tools.cmake").install(package, configs, {cmake_generator = "Ninja"})
        os.cp("LICENSE", package:installdir("licenses") .. "/")
    end)

    on_test(function (package)
        assert(package:has_cfuncs("TessVersion", {includes = "tesseract/capi.h"}))
    end)
