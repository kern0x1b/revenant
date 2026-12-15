package("swift-collections")
    set_homepage("https://github.com/apple/swift-collections")
    set_description("swift-collections 1.1.6, Apple's collection types (Deque, OrderedSet, OrderedDictionary and the rest) as the release commit c11818f ships them: the sources the swift-foundation device build compiles, and a host build of them with upstream's CMake")
    set_license("Apache-2.0")
    set_policy("package.strict_compatibility", true)

    add_urls("https://github.com/apple/swift-collections/archive/c11818f3cae0780656baa430b49e7f163f08dffd.tar.gz")
    add_versions("1.1.6", "f65db8d7887de9f23c8e5efe55ccf8c5459134135a93a642aeab40544428619d")
    add_deps("cmake", "ninja", {kind = "binary"})

    on_install("macosx", function (package)
        local cmake = import("lib.detect.find_tool")("cmake")
        local ninja = import("lib.detect.find_tool")("ninja")
        local sdk = os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
        local swiftc = os.iorunv("xcrun", {"--find", "swiftc"}):trim()
        local build = path.absolute("build_revenant-host")
        os.vrunv(cmake.program, {"-G", "Ninja", "-S", path.absolute("."), "-B", build,
                                 "-DCMAKE_MAKE_PROGRAM=" .. ninja.program,
                                 "-DCMAKE_BUILD_TYPE=Release", "-DCMAKE_OSX_SYSROOT=" .. sdk,
                                 "-DCMAKE_Swift_COMPILER=" .. swiftc,
                                 "-DCMAKE_INSTALL_PREFIX=" .. package:installdir(),
                                 "-DCOLLECTIONS_SINGLE_MODULE=YES", "-DCOLLECTIONS_FOUNDATION_TOOLCHAIN_MODULE=YES"})
        os.vrunv(cmake.program, {"--build", build})
        os.vrunv(cmake.program, {"--install", build})
        os.cp(path.join(path.absolute("."), "LICENSE.txt"), package:installdir("share"))
    end)

    on_install("iphoneos", function (package)
        os.cp(path.join(os.curdir(), "*"), package:installdir("src"))
        print("%s: %s sources are in %s; the swift-foundation device build compiles them", package:name(), package:version_str(), package:installdir("src"))
    end)
