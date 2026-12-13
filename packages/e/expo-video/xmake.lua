package("expo-video")
    set_kind("library", {headeronly = true})
    set_homepage("https://github.com/expo/expo/tree/main/packages/expo-video")
    set_description("expo-video 57.0.5, the Expo SDK video player on AVPlayer, from its npm tarball: the iOS module sources the host builds from, unpatched so far")
    set_license("MIT")
    set_policy("package.strict_compatibility", true)

    add_urls("https://registry.npmjs.org/expo-video/-/expo-video-$(version).tgz")
    add_versions("57.0.5", "db9b60d195dacc6ce5a9df44ad69bbf941c7493a4b63339bf1222b8a97a6613d")
    add_patches("57.0.5", path.join(os.scriptdir(), "patches", "video-ios6.patch"), "c04aabd2bab3bd956466324e70e9181fb2cfda695fa067a9ec7ea821d09ec7a6")

    on_install(function (package)
        os.cp("*", package:installdir() .. "/")
    end)
