package("webkit")
    set_kind("library", {headeronly = true})
    set_homepage("https://webkit.org")
    set_description("WebKit for armv7 and iOS 6, its sources only: upstream WebKit at a commit of main with the port as an ordered series of patches, laid out for frameworks/WebKit to configure and build with CMake")
    set_license("LGPL-2.1-or-later AND BSD-2-Clause")

    local commit = "c8e53758f49d2e1afc4a28530275eba68f1c0649"
    local tree = {"Source/JavaScriptCore", "Source/WTF", "Source/WebCore", "Source/WebKit", "Source/WebKitLegacy",
                  "Source/bmalloc", "Source/cmake", "Source/ThirdParty/ANGLE", "Source/ThirdParty/capstone",
                  "Source/ThirdParty/unifdef", "Source/ThirdParty/libwebrtc/Source/third_party/libwebm",
                  "Tools/Scripts", "Tools/TestWebKitAPI/Tests/WebKit/WKWebView",
                  "WebKitLibraries", "LayoutTests/ipc", "LayoutTests/media/media-source"}
    add_urls("https://github.com/WebKit/WebKit.git", {includes = tree, submodules = false})
    add_versions("2026.12.05", commit)

    local patches = {
        {"0001-Configure-the-Cocoa-port-for-armv7-and-iOS-6-with-CM.patch", "02e13e78f2d523a4bf37c20f12a2369856ec67f82965c0d1297997d73d99d6b0"},
        {"0002-bmalloc-carry-the-allocator-variant-a-512-MB-armv7-d.patch", "9391d1c6fadb50ce18e7cfbedcb58236fcea65a2f5b81377643326a326c534a6"},
        {"0003-WTF-run-on-the-libSystem-of-iOS-6-and-on-armv7.patch", "0ce230a7946ed915e850f055fb9cad8a7fecb9c33e68ba9681910f6e0a44a924"},
        {"0004-JavaScriptCore-restore-the-ARMv7-LLInt-and-offlineas.patch", "f7e93e8765081bf18403d4e3c4dd4ff9d27d64dba90e9596fad109f974532eda"},
        {"0005-JavaScriptCore-carry-the-32-bit-JSValue-and-this-dev.patch", "1a1cbd200ad8d1d751355f7eede2a2c0a2efb85bafeb536b19485f097c2960d3"},
        {"0006-JavaScriptCore-restore-the-ARMv7-assembler-and-basel.patch", "ecab1542d37959782519cc1e614eaa27ffc88031a117cc7363d57c9be3597eaa"},
        {"0007-JavaScriptCore-restore-the-32-bit-DFG.patch", "4174865650eaea637ce75a601392d4a2890b019f0a58a9d2f21bb8b8c991f175"},
        {"0008-JavaScriptCore-keep-B3-Air-FTL-and-WebAssembly-build.patch", "097be1e608d952913ead4cb1bbc29a664cff82a962f8606ac77ef50dc4de87f8"},
        {"0009-JavaScriptCore-put-ARMv7-back-into-the-Yarr-JIT.patch", "313360c0d72f29cef97ba61857c10a17ade08f875a0fd7a30054a90c92c2fe78"},
        {"0010-WebCore-platform-draw-lay-out-text-and-load-on-a-201.patch", "4b67645575d8bada74a68627934365fa1f192313929af98a820dd79a1134798a"},
        {"0011-WebCore-adapt-the-engine-above-the-platform-layer-to.patch", "e7d4ed2edf6c01ea849e857b7b309cf0035bb16ab3740fb0dee13c57205ef904"},
        {"0012-remove-machine-path-debug-switches-from-the-port.patch", "f7aec8a4cfdfa4129c6b40ea3ecba16b13f227eb6e06df4779c3a1fc49dc0503"},
        {"0013-make-the-iOS-6-tile-budget-a-constant.patch", "748e22f70b6e23aef0f31b4be2ebb39ecfe9883293a568620c8f639fb4f206e6"},
        {"0014-Paint-colour-correctly-on-a-CoreGraphics-without-lin.patch", "5046f529bfb69bdb508cb9db0fb3c28e798ae5233968a74391ae8a36aa724be8"},
        {"0015-Load-web-fonts-and-shape-text-on-the-CoreText-of-iOS.patch", "d6addd508f36138512ab8ffb6ede4c075ec5df3d0ec14d77af71b62cfc6dc4fd"},
        {"0016-Decode-the-image-formats-the-web-serves-within-this-.patch", "e79f4c8329431885e532f09f46e9d2ba829a710eefa97703a3d5631f641ed1a8"},
        {"0017-Play-media-and-capture-camera-and-microphone-on-AVFo.patch", "9baada9dcd2714125e93c556c63931e51a32b218ab04aeb4404f0ec86287dfae"},
        {"0018-Fit-the-engine-to-a-phone-with-512-MB-that-jetsams-a.patch", "bcf3cf5b8a5bcee0072516fe0358704c03770362c09d082e5e18bf69c9e5dc0b"},
        {"0019-Network-and-storage-the-way-iOS-6-can.patch", "b747d0cbd9fa84c9723d2a0c62109f598a3e4ac3451e05cde8156e8affa27018"},
        {"0020-Perform-Web-Crypto-through-WebKit-s-OpenSSL-backend.patch", "a074ca82c0d1a795d947db41be605eee79784d6f4f0c974b1d4de7cbad8851f7"},
        {"0021-WebGL-through-an-ANGLE-backend-on-EAGL.patch", "5bf74de2ac5cf3536c78ee8b3b060629b9d40aefb8c42d06548b603e576843d8"},
        {"0022-Scroll-and-tap-the-way-iOS-6-delivers-touches.patch", "752ee4d1797b2a9fc0e18362c7712da223f6e717f58035b097081b5be77666d6"},
        {"0023-Serve-Mobile-Safari-as-its-embedder-on-iOS-6.patch", "6a6cd44f8cafc12272ef05865a1da869733fc90634672b63023ba284b816b08f"},
        {"0024-WebKitLegacy-reinstate-the-WebKit1-API-iOS-links.patch", "29baae2e63a5eda65e03f1ef892ad513335f0e11ffdd6c4cc0f9012d0fe4b715"},
        {"0025-Describe-the-iOS-6-port-in-one-page.patch", "ae252140b04c479f04981eeb37ab95d9a78cfee5863835b4f1cdad9b67c54e88"},
        {"0026-Keep-the-webkitglib-2.54-state-these-files-had-in-th.patch", "c9703dc8e22ce1405f9876bb1576bcf81fb40639ef85f55a0b31155504535081"},
        {"0027-Keep-the-compiler-the-build-was-configured-with.patch", "357551c37bb309637e7cd9947a36fba0482110a529cd71b829740b80a4180fc6"},
        {"0028-Take-the-XPC-declarations-the-SDK-already-has.patch", "b1941cae36dd54ee944b8d4569c8add4d5d06612639722c1849419e647323688"},
        {"0029-Leave-the-XPC-entitlement-checks-to-an-XPC-target.patch", "ad653fed273ada7e2c7b1602f3ba8d2bb40732e5294cb4e38761d7f61765a82f"},
        {"0030-Stage-the-WebKit1-headers-the-iOS-sources-import.patch", "bd354c52db128190d03df901f725f4e66f244ed004eb0bb6b5cf8bbab70ca837"},
        {"0031-Stage-the-WebCore-headers-the-iOS-sources-import-by-.patch", "d59928f293bc315be1621fc657a2d623998c2cd697878dbb6ba1a1261c0c6ed7"},
        {"0032-Leave-ARKit-to-the-iOS-releases-that-have-it.patch", "e901a16aa3d3ee566615500df7d98842a1c7ca1f38d494a995869d4a1880cf34"},
        {"0033-Set-the-accessibility-importance-only-where-iOS-has-.patch", "7bd021daf786ea12efe21a00069f7d46a09c030c260cfbe298f3ed593e2d5db0"},
        {"0034-Archive-the-engine-with-the-libtool-it-names.patch", "6a583b589dad7ce3870e216cb1c88c2b70573ef177df8dfa2fdcbc9f774567c7"},
        {"0035-Cast-the-CoreLocation-authorization-status-the-SDK-t.patch", "ccd0faf5273f81fb186e789dcd923efafa562f33b9c43446505d81e056caeaa1"},
        {"0036-Enable-Objective-C-before-the-compile-flags-are-mirr.patch", "e332c07b07ab548216f9901a7b78047255a2df0ecf4c1f4f4a7714b85cfc75af"},
        {"0037-Drop-the-iOS-6-tuning-environment-switches-and-diagn.patch", "c9c119db5ff56706e30c29c708b6bdadaa844c891065be31774e150dc5a517eb"},
        {"0038-Drop-the-iOS-6-tuning-environment-switches-from-WTF.patch", "5b6988962a249267830416c179ee5fa0609588a45b0758df7c63b194d0423d45"},
        {"0039-Drop-the-iOS-6-tuning-environment-switches-and-diagn.patch", "be630596b030190876ef58ddd86a2c8f78b125350d97e5d3866eccf71f8b52de"},
        {"0040-Drop-the-iOS-6-diagnostics-and-the-tmp-trace-from-We.patch", "56f0e65087bc48d0379effd97c005a639e0c5e4c914f2e6ad61ee25ba7e156d0"},
        {"0041-Drop-the-always-on-runloop-diagnostic-from-the-iOS-6.patch", "682259f7995a1f38222a2e10ecbe747346408065491db82d33dc1b30ce401a59"},
        {"0042-Drop-the-always-on-diagnostic-logs-from-the-iOS-6-ho.patch", "a008d19e1ad1e68f9c5c1cd2b58c5cf4d348f62adc0a436e99bad1abf0904a10"},
        {"0043-Keep-the-decode-refused-log-free-of-the-page-URL.patch", "5ca6deb1b0ce1ee69a23e8c85cbe0c8b97a66d201b063c3883651f9e1d1ca927"},
        {"0044-KeyframeEffectStack-restore-the-weak-effects-snapsho.patch", "26c9012e79d9f8d7b0d40fd718040494adf9546f4225be643cf37ffa8bc53a84"},
        {"0045-WTF-keep-the-resident-size-as-the-iOS-6-footprint.patch", "7b7972b2ea3b2771688f08bf715a868dfdfe9663e3b00ad1886c6841cdc3b824"},
        {"0046-WebCore-bound-the-MatchResultCache-on-iOS-6.patch", "e0d832999e65aa5435423ee83617a1623608606936ff90d3a61ea234fa240955"}}}

    local digests = {table.concat(tree, ",")}
    for _, patch in ipairs(patches) do
        add_patches("2026.12.05", path.join(os.scriptdir(), "patches", patch[1]), patch[2])
        table.insert(digests, patch[1] .. "=" .. patch[2])
    end
    add_configs("recipe", {description = "The digest of the folders this recipe checks out and the patches it applies, so a changed patch is a different source tree.", default = hash.strhash128(table.concat(digests, ";")), type = "string", readonly = true})

    on_install(function (package)
        local src = package:installdir("src")
        for _, entry in ipairs(os.filedirs("*")) do
            os.mv(entry, path.join(src, path.filename(entry)))
        end
        os.cp(path.join(src, "Source", "WebCore", "LICENSE-LGPL-2.1"), package:installdir("licenses") .. "/")
        os.cp(path.join(src, "Source", "WebCore", "LICENSE-APPLE"), package:installdir("licenses") .. "/")
    end)

    on_test(function (package)
        local src = package:installdir("src")
        for _, file in ipairs({"CMakeLists.txt", "PORTING-IOS6.md", "Source/cmake/OptionsIOS6.cmake",
                               "Source/WTF/Scripts/generate-unified-source-bundles.py",
                               "Source/JavaScriptCore/llint/LowLevelInterpreter32_64.asm"}) do
            assert(os.isfile(path.join(src, file)), file .. " is not in the patched tree")
        end
    end)
