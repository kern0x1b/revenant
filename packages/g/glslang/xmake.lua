package("glslang")
    set_kind("library")
    set_homepage("https://github.com/KhronosGroup/glslang")
    set_description("glslang at b5782e52 (the 1.4.335+0 release of the xmake-repo recipe, glslang 16.1.0 by its own numbering) as static libraries for armv7 iOS 6: the GLSL front end the shader translator compiles ES 3.00 with, patched for the iOS 6 toolchain and the pool allocator")
    set_license("BSD-3-Clause")
    if is_mode("debug") then
        add_configs("debug", {description = "Build in the Debug configuration, which the debug mode of the project asks for.", default = true, readonly = true})
    end
    add_configs("default_resource_limits", {description = "Build with default resource limits.", default = false, type = "boolean"})
    add_configs("hlsl", {description = "Enable HLSL support.", default = true, type = "boolean"})
    set_policy("package.strict_compatibility", true)

    add_urls("https://github.com/revenant-ios/glslang/archive/ae8d9d088d59910acd532757b53f9e98c7b28a3e.tar.gz")
    add_versions("1.4.335+0", "b5f34c85f537f5d4d5ed51f3ea8f2fb8e510769264ac03222ac87b2990cb4e59")

    local digests = {"xmake.lua=" .. hash.sha256(path.join(os.scriptdir(), "xmake.lua"))}

    add_configs("recipe", {description = "The digest of this recipe and the patches it applies, so a changed recipe is a different package.", default = hash.strhash128(table.concat(digests, ";")), type = "string", readonly = true})

    add_links("glslang", "MachineIndependent", "GenericCodeGen", "OSDependent", "glslang-default-resource-limits")

    on_load("iphoneos", function (package)
        package:add("defines", "DISABLE_THREAD_SUPPORT")
    end)

    on_install("iphoneos", function (package)
        local cmake = import("revenant.apple.cmake", {anonymous = true})
        local configs = {"-DCMAKE_POLICY_VERSION_MINIMUM=3.5", "-DBUILD_EXTERNAL=OFF", "-DENABLE_HLSL=OFF", "-DENABLE_OPT=OFF",
                         "-DENABLE_PCH=OFF", "-DENABLE_SPIRV=ON", "-DENABLE_GLSLANG_BINARIES=OFF", "-DGLSLANG_TESTS=OFF",
                         "-DENABLE_CTEST=OFF", "-DGLSLANG_ENABLE_INSTALL=ON"}
        cmake.install(package, configs, {cflags = {"-DDISABLE_THREAD_SUPPORT"}, cxxflags = {"-DDISABLE_THREAD_SUPPORT"},
                                         licenses = "LICENSE.txt", prune = {"lib/cmake", "lib/pkgconfig", "share", "bin"}})
    end)

    on_install("macosx", function (package)
        local configs = {"-DCMAKE_POLICY_VERSION_MINIMUM=3.5", "-DBUILD_EXTERNAL=OFF", "-DENABLE_HLSL=OFF", "-DENABLE_OPT=OFF",
                         "-DENABLE_PCH=OFF", "-DENABLE_SPIRV=ON", "-DENABLE_GLSLANG_BINARIES=OFF", "-DGLSLANG_TESTS=OFF",
                         "-DENABLE_CTEST=OFF", "-DGLSLANG_ENABLE_INSTALL=ON"}
        import("package.tools.cmake").install(package, configs, {licenses = "LICENSE.txt", prune = {"lib/cmake", "lib/pkgconfig", "share", "bin"}})
    end)
