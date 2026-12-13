package("expo-notifications")
    set_kind("library", {headeronly = true})
    set_homepage("https://github.com/expo/expo/tree/main/packages/expo-notifications")
    set_description("expo-notifications 57.0.23, the Expo SDK local and push notifications over UserNotifications, from its npm tarball, patched to compile for iOS 6: the members newer than iOS 6 behind availability checks (the beacon UUID is proximityUUID before iOS 13, the critical sound needs iOS 12), the calendar trigger refused with an error before iOS 8, the iOS 26 repeated-day key left out")
    set_license("MIT")
    set_policy("package.strict_compatibility", true)

    add_urls("https://registry.npmjs.org/expo-notifications/-/expo-notifications-$(version).tgz")
    add_versions("57.0.23", "9739be2b4c6844d8a782a4572c6d47f838215afb15e04485262a9dbe4a4b521a")
    add_patches("57.0.23", path.join(os.scriptdir(), "patches", "notifications-ios6.patch"), "a9be19a8fca5a2d1057e15a73e3694378c55000f5c7c2acf00c855aedb266288")

    on_install(function (package)
        os.cp("*", package:installdir() .. "/")
    end)
