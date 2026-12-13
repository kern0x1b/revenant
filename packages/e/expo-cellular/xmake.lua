package("expo-cellular")
    set_kind("library", {headeronly = true})
    set_homepage("https://github.com/expo/expo/tree/main/packages/expo-cellular")
    set_description("expo-cellular 57.0.2, the cellular generation of the Expo SDK, from its npm tarball: the iOS module sources the host builds from, with the radio-access API supplied by the CoreTelephony backport")
    set_license("MIT")
    set_policy("package.strict_compatibility", true)

    add_urls("https://registry.npmjs.org/expo-cellular/-/expo-cellular-$(version).tgz")
    add_versions("57.0.2", "5ce2c52a0e0f33625cd6b619760cbe0bd1b477d8374a695363ebf79fc8eb6843")

    on_install(function (package)
        os.cp("*", package:installdir() .. "/")
    end)
