package("expo-splash-screen")
    set_kind("library", {headeronly = true})
    set_homepage("https://docs.expo.dev/versions/latest/sdk/splash-screen/")
    set_description("expo-splash-screen 57.0.10, the splash screen of the Expo SDK, from its npm tarball: the Swift and Objective-C sources of its iOS half, unpatched")
    set_license("MIT")
    set_policy("package.strict_compatibility", true)

    add_urls("https://registry.npmjs.org/expo-splash-screen/-/expo-splash-screen-$(version).tgz")
    add_versions("57.0.10", "40669284c807a0cb5a736fe922e7041549e46fe5fcf7dda694b637303bfebe80")
    add_configs("revision", {description = "Raised when the install script changes, since the script is not part of the install path.", default = "1", readonly = true})

    on_install(function (package)
        os.cp("*", package:installdir() .. "/")
    end)
