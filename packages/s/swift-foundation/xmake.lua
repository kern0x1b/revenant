package("swift-foundation")
    set_homepage("https://github.com/swiftlang/swift-foundation")
    set_description("swift-foundation at 1009676, the patched 6.4.0 release in revenant-ios: FoundationEssentials and FoundationInternationalization built for armv7 iOS 6 from the sources as the release's CMake ships them, with -module-abi-name Foundation, the iOS 26.2 availability mode and the Foundation macro plugin built for the host. Apache-2.0 upstream")
    set_license("Apache-2.0")
    set_policy("package.strict_compatibility", true)

    add_urls("https://github.com/revenant-ios/swift-foundation/archive/1009676c5edfb6bfe88eeea3db8cea901558a4f7.tar.gz")
    add_versions("6.4.0-patched", "ba4c77e5b559142452fd2092f18b5f034753a2f2f330c4640ed47fdd5043e1f8")
    add_deps("cmake", "ninja", {kind = "binary"})

    on_load("iphoneos", function (package)
        package:add("deps", "revenant@swift-runtime", {alias = "swift-runtime"})
        package:add("deps", "revenant@swift-collections", {alias = "swift-collections"})
        package:add("deps", "revenant@swift-foundation-icu", {alias = "swift-foundation-icu"})
        package:add("deps", "revenant@swift-syntax", {alias = "swift-syntax", host = true, private = true})
    end)

    on_install("macosx", function (package)
        raise("%s is the Foundation of iOS: configure the project for iOS before requiring it: xmake f -P . -p iphoneos -a armv7 --component=Swift", package:name())
    end)

    on_install("iphoneos", function (package)
        local cmake = import("lib.detect.find_tool")("cmake")
        local ninja = import("lib.detect.find_tool")("ninja")
        local swift = import("@addon.toolchain.revenant.apple.swift", {anonymous = true})
        local cmake_file = import("@addon.toolchain.revenant.apple.cmake", {anonymous = true})
        local toolchain = assert(package:toolchains(), "swift-foundation is built with the apple-ios toolchain")[1]
        toolchain:load()
        local runtime = assert(package:dep("swift-runtime"), "swift-foundation is compiled against revenant@swift-runtime")
        local swiftc = assert(table.wrap((runtime:envs() or {}).SWIFT_EXEC)[1], "swift-runtime names no compiler; reinstall it")
        local source = path.absolute(".")
        local collections = path.join(package:dep("swift-collections"):installdir("src"))
        local icu = path.join(package:dep("swift-foundation-icu"):installdir("src"))
        local syntax = path.join(package:dep("swift-syntax"):installdir("build"), "cmake", "modules")
        local sdk_host = os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
        local swiftc_host = os.iorunv("xcrun", {"--find", "swiftc"}):trim()

        local macros = path.absolute("build_revenant-macros")
        os.vrunv(cmake.program, {"-G", "Ninja", "-S", source, "-B", macros,
                                 "-DCMAKE_MAKE_PROGRAM=" .. ninja.program,
                                 "-DCMAKE_BUILD_TYPE=Release", "-DCMAKE_OSX_SYSROOT=" .. sdk_host,
                                 "-DCMAKE_Swift_COMPILER=" .. swiftc_host,
                                 "-DSwiftSyntax_DIR=" .. syntax,
                                 "-D_SwiftFoundationICU_SourceDIR=" .. icu,
                                 "-D_SwiftCollections_SourceDIR=" .. collections})
        os.vrunv(cmake.program, {"--build", macros, "--target", "FoundationMacros"})
        local plugins = path.join(macros, "lib")

        local minimum = toolchain:config("deployment")
        local triple = package:arch() .. "-apple-ios" .. minimum
        local sdk = toolchain:config("sdkdir")
        local resources = path.join(runtime:installdir(), "lib", "swift")
        local flags = table.join({"-target", triple, "-sdk", sdk},
                                 swift.toolchain_flags({architecture = package:arch(), deployment = minimum, resources = resources,
                                                        availability = toolchain:config("availability")}))
        local device = path.absolute("build_revenant-iphoneos")
        local toolchain_file = cmake_file.toolchain_file(package, {builddir = device, swift = {compiler = swiftc, flags = flags}})
        os.vrunv(cmake.program, {"-G", "Ninja", "-S", source, "-B", device,
                                 "-DCMAKE_MAKE_PROGRAM=" .. ninja.program,
                                 "-DCMAKE_TOOLCHAIN_FILE=" .. toolchain_file,
                                 "-DCMAKE_BUILD_TYPE=Release", "-DCMAKE_INSTALL_PREFIX=" .. package:installdir(),
                                 "-DCMAKE_INSTALL_LIBDIR=lib", "-DBUILD_SHARED_LIBS=ON", "-DCMAKE_MACOSX_BUNDLE=OFF",
                                 "-DSwiftFoundation_MACRO=" .. plugins,
                                 "-D_SwiftFoundationICU_SourceDIR=" .. icu,
                                 "-D_SwiftCollections_SourceDIR=" .. collections})
        os.vrunv(cmake.program, {"--build", device})
        os.vrunv(cmake.program, {"--install", device})
        print("%s: %s installed in %s", package:name(), package:version_str(), package:installdir())
    end)
