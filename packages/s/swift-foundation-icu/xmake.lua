package("swift-foundation-icu")
    set_homepage("https://github.com/swiftlang/swift-foundation-icu")
    set_description("swift-foundation-icu at f986d07, the release/6.4.x head at the 6.4.0 tag: the ICU that swift-foundation links statically, with its packaged data, as the release commit ships it; a host build of it with upstream's CMake")
    set_license("Apache-2.0")
    set_policy("package.strict_compatibility", true)

    add_urls("https://github.com/swiftlang/swift-foundation-icu/archive/f986d0728da0766cf81f371521b909d4a11681d2.tar.gz")
    add_versions("6.4.0", "9dc11d882a2abedc4ee6512de95ef7082ac508064f50cce154d52b7833d62dd0")
    add_deps("cmake", "ninja", {kind = "binary"})

    on_install("macosx", function (package)
        local cmake = import("lib.detect.find_tool")("cmake")
        local ninja = import("lib.detect.find_tool")("ninja")
        local sdk = os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
        local build = path.absolute("build_revenant-host")
        os.vrunv(cmake.program, {"-G", "Ninja", "-S", path.absolute("."), "-B", build,
                                 "-DCMAKE_MAKE_PROGRAM=" .. ninja.program,
                                 "-DCMAKE_BUILD_TYPE=Release", "-DCMAKE_OSX_SYSROOT=" .. sdk,
                                 "-DCMAKE_INSTALL_PREFIX=" .. package:installdir(),
                                 "-DBUILD_SHARED_LIBS=OFF"})
        os.vrunv(cmake.program, {"--build", build})
        os.vrunv(cmake.program, {"--install", build})
    end)

    on_install("iphoneos", function (package)
        os.cp(path.join(os.curdir(), "*"), package:installdir("src"))
        print("%s: %s sources are in %s; the swift-foundation device build compiles them", package:name(), package:version_str(), package:installdir("src"))
    end)
