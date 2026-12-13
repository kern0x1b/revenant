package("expo-image-manipulator")
    set_kind("library", {headeronly = true})
    set_homepage("https://github.com/expo/expo/tree/main/packages/expo-image-manipulator")
    set_description("expo-image-manipulator 57.0.21, the Expo SDK image manipulator (resize, crop, rotate, flip, save), from its npm tarball: the sources of its iOS half, which the isolated host builds")
    set_license("MIT")
    set_policy("package.strict_compatibility", true)

    add_urls("https://registry.npmjs.org/expo-image-manipulator/-/expo-image-manipulator-$(version).tgz")
    add_versions("57.0.21", "cc7989289aa055887c622a5ec53faa5e483f1b4018ba7f1e09ad9be0889f0542")
    add_patches("57.0.21", path.join(os.scriptdir(), "patches", "manipulator-names.patch"), "967f2596765c475691baaadb51eb08d55cb1d2461cb15b94ebf73661be9a5b5e")

    on_install(function (package)
        os.cp("*", package:installdir() .. "/")
    end)
