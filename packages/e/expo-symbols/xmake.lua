package("expo-symbols")
    set_kind("library", {headeronly = true})
    set_homepage("https://github.com/expo/expo/tree/main/packages/expo-symbols")
    set_description("expo-symbols 57.0.3, the SF Symbols of the Expo SDK, from its npm tarball: the iOS module sources the host builds from, unpatched so far")
    set_license("MIT")
    set_policy("package.strict_compatibility", true)

    add_urls("https://registry.npmjs.org/expo-symbols/-/expo-symbols-$(version).tgz")
    add_versions("57.0.3", "f0938a6c8761bacf740a11645aa6793affed2cee666b52c4a52f1b34d82ac955")

    on_install(function (package)
        os.cp("*", package:installdir() .. "/")
    end)
