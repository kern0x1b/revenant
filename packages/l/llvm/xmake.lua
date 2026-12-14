package("llvm")
    set_kind("toolchain")
    set_homepage("https://github.com/revenant-ios/llvm-project")
    set_description("clang of the LLVM that Swift is built with, from the patched branch of revenant-ios/llvm-project: thread-local variables for an iOS whose dyld has none, through emulated TLS, atomics of any size for an iOS whose libSystem has no __atomic_* calls, and the availability version of the application; with compiler-rt's iOS builtins in its resource folder, and the LLVM and clang libraries, their headers and llvm-config")
    set_license("Apache-2.0 WITH LLVM-exception")

    add_urls("https://github.com/revenant-ios/llvm-project/releases/download/llvm-swift-6.4.0-RELEASE-c990299-macos-arm64/llvm-swift-6.4.0-RELEASE-c990299-macos-arm64.tar.xz")
    add_versions("21.1.6", "451de3095d9e19ac3c8fc19a15e54a91b2fd1823c805278dabf5f059660d1b64")

    on_install("@macosx|arm64", function (package)
        os.vcp("*", package:installdir())
    end)

    on_test(function (package)
        local major = package:version():major()
        local archive = path.join(package:installdir("lib"), "clang", tostring(major), "lib", "darwin", "libclang_rt.ios.a")
        local architectures = os.iorunv("xcrun", {"lipo", "-archs", archive}):trim()
        for _, architecture in ipairs({"armv7", "armv7s", "arm64"}) do
            assert(architectures:find(architecture, 1, true), "the iOS builtins have no " .. architecture .. " slice: " .. architectures)
        end
        assert(not os.iorunv("xcrun", {"nm", "-g", archive}):find("___emutls_get_address", 1, true),
               "the iOS builtins carry emutls, which hands every image its own copy")
        local version = os.iorunv(path.join(package:installdir("bin"), "llvm-config"), {"--version"}):trim()
        assert(version == package:version_str(), "llvm-config answers " .. version .. ", not " .. package:version_str())
        for _, file in ipairs({path.join("lib", "libLTO.dylib"), path.join("lib", "libLLVM.dylib"), path.join("lib", "libclang-cpp.dylib"),
                               path.join("include", "llvm", "Config", "llvm-config.h"), path.join("include", "clang", "Basic", "LLVM.h"),
                               path.join("bin", "llvm-libtool-darwin"), path.join("bin", "llvm-nm"), path.join("bin", "llvm-extract"),
                               path.join("bin", "llvm-split"), path.join("bin", "llvm-dis")}) do
            assert(os.isfile(path.join(package:installdir(), file)), "the llvm install has no " .. file)
        end
        local probe = os.tmpfile() .. ".c"
        local clang = path.join(package:installdir("bin"), "clang")
        io.writefile(probe, "_Thread_local int probe;\n")
        os.vrunv(clang, {"-target", "armv7-apple-ios6.0", "-femulated-tls", "-fsyntax-only", probe})
        io.writefile(probe, "struct wide { int a, b, c; };\n_Atomic(struct wide) probe;\nstruct wide read(void) { return probe; }\n")
        os.vrunv(clang, {"-target", "armv7-apple-ios6.0", "-fsyntax-only", probe})
        io.writefile(probe, "__attribute__((availability(ios,introduced=15.0))) void later(void);\nvoid use(void) { later(); }\n")
        os.vrunv(clang, {"-target", "armv7-apple-ios6.0", "-Werror=unguarded-availability", "-mavailability-target-version=15.0", "-fsyntax-only", probe})
        os.tryrm(probe)
    end)
