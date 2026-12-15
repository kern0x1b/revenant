package("swift-syntax")
    set_homepage("https://github.com/swiftlang/swift-syntax")
    set_description("swift-syntax at 050f1a3, the release/6.4.x head at the 6.4.0 tag: the SwiftSyntax modules the Foundation macro plugin is built against, built for the host with upstream's CMake, whose SwiftSyntaxConfig.cmake the build tree holds")
    set_license("Apache-2.0")
    set_policy("package.strict_compatibility", true)

    add_urls("https://github.com/swiftlang/swift-syntax/archive/050f1a346fbbac0ca2cfb15a95274f7bd1cf0ccf.tar.gz")
    add_versions("6.4.0", "2112986ef9432364bc75f400e501138eadb3719cb43d15fb861c67d8286f0ad6")
    add_deps("cmake", "ninja", {kind = "binary"})

    on_install("macosx", function (package)
        local cmake = import("lib.detect.find_tool")("cmake")
        local ninja = import("lib.detect.find_tool")("ninja")
        local sdk = os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
        local swiftc = os.iorunv("xcrun", {"--find", "swiftc"}):trim()
        local build = package:installdir("build")
        os.mkdir(build)
        os.vrunv(cmake.program, {"-G", "Ninja", "-S", path.absolute("."), "-B", build,
                                 "-DCMAKE_MAKE_PROGRAM=" .. ninja.program,
                                 "-DCMAKE_BUILD_TYPE=Release", "-DCMAKE_OSX_SYSROOT=" .. sdk,
                                 "-DCMAKE_Swift_COMPILER=" .. swiftc})
        os.vrunv(cmake.program, {"--build", build})
        os.cp(path.join(path.absolute("."), "LICENSE.txt"), package:installdir("share"))
        print("%s: %s is built in %s; its CMake config is in %s", package:name(), package:version_str(), build, path.join(build, "cmake", "modules"))
    end)
