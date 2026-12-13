package("swiftshader")
    includes(path.join(os.scriptdir(), "port", "digest.lua"))
    add_configs("sources", {description = "The digest of this recipe, its patches and its port folder, so a changed patch or file is a different package.", default = swiftshader_sources_digest, type = "string", readonly = true})
    set_kind("binary")
    set_homepage("https://swiftshader.googlesource.com/SwiftShader")
    set_description("A Vulkan implementation on the CPU, the ICD the emulator draws an old iOS's OpenGL ES through on a host without a usable GPU driver")
    set_license("Apache-2.0")

    local patches = {"0001-Take-SPIRV-Tools-generated-sources-from-a-directory.patch"}
    -- Google's mirror on GitHub: googlesource builds each archive anew, so its checksum does not hold.
    local commit = "1e80438d2b93ef36a7c05f8d2b81233bac0e3d16"
    add_urls("https://github.com/google/swiftshader/archive/" .. commit .. ".tar.gz")
    add_versions("2026.09.16", "1c3a1afc397c7aa4d3275790bc9b451e80b144a1db665135d5519838bacf44a8")
    for _, name in ipairs(patches) do
        local file = path.join(os.scriptdir(), "patches", name)
        add_patches("2026.09.16", file, hash.sha256(file))
    end

    add_deps("cmake", "ninja", {kind = "binary"})

    on_install("macosx|arm64", function (package)
        local generated = path.absolute("spirv-tools-generated")
        -- SPIRV-Tools names its build after the checkout's commit, and an archive has none to ask git about.
        os.setenv("FORCED_BUILD_VERSION_DESCRIPTION", commit)
        import("spirv_tools_generated", {rootdir = path.join(package:scriptdir(), "port"), anonymous = true}).main({
            headers = path.absolute(path.join("third_party", "SPIRV-Headers", "include", "spirv")),
            tools = path.absolute(path.join("third_party", "SPIRV-Tools")),
            outputdir = generated})
        import("package.tools.cmake").build(package, {"-DCMAKE_BUILD_TYPE=Release", "-DSWIFTSHADER_BUILD_TESTS=OFF",
                                                      "-DSWIFTSHADER_BUILD_BENCHMARKS=OFF", "-DSWIFTSHADER_BUILD_PVR=OFF",
                                                      "-DSWIFTSHADER_WARNINGS_AS_ERRORS=OFF",
                                                      "-DSPIRV_TOOLS_GENERATED_DIR=" .. generated},
                                            {builddir = "build", target = "vk_swiftshader", cmake_generator = "Ninja"})
        local built = os.files(path.join("build", "**", "libvk_swiftshader.dylib"))[1]
        if not built then
            raise("the SwiftShader build left no libvk_swiftshader.dylib under build/")
        end
        os.cp(built, package:installdir("lib") .. "/")
        io.writefile(path.join(package:installdir("share", "vulkan", "icd.d"), "vk_swiftshader_icd.json"),
                     '{\n  "file_format_version": "1.0.0",\n  "ICD": {\n    "library_path": "../../../lib/libvk_swiftshader.dylib",\n    "api_version": "1.0.5"\n  }\n}\n')
        os.cp("LICENSE.txt", package:installdir("licenses") .. "/")
    end)

    on_test(function (package)
        assert(os.isfile(path.join(package:installdir("lib"), "libvk_swiftshader.dylib")))
        assert(os.isfile(path.join(package:installdir("share", "vulkan", "icd.d"), "vk_swiftshader_icd.json")))
    end)
