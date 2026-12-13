package("expo-sensors")
    set_kind("library", {headeronly = true})
    set_homepage("https://github.com/expo/expo/tree/main/packages/expo-sensors")
    set_description("expo-sensors 57.0.3, the motion sensors of the Expo SDK, from its npm tarball: the iOS module sources the host builds from, with the iOS 8 motion services supplied by the CoreMotion backport")
    set_license("MIT")
    set_policy("package.strict_compatibility", true)

    add_urls("https://registry.npmjs.org/expo-sensors/-/expo-sensors-$(version).tgz")
    add_versions("57.0.3", "f667fe617bb800506a807f6585b6068c061cc339a552e220b3b1005a024555a9")

    on_install(function (package)
        os.cp("*", package:installdir() .. "/")
    end)
