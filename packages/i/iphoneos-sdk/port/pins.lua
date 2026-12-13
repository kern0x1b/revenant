-- What defines the content of each iPhoneOS SDK: where it is downloaded from, its checksums and its patches.
-- The recipe reads these pins, and the llvm requirement key (port/key.lua) hashes them. Editing the recipe's code,
-- its imports or its comments leaves the key alone; editing a pin changes the key, because it changes the SDK.
function data()
    return {
    urls = {
        ["16.4"] = "theos/sdks/releases/download/master-146e41f/iPhoneOS16.5.sdk.tar.xz",
        ["26.2"] = "xybp888/iOS-SDKs/releases/download/iOS26.2-SDKs/iPhoneOS26.2.sdk.zip",
    },
    versions = {
        ["16.4"] = "5e0fd3f01266cce4ce012d4a99b38eb56578fca40d09edc81cd83dee958202fb",
        ["26.2"] = "581b16f4f8902355364bd20f84cd46eb055b131c9b8cc2c7d6d229e36fd5067f",
    },
    patches = {
        ["16.4"] = {"16.4-driverkit-22-availability.patch"},
    },
    markers = {
        url = "https://github.com/theos/sdks/releases/download/master-146e41f/iPhoneOS16.5.sdk.tar.xz",
        sha256 = "5e0fd3f01266cce4ce012d4a99b38eb56578fca40d09edc81cd83dee958202fb",
    },
    csu = {
        url = "https://github.com/apple-oss-distributions/Csu/archive/de2a331398a7d13a132a630bbf4d27c12b2466ec.tar.gz",
        sha256 = "dc8ae0c469a73c70313b13b0c5d0f7691c4627d7b1ca77adaa0a87364a961ee8",
    },
}
end
