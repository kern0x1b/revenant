package("expo-network")
    set_kind("library", {headeronly = true})
    set_homepage("https://github.com/expo/expo/tree/main/packages/expo-network")
    set_description("expo-network 57.0.3, the network state and IP address of the Expo SDK, from its npm tarball: the Swift sources of its iOS half with the Network.framework path monitor (iOS 12) replaced by SCNetworkReachability, so that they run on iOS 6")
    set_license("MIT")
    set_policy("package.strict_compatibility", true)

    add_urls("https://registry.npmjs.org/expo-network/-/expo-network-$(version).tgz")
    add_versions("57.0.3", "4a11d96e93022307170e62f2ff35febd7c1fe3b813fb8a134ecf53567d51d2f1")
    add_patches("57.0.3", path.join(os.scriptdir(), "patches", "network-ios6.patch"), "e3d211bed1ad153a06aa385fad178f69b48789cf3d534f55c73dbf40dd6170f1")

    on_install(function (package)
        os.cp("*", package:installdir() .. "/")
    end)
