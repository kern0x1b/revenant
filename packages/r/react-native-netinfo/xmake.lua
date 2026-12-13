package("react-native-netinfo")
    set_kind("library", {headeronly = true})
    set_homepage("https://github.com/react-native-netinfo/react-native-netinfo")
    set_description("react-native-netinfo 12.0.1, the network state React Native applications read, from its npm tarball: the SCNetworkReachability watcher and the module the codegen of the host turns into its native module")
    set_license("MIT")
    set_policy("package.strict_compatibility", true)

    add_urls("https://registry.npmjs.org/@react-native-community/netinfo/-/netinfo-$(version).tgz")
    add_versions("12.0.1", "2f7de0df879f66281b537a8b64b7ba2039fe9cd6d3da3e43b32f6ce44df58bed")
    add_configs("revision", {description = "Raised when the install script changes, since the script is not part of the install path.", default = "1", readonly = true})

    on_install(function (package)
        os.cp("*", package:installdir() .. "/")
    end)
