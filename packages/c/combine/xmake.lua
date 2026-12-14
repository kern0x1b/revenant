package("combine")
    set_homepage("https://github.com/kern0x1b/revenant/tree/main/frameworks/Combine")
    set_description("Combine, Combine for legacy Apple platforms: OpenCombine at a commit with our patches, its core, Dispatch and Foundation sources compiled against the revenant@swift-runtime into one module named Combine, a static library with its module, so a port writes `import Combine`. The URLSession data task publisher is declared from iOS 7, and the run loop timer's tolerance is read and set behind #available")
    set_license("MIT")
    set_policy("package.strict_compatibility", true)

    add_urls("https://github.com/revenant-ios/OpenCombine/archive/213cfaee90b9e45b3f9c40cc73d5011726ca400b.tar.gz")
    add_versions("2026.10.19", "8117709846c70234a9ae9148555e890c170cf6b1322d07775701a57e08f2510c")

    local digests = {"xmake.lua=" .. hash.sha256(path.join(os.scriptdir(), "xmake.lua"))}

    add_configs("sources", {description = "Install only the patched sources, laid out as the one module (src/Combine, src/CombineHelpers) beside the upstream tests (src/Tests) and the gyb header with the module its templates import (src/utils), for a project that compiles them itself.", default = false, type = "boolean"})
    add_configs("recipe", {description = "The digest of this recipe and the patches it applies, so a changed recipe is a different package.", default = hash.strhash128(table.concat(digests, ";")), type = "string", readonly = true})

    local libraries = {"Combine", "CombineHelpers"}

    on_load("iphoneos", function (package)
        if package:config("sources") then
            return
        end
        package:add("deps", "revenant@swift-runtime", {alias = "swift-runtime"})
        package:add("deps", "revenant@libcxx", {alias = "libcxx"})
        for _, library in ipairs(libraries) do
            package:add("links", library)
        end
        package:add("frameworks", "Foundation", "CoreFoundation")
    end)

    on_install("iphoneos", function (package)
        local src = path.join(package:installdir(), "src")
        local module = path.join(src, "Combine")
        os.cp(path.join("Sources", "OpenCombine"), module)
        os.cp(path.join("Sources", "OpenCombineDispatch"), path.join(module, "Schedulers"))
        os.cp(path.join("Sources", "OpenCombineFoundation"), path.join(module, "Foundation"))
        for _, file in ipairs(os.files(path.join(module, "Foundation", "Helpers", "*.swift"))) do
            if os.isfile(path.join(module, "Helpers", path.filename(file))) then
                os.rm(file)
            end
        end
        os.cp(path.join("Sources", "COpenCombineHelpers"), path.join(src, "CombineHelpers"))
        os.cp("Tests", path.join(src, "Tests"))
        os.cp(path.join("utils", "template_header.txt"), path.join(src, "utils") .. "/")
        os.cp(path.join("utils", "gyb_opencombine_support.py"), path.join(src, "utils") .. "/")
        os.cp("LICENSE", package:installdir("licenses") .. "/")
        if package:config("sources") then
            return
        end

        local swift = import("revenant.apple.swift", {anonymous = true})
        local toolchain = assert(package:toolchains(), "Combine is built with the apple-ios toolchain")[1]
        toolchain:load()
        local runtime = assert(package:dep("swift-runtime"), "Combine is compiled against revenant@swift-runtime")
        local libcxx = assert(package:dep("libcxx"), "Combine's C++ helper is compiled against revenant@libcxx")
        local swiftc = assert(table.wrap((runtime:envs() or {}).SWIFT_EXEC)[1], "swift-runtime names no compiler; reinstall it")
        local minimum = toolchain:config("deployment")
        local triple = package:arch() .. "-apple-ios" .. minimum
        local sdk = toolchain:config("sdkdir")
        local swiftdir = path.join(package:installdir("lib"), "swift", "iphoneos")
        local helpers = path.join(src, "CombineHelpers")
        local objects = path.absolute("objects")
        os.mkdir(objects)
        os.mkdir(swiftdir)

        os.vrunv(toolchain:tool("cxx"), {"-target", triple, "-isysroot", sdk, "-nostdinc++", "-isystem",
                 path.join(libcxx:installdir("include"), "c++", "v1"), "-std=c++17", "-O2", "-include", "exception",
                 "-I", path.join(helpers, "include"), "-c", path.join(helpers, "COpenCombineHelpers.cpp"),
                 "-o", path.join(objects, "CombineHelpers.o")})
        os.vrunv(toolchain:tool("ar"), {"-rcs", path.join(package:installdir("lib"), "libCombineHelpers.a"),
                 path.join(objects, "CombineHelpers.o")})
        os.cp(path.join(helpers, "include", "*"), path.join(package:installdir("include"), "CombineHelpers") .. "/")

        local swiftmodule = path.join(swiftdir, "Combine.swiftmodule")
        os.mkdir(swiftmodule)
        local argv = table.join(swift.runtime_flags({
            architecture = package:arch(), deployment = minimum, sdk = sdk,
            resources = path.join(runtime:installdir(), "lib", "swift"),
            plugins = table.wrap((runtime:envs() or {}).SWIFT_PLUGIN_PATH)[1],
            module = "Combine", optimize = "fastest", prefix_map = src .. "=/combine"}),
            {"-I", swiftdir, "-I", path.join(helpers, "include"), "-module-link-name", "Combine", "-emit-module", "-emit-module-path",
             path.join(swiftmodule, package:arch() .. "-apple-ios.swiftmodule"), "-c"},
            os.files(path.join(module, "**.swift")), {"-o", path.join(objects, "Combine.o")})
        os.vrunv(swiftc, argv)
        os.vrunv(toolchain:tool("ar"), {"-rcs", path.join(package:installdir("lib"), "libCombine.a"), path.join(objects, "Combine.o")})

        package:setenv("REVENANT_SWIFT_MODULES", swiftdir, path.join(package:installdir("include"), "CombineHelpers"))
    end)
