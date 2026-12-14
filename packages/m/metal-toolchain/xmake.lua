package("metal-toolchain")
    set_kind("binary")
    set_homepage("https://developer.apple.com/metal")
    set_description("Apple's Metal compiler and linker, metal and metallib, unpacked from the exported MetalToolchain image which REVENANT_METAL_TOOLCHAIN_DMG names. Nothing is downloaded and nothing is mounted")
    set_policy("package.strict_compatibility", true)
    add_deps("revenant@7zip 25.01", {alias = "7zip", host = true})

    local pin = import("image", {rootdir = path.join(os.scriptdir(), "port"), anonymous = true}).pin()
    add_configs("image", {description = "The sha256 of the Apple image the package unpacks, as port/image.lua pins it, so another pin is a different package.", default = pin.sha256, type = "string", readonly = true})

    on_fetch(function (package, opt)
        if opt.system then
            return false
        end
    end)

    on_install("@macosx", function (package)
        local image = import("image", {rootdir = path.join(package:scriptdir(), "port"), anonymous = true})
        local dmg = image.verified(os.getenv(image.pin().environment))
        local recipes = import("revenant.package_recipes", {anonymous = true})
        local unpacked = path.join(recipes.build_folder(package), "image")
        os.tryrm(unpacked)
        local sevenzip = path.join(package:dep("7zip"):installdir(), "bin", "7zz")
        os.vrunv(sevenzip, {"x", "-bd", "-y", "-o" .. unpacked, dmg})
        local found = os.dirs(path.join(unpacked, "**.xctoolchain"))
        assert(#found == 1, "metal-toolchain: the image does not unpack into one Metal.xctoolchain")
        os.mv(path.join(found[1], "usr"), path.join(package:installdir(), "usr"))
        os.tryrm(unpacked)
    end)

    on_test(function (package)
        local pin = import("image", {rootdir = path.join(package:scriptdir(), "port"), anonymous = true}).pin()
        local reported = os.iorunv(path.join(package:installdir("usr"), "bin", "metal"), {"--version"})
        assert(reported:find(pin.metal, 1, true), "metal does not report " .. pin.metal .. ": " .. reported)
        assert(os.isexec(path.join(package:installdir("usr"), "bin", "metallib")), "the package holds no metallib")
    end)
