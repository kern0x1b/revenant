package("swift")
    includes(path.join(os.scriptdir(), "port", "digest.lua"))
    add_configs("sources", {description = "The digest of this recipe, its patches and its port folder, so a changed patch or file is a different package.", default = swift_sources_digest, type = "string", readonly = true})
    set_kind("toolchain")
    set_homepage("https://www.swift.org")
    set_description("The Swift compiler of a release, built from its sources with the changes an iOS older than the compiler's own minimum needs: the frontend takes a Swift runtime the program carries, and the driver stops refusing those releases")
    set_license("Apache-2.0 WITH Swift-exception")

    add_urls("https://github.com/swiftlang/swift/archive/b8189d766d86ad7fc8106787d6ce9e402f38dd72.tar.gz")
    add_versions("6.4.0", "e8c3a9053c10906b492ceeb175e1e6c2d0693a0863a6fafee638b182ae97d3ee")

    -- the rest of the release, each at its tag swift-6.4.0-RELEASE, but for
    -- swift-argument-parser (1.6.2) and swift-toolchain-sqlite (1.0.7); the name
    -- of a resource is the folder the build looks for beside swift
    local siblings = {"llvm-project", "cmark", "swift-syntax", "swift-experimental-string-processing", "swift-driver",
                      "llbuild", "swift-tools-support-core", "swift-argument-parser", "swift-toolchain-sqlite"}
    add_resources("6.4.0", "llvm-project", "https://github.com/swiftlang/llvm-project/archive/903b9faaae5c43ecc9b7e33f8db9c94c7429374a.tar.gz",
                  "b18a9af1b0a41d38b309d76b5e2fab5bc1b60a06aed95063c9256c5d6815ddf8")
    add_resources("6.4.0", "cmark", "https://github.com/swiftlang/swift-cmark/archive/924936d0427cb25a61169739a7660230bffa6ea6.tar.gz",
                  "1c51659bd47c34df1c8976f893adc43ba039a98f6eac4fa95d53d1e08ba6072a")
    add_resources("6.4.0", "swift-syntax", "https://github.com/swiftlang/swift-syntax/archive/050f1a346fbbac0ca2cfb15a95274f7bd1cf0ccf.tar.gz",
                  "2112986ef9432364bc75f400e501138eadb3719cb43d15fb861c67d8286f0ad6")
    add_resources("6.4.0", "swift-experimental-string-processing",
                  "https://github.com/swiftlang/swift-experimental-string-processing/archive/bf9cd9a0cfb0481f0825509aeb81ff3135bac250.tar.gz",
                  "5579ce5ca464037f2d3247ea52228693ea853892b18f3157402afe904270a7fe")
    add_resources("6.4.0", "swift-driver", "https://github.com/swiftlang/swift-driver/archive/174567a5681a9a949bcd52f821deb8fa65105434.tar.gz",
                  "39d857fb336ea6d36e55c1a6cb715dfdafa432f8745bc8ef44a05b65bf10d904")
    add_resources("6.4.0", "llbuild", "https://github.com/swiftlang/swift-llbuild/archive/ab6421207b9e4971c94e97c5832a3d8a4cae9092.tar.gz",
                  "5e6fffe629dc64dfb68598ee4fe900d09fdf0a0276e2c474b1c344ce30a0fb30")
    add_resources("6.4.0", "swift-tools-support-core",
                  "https://github.com/swiftlang/swift-tools-support-core/archive/d45c8b38d2824498b7863d3d5f0227937a53c177.tar.gz",
                  "cb6225bf51ec40d1a1db6d45714c8e8c2979169d1c4939526e2afbf969925a3d")
    add_resources("6.4.0", "swift-argument-parser",
                  "https://github.com/apple/swift-argument-parser/archive/cdd0ef3755280949551dc26dee5de9ddeda89f54.tar.gz",
                  "9fd79cf85750d846b94290bee96fc47154a13c17b0deacc96ad590d685c572ea")
    add_resources("6.4.0", "swift-toolchain-sqlite",
                  "https://github.com/swiftlang/swift-toolchain-sqlite/archive/b45b80b943e88db3cb8ddea798fa3fa9912375ff.tar.gz",
                  "fcc0424385cd5f2a95263acca353590a85490f5a68d0a16a783bc52a57820998")

    add_deps("revenant@swift-bootstrap 6.4.0", {host = true, private = true, system = false})
    add_deps("cmake", "ninja", {kind = "binary", host = true})

    local host_deployment = "13.0"

    local digests = {"xmake.lua=" .. hash.sha256(path.join(os.scriptdir(), "xmake.lua"))}
    for _, patch in ipairs(os.files(path.join(os.scriptdir(), "patches", "*.patch"))) do
        table.insert(digests, path.filename(patch) .. "=" .. hash.sha256(patch))
    end
    table.sort(digests)
    add_configs("recipe", {description = "The digest of this recipe and the changes it makes to the compiler's sources, so a changed flag or patch is a different compiler.", default = hash.strhash128(table.concat(digests, ";")), type = "string", readonly = true})

    on_source(function (package)
        import("package_recipes", {anonymous = true}).own_cache(package)
    end)

    on_install("@macosx", function (package)
        -- The release's builds look for each other as sibling folders, so the
        -- unpacked swift moves into a tree of this build beside the others;
        -- xmake removes the tree when the install succeeds
        local recipes = import("package_recipes", {anonymous = true})
        local unpacked = os.curdir()
        local tree = path.join(path.directory(unpacked), "tree_" .. package:buildhash())
        os.tryrm(tree)
        os.mkdir(tree)
        os.cd(path.directory(unpacked))
        os.mv(unpacked, path.join(tree, "swift"))
        package:data_set("cleanable_sourcedir", tree)
        os.cd(tree)
        for _, name in ipairs(siblings) do
            recipes.place_resource(package, name, path.join(tree, name))
        end
        local swift = import("apple.swift", {anonymous = true})
        local bootstrap = assert(package:dep("swift-bootstrap"), "revenant@swift is built with the swift.org toolchain of the same release")
        local build = path.absolute("build")
        local prefix = package:installdir()
        local parallel = import("parallel", {anonymous = true})
        local compile_jobs = 8

        for _, patch in ipairs({{"swift", "a-runtime-the-program-brings-with-it.patch"},
                                {"swift", "application-availability-floor.patch"},
                                {"swift", "cxx-minus-keeps-the-difference-type.patch"},
                                {"swift-driver", "no-minimum-ios-for-a-bundled-runtime.patch"},
                                {"llvm-project", "clang-emulated-tls-without-dyld.patch", "-p2"}}) do
            os.vrunv("git", table.join({"-C", patch[1], "apply"}, patch[3] and {patch[3]} or {},
                     {path.join(package:scriptdir(), "patches", patch[2])}))
        end

        local sdk = os.iorunv("xcrun", {"--sdk", "macosx", "--show-sdk-path"}):trim()
        local common = {"-G", "Ninja", "-DCMAKE_BUILD_TYPE=Release", "-DCMAKE_C_COMPILER=/usr/bin/clang",
                        "-DCMAKE_CXX_COMPILER=/usr/bin/clang++", "-DCMAKE_OSX_SYSROOT=" .. sdk,
                        "-DCMAKE_OSX_ARCHITECTURES=" .. os.arch(), "-DCMAKE_OSX_DEPLOYMENT_TARGET=" .. host_deployment}

        os.vrunv("cmake", table.join({"-S", "cmark", "-B", path.join(build, "cmark")}, common,
                                     {"-DCMARK_THREADING=ON", "-DBUILD_TESTING=OFF"}))
        os.vrunv("ninja", table.join({"-C", path.join(build, "cmark")}, parallel.ninja(compile_jobs)))

        os.vrunv("cmake", table.join({"-S", path.join("llvm-project", "llvm"), "-B", path.join(build, "llvm")}, common, {
            "-DLLVM_ENABLE_ASSERTIONS=OFF", "-DLLVM_TARGETS_TO_BUILD=AArch64;ARM", "-DLLVM_ENABLE_PROJECTS=clang",
            "-DLLVM_ENABLE_RUNTIMES=", "-DLLVM_TOOL_SWIFT_BUILD=FALSE", "-DLLVM_ENABLE_PER_TARGET_RUNTIME_DIR=OFF",
            "-DLLVM_BUILD_TOOLS=OFF", "-DCLANG_BUILD_TOOLS=ON", "-DLLVM_INCLUDE_TESTS=OFF", "-DCLANG_INCLUDE_TESTS=OFF",
            "-DLLVM_INCLUDE_BENCHMARKS=OFF", "-DLLVM_INCLUDE_EXAMPLES=OFF", "-DLLVM_INCLUDE_DOCS=OFF", "-DCLANG_INCLUDE_DOCS=OFF",
            "-DLLVM_ENABLE_ZLIB=ON", "-DLLVM_ENABLE_ZSTD=OFF", "-DLLVM_ENABLE_LIBXML2=OFF", "-DLLVM_ENABLE_LIBEDIT=OFF",
            "-DLLVM_ENABLE_LIBPFM=OFF", "-DLLVM_ENABLE_Z3_SOLVER=OFF", "-DLLVM_ENABLE_CURL=OFF", "-DLLVM_ENABLE_HTTPLIB=OFF",
            "-DLLVM_PARALLEL_COMPILE_JOBS=" .. compile_jobs, "-DLLVM_PARALLEL_LINK_JOBS=" .. parallel.link_jobs(), "-DCLANG_VENDOR=Apple",
            "-DCLANG_VENDOR_UTI=com.apple.compilers.llvm.clang", "-DPACKAGE_VERSION=21.0.0"}))
        os.vrunv("ninja", table.join({"-C", path.join(build, "llvm")}, parallel.ninja(compile_jobs)))

        os.vrunv("cmake", table.join({"-S", "swift", "-B", path.join(build, "swift")}, common, {
            "-DCMAKE_Swift_COMPILER=" .. path.join(bootstrap:installdir("bin"), "swiftc"),
            "-DCMAKE_INSTALL_PREFIX=" .. prefix,
            "-DLLVM_DIR=" .. path.join(build, "llvm", "lib", "cmake", "llvm"),
            "-DClang_DIR=" .. path.join(build, "llvm", "lib", "cmake", "clang"),
            "-DSWIFT_PATH_TO_CMARK_SOURCE=" .. path.absolute("cmark"),
            "-DSWIFT_PATH_TO_CMARK_BUILD=" .. path.join(build, "cmark"),
            "-DSWIFT_PATH_TO_SWIFT_SYNTAX_SOURCE=" .. path.absolute("swift-syntax"),
            "-DSWIFT_PATH_TO_STRING_PROCESSING_SOURCE=" .. path.absolute("swift-experimental-string-processing"),
            "-DSWIFT_BUILD_SWIFT_SYNTAX=ON", "-DSWIFT_ENABLE_SWIFT_IN_SWIFT=ON", "-DBOOTSTRAPPING_MODE=HOSTTOOLS",
            "-DLLVM_ENABLE_ASSERTIONS=OFF", "-DSWIFT_STDLIB_ASSERTIONS=OFF",
            "-DSWIFT_HOST_VARIANT=macosx", "-DSWIFT_HOST_VARIANT_SDK=OSX", "-DSWIFT_HOST_VARIANT_ARCH=" .. os.arch(),
            "-DSWIFT_HOST_TRIPLE=" .. os.arch() .. "-apple-macosx" .. host_deployment,
            "-DSWIFT_DARWIN_DEPLOYMENT_VERSION_OSX=" .. host_deployment, "-DSWIFT_SDKS=OSX", "-DSWIFT_PRIMARY_VARIANT_SDK=OSX",
            "-DSWIFT_PRIMARY_VARIANT_ARCH=" .. os.arch(), "-DSWIFT_DARWIN_SUPPORTED_ARCHS=" .. os.arch(),
            "-DSWIFT_INCLUDE_TOOLS=ON", "-DSWIFT_BUILD_DYNAMIC_STDLIB=OFF", "-DSWIFT_BUILD_STATIC_STDLIB=OFF",
            "-DSWIFT_BUILD_DYNAMIC_SDK_OVERLAY=OFF", "-DSWIFT_BUILD_STATIC_SDK_OVERLAY=OFF",
            "-DSWIFT_BUILD_STDLIB_EXTRA_TOOLCHAIN_CONTENT=OFF", "-DSWIFT_BUILD_STDLIB_CXX_MODULE=OFF",
            "-DSWIFT_BUILD_REMOTE_MIRROR=OFF", "-DSWIFT_BUILD_LIBEXEC=OFF", "-DSWIFT_BUILD_SOURCEKIT=OFF",
            "-DSWIFT_ENABLE_SOURCEKIT_TESTS=OFF", "-DSWIFT_INCLUDE_TESTS=OFF", "-DSWIFT_INCLUDE_TEST_BINARIES=OFF",
            "-DSWIFT_INCLUDE_DOCS=OFF", "-DSWIFT_BUILD_PERF_TESTSUITE=OFF", "-DSWIFT_BUILD_REGEX_PARSER_IN_COMPILER=ON",
            "-DSWIFT_ENABLE_EXPERIMENTAL_STRING_PROCESSING=ON", "-DSWIFT_STDLIB_INSTALL_PARENT_MODULE_FOR_SHIMS=ON",
            "-DSWIFT_ENABLE_EXPERIMENTAL_DISTRIBUTED=ON", "-DSWIFT_ENABLE_EXPERIMENTAL_PARSER_VALIDATION=ON",
            "-DSWIFT_VENDOR=Apple", "-DSWIFT_VERSION=" .. package:version():major() .. "." .. package:version():minor(),
            "-DSWIFT_PARALLEL_LINK_JOBS=" .. parallel.link_jobs(),
            "-DSWIFT_INSTALL_COMPONENTS=compiler;compiler-swift-syntax-lib;swift-syntax-lib;clang-resource-dir-symlink;clang-builtin-headers-in-clang-resource-dir;stdlib"}))
        os.vrunv("ninja", table.join({"-C", path.join(build, "swift")}, parallel.ninja(compile_jobs), {"compiler", "compiler-swift-syntax-lib",
                           "swift-syntax-lib", "stdlib", "copy_shim_headers", "SwiftMacros", "ObservationMacros",
                           "clang-resource-dir-symlink", "clang-builtin-headers-in-clang-resource-dir"}))
        for _, component in ipairs({"compiler", "compiler-swift-syntax-lib", "swift-syntax-lib", "clang-resource-dir-symlink",
                                    "clang-builtin-headers-in-clang-resource-dir", "stdlib"}) do
            os.vrunv("cmake", {"--install", path.join(build, "swift"), "--component", component})
        end

        os.tryrm(path.join("swift-driver", "Package.resolved"))
        os.vrunv(path.join(bootstrap:installdir("bin"), "swift-build"), {"-c", "release", "--product", "swift-driver",
                 "--package-path", path.absolute("swift-driver"), "--scratch-path", path.join(build, "driver")},
                 {envs = {SWIFTCI_USE_LOCAL_DEPS = "1"}})
        os.vcp(path.join(build, "driver", "release", "swift-driver"), path.join(package:installdir("bin"), "swift-driver"))
        os.tryrm(path.join(package:installdir("bin"), "swiftc"))
        os.ln("swift-driver", path.join(package:installdir("bin"), "swiftc"))
        os.tryrm(path.join(package:installdir("bin"), "swift"))
        os.ln("swift-driver", path.join(package:installdir("bin"), "swift"))

        local source = path.join(package:installdir("share"), "swift-source")
        local copied = {}
        for _, kept in ipairs(table.join(swift.runtime_source_paths(), swift.source_paths())) do
            local inside = kept:gsub("^/", ""):gsub("/$", "")
            local covered = false
            for _, before in ipairs(copied) do
                covered = covered or inside == before or inside:startswith(before .. "/")
            end
            if not covered then
                local from = path.join("swift", inside)
                if not os.exists(from) then
                    raise("the Swift %s sources have no %s", package:version_str(), inside)
                end
                os.mkdir(path.directory(path.join(source, inside)))
                os.vcp(from, path.join(source, inside), {symlink = true})
                table.insert(copied, inside)
            end
        end
        os.vcp(path.join("swift", "LICENSE.txt"), path.join(source, "LICENSE.txt"))

        local regex = path.join(package:installdir("share"), "swift-experimental-string-processing")
        os.mkdir(regex)
        os.vcp(path.join("swift-experimental-string-processing", "Sources"), path.join(regex, "Sources"), {symlink = true})
        os.vcp(path.join("swift-experimental-string-processing", "LICENSE.txt"), path.join(regex, "LICENSE.txt"))
        os.vcp(path.join("swift", "LICENSE.txt"), package:installdir("licenses") .. "/")
    end)

    on_test(function (package)
        local version = os.iorunv(path.join(package:installdir("bin"), "swiftc"), {"--version"})
        local release = "swift-" .. package:version():major() .. "." .. package:version():minor() .. "-RELEASE"
        assert(version:find(release, 1, true), "swiftc of the swift package reports " .. version)
        assert(os.isfile(path.join(package:installdir("share", "swift-source", "stdlib", "public", "core"), "CMakeLists.txt")))
        assert(os.isdir(path.join(package:installdir("share", "swift-experimental-string-processing", "Sources"), "_RegexParser")),
               "the regular expression sources are not beside the release's, and a runtime built from these would have no Regex")

        local folder = os.tmpfile() .. ".dir"
        os.mkdir(folder)
        io.writefile(path.join(folder, "generic.swift"),
                     "public struct Int { public var _value: Builtin.Word }\npublic struct Held<let count: Int> { public var value: Int }\n")
        local argv = {"-frontend", "-typecheck", "-parse-stdlib", "-module-name", "Swift", "-target", "armv7-apple-ios6.0",
                      path.join(folder, "generic.swift")}
        local frontend = path.join(package:installdir("bin"), "swift-frontend")
        local refused = try { function () os.vrunv(frontend, argv); return true end }
        assert(not refused, "the frontend must refuse a feature of this Swift release at iOS 6.0 without -bundled-swift-runtime")
        os.vrunv(frontend, table.join(argv, {"-bundled-swift-runtime"}))
        os.tryrm(folder)

        local floor = os.tmpfile() .. ".dir"
        local system = path.join(floor, "system")
        local application = path.join(floor, "application")
        os.mkdir(system)
        os.mkdir(application)
        io.writefile(path.join(system, "Sdk.swift"), "@available(iOS 10, *)\npublic func sdkApi() {}\n")
        io.writefile(path.join(application, "Display.swift"),
                     "@available(iOS 13, *)\npublic func displayApi() {}\n@available(iOS 16, *)\npublic func newerApi() {}\n")
        io.writefile(path.join(floor, "local.swift"),
                     "import Display\n@available(iOS 13, *)\nfunc localApi() {}\nfunc use() { displayApi(); localApi() }\n")
        io.writefile(path.join(floor, "sdk.swift"), "import Sdk\nfunc use() { sdkApi() }\n")
        io.writefile(path.join(floor, "newer.swift"), "import Display\nfunc use() { newerApi() }\n")
        io.writefile(path.join(floor, "plain.swift"), "import Display\nfunc use() { displayApi() }\n")
        local transcript = path.join(floor, "transcript.txt")
        local function run(argv)
            local status = os.execv(frontend, table.join({"-frontend", "-parse-stdlib", "-target", "armv7-apple-ios6.0"}, argv),
                                    {stdout = transcript, stderr = transcript, try = true})
            return status == 0, io.readfile(transcript)
        end
        local emitted, text = run({"-emit-module", "-module-name", "Sdk", "-emit-module-path", path.join(system, "Sdk.swiftmodule"),
                                   path.join(system, "Sdk.swift")})
        assert(emitted, "the system module Sdk did not emit: " .. text)
        emitted, text = run({"-emit-module", "-module-name", "Display", "-emit-module-path", path.join(application, "Display.swiftmodule"),
                             path.join(application, "Display.swift")})
        assert(emitted, "the application module Display did not emit: " .. text)
        local function client(source, extra)
            return run(table.join({"-typecheck", "-module-name", "Client", "-I", application, "-Isystem", system}, extra,
                                  {path.join(floor, source)}))
        end
        local floored = {"-application-availability-floor", "15"}
        local ok
        ok, text = client("local.swift", floored)
        assert(ok, "a reference to a declaration of a non-system module at iOS 13 must typecheck at iOS 6.0 with floor 15: " .. text)
        ok, text = client("sdk.swift", floored)
        assert(not ok and text:find("only available in iOS 10", 1, true),
               "the floor must not relax a system declaration: an SDK API at iOS 10 must still be refused at iOS 6.0: " .. text)
        ok, text = client("newer.swift", floored)
        assert(not ok and text:find("only available in iOS 16", 1, true),
               "the floor is a floor: a declaration at iOS 16 must still be refused with floor 15: " .. text)
        ok, text = client("plain.swift", {})
        assert(not ok and text:find("only available in iOS 13", 1, true),
               "without the floor a declaration at iOS 13 must still be refused at iOS 6.0: " .. text)
        os.tryrm(floor)
    end)
