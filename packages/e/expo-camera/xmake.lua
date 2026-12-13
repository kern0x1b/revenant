package("expo-camera")
    set_kind("library", {headeronly = true})
    set_homepage("https://github.com/expo/expo/tree/main/packages/expo-camera")
    set_description("expo-camera 57.0.6, the Expo SDK camera and barcode scanner, from its npm tarball: the sources of its iOS half, which the isolated host builds")
    set_license("MIT")
    set_policy("package.strict_compatibility", true)

    add_urls("https://registry.npmjs.org/expo-camera/-/expo-camera-$(version).tgz")
    add_versions("57.0.6", "394c5e20536b39dfe39484b4e4b8febdc7cc5193d3cb8432087e16361758910f")
    add_patches("57.0.6", path.join(os.scriptdir(), "patches", "camera-module.patch"), "38be7c2d7b673cd7b2a7e3461cc0187b4a00c4a45d57d1da9f1d288d22fca338")

    on_install(function (package)
        os.cp("*", package:installdir() .. "/")
    end)
