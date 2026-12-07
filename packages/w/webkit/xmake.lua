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
        {"0001-Configure-the-Cocoa-port-for-armv7-and-iOS-6-with-CM.patch", "3744f77e22210e7bc3b32055eaa58125c8c0702cf1ad85cf2efd67ad0ffe8479"},
        {"0002-bmalloc-carry-the-allocator-variant-a-512-MB-armv7-d.patch", "c9e1a81d0bc790816e7b65c239e7a58853bc17e13fd0339aec4c574ede518ac1"},
        {"0003-WTF-run-on-the-libSystem-of-iOS-6-and-on-armv7.patch", "61f5ecd919e8511e1feaf761b9f2fd594e61062e2f9a183076abb351966b6643"},
        {"0004-JavaScriptCore-restore-the-ARMv7-LLInt-and-offlineas.patch", "01d0c839409e71a062d5995e79a0348179ff5d86c57d495de3924a5727712a79"},
        {"0005-JavaScriptCore-carry-the-32-bit-JSValue-and-this-dev.patch", "51d97892a277f41f4e950ec1fc5f5210ceb473e365434e4fb6bbd41ea4045de3"},
        {"0006-JavaScriptCore-restore-the-ARMv7-assembler-and-basel.patch", "64d0ad0c2b471a99d7a71f19e9c23f18340e17a68d2c44f6bbb5ac2764228243"},
        {"0007-JavaScriptCore-restore-the-32-bit-DFG.patch", "71dc7c34b58e9cb16110d94ce818ecc0a6ea303baee3e923f911ec47eaea0cd5"},
        {"0008-JavaScriptCore-keep-B3-Air-FTL-and-WebAssembly-build.patch", "f8fdb23bfd96f1698319d87f3247636697bf66b041ac84b55c4b4070bea142bc"},
        {"0009-JavaScriptCore-put-ARMv7-back-into-the-Yarr-JIT.patch", "095a30e780d91ad9827dc2510739d0dbfc9725fc3a375b025024e40b89b8fb0b"},
        {"0010-WebCore-platform-draw-lay-out-text-and-load-on-a-201.patch", "8dc144cb96dbba7279e537b99550df3221b77ec737a2b1ac7536452c29e684bc"},
        {"0011-WebCore-adapt-the-engine-above-the-platform-layer-to.patch", "962eb430c1cf1500098977469735c452f1e40f07a926a26ed98e9f043a544222"},
        {"0012-remove-machine-path-debug-switches-from-the-port.patch", "9360b80686c440bcd256e7a2b06a93e5bb8a472b5206a82a01e5e08b5ea422c0"},
        {"0013-make-the-iOS-6-tile-budget-a-constant.patch", "3cd6b73a00160921e45100c4d821d1fae1dc9015178467cdbec90645580c5dde"},
        {"0014-Paint-colour-correctly-on-a-CoreGraphics-without-lin.patch", "37faf6612460d7ade9ea221501fac7349ab90ff074ef34952434ae7e20b3b494"},
        {"0015-Load-web-fonts-and-shape-text-on-the-CoreText-of-iOS.patch", "2aad2655c68f77c12b468f55f718bf2cbab874688adafffefca7b72c298dd25d"},
        {"0016-Decode-the-image-formats-the-web-serves-within-this-.patch", "19629a5abcab282204f6d1b24e3cbea6a062e46087da8f97da1c738d4cf3d479"},
        {"0017-Play-media-and-capture-camera-and-microphone-on-AVFo.patch", "ffb84c3bb36f39ab9b4ee85958fd9a58e80bbdf5f1a386a868d31191df9e0a7c"},
        {"0018-Fit-the-engine-to-a-phone-with-512-MB-that-jetsams-a.patch", "f58d1e35a026e7a3f481d0867b7753c3480fd0c113062ce003051d597b2743db"},
        {"0019-Network-and-storage-the-way-iOS-6-can.patch", "5972f7affc71227709813f4a1d5de3228917f2c76e08287aa7cd616cb45e5bb0"},
        {"0020-Perform-Web-Crypto-through-WebKit-s-OpenSSL-backend.patch", "4d8b5b8cf96822cf8d0131957a93458f07843f14093726485245d8f9dc5c99b6"},
        {"0021-WebGL-through-an-ANGLE-backend-on-EAGL.patch", "8c2590d28fceac57333c8cfcb0837c13caddd3fc21638e5031e4234316591093"},
        {"0022-Scroll-and-tap-the-way-iOS-6-delivers-touches.patch", "11735a5b0dcff7b1714150dde39039537ba510108b518a19bee4cda4b7490b86"},
        {"0023-Serve-Mobile-Safari-as-its-embedder-on-iOS-6.patch", "e0f1eb32503f18fb40707a0d9e02e0d4a5cf762c74348c8c01e774c86338d7a0"},
        {"0024-WebKitLegacy-reinstate-the-WebKit1-API-iOS-links.patch", "0a8f2f76c033f2e473e2ca02368f869359ba8a4be148c0a0902461b265760544"},
        {"0025-Describe-the-iOS-6-port-in-one-page.patch", "aa4cc46cf995194cf11736929193874b7b7147b65d31cfda0b99b03772664179"},
        {"0026-Keep-the-webkitglib-2.54-state-these-files-had-in-th.patch", "3fc3e39ae3c0eb9f101706642c0d00ca25552ab824d70ceb66330c34d3515007"},
        {"0027-Keep-the-compiler-the-build-was-configured-with.patch", "225cf3b532cb17fdf2df32bc6cf54df8c73cb336449ef60d84803c90600407d0"},
        {"0028-Take-the-XPC-declarations-the-SDK-already-has.patch", "904007b21afbc7f27f176474cb6a6d60a6e30268a66cf827475e439f778f09fb"},
        {"0029-Leave-the-XPC-entitlement-checks-to-an-XPC-target.patch", "0f7f978d31e3763b8b03c36a76d27e7b93c1cfacd3fd366ad8e038c8665cfd54"},
        {"0030-Stage-the-WebKit1-headers-the-iOS-sources-import.patch", "debb2be11cc9082348a220466ee541c32873f03e10518c4d9914d40e6ce0e49b"},
        {"0031-Stage-the-WebCore-headers-the-iOS-sources-import-by-.patch", "4fd4823a1ebbdfe15487444435d4a4d5059d0d4b447f2cf2f2acd6601fb1cdbb"},
        {"0032-Leave-ARKit-to-the-iOS-releases-that-have-it.patch", "80e8bc0ff64de18cc9d2ba2ea68d4ec7a0f72b370241a6a675ea9d282fd71f7d"},
        {"0033-Set-the-accessibility-importance-only-where-iOS-has-.patch", "b03e1879f1255c2d3d53e884f94ad7e414bb7c2a3ad96a08dae9ae1b37415481"},
        {"0034-Archive-the-engine-with-the-libtool-it-names.patch", "656a2e014fa9d0f037655d4bcdc43a35efe5cf309f41367cafad80edb31c73dc"},
        {"0035-Cast-the-CoreLocation-authorization-status-the-SDK-t.patch", "5f18b2ce8fe8a95adf762c368db6e781eacbbe3abd157e2817534828c3e16330"},
        {"0036-Enable-Objective-C-before-the-compile-flags-are-mirr.patch", "6cc12b6da246e43030bc909f8bd63ddcf4fa2bed8908545b0f89207e4bb843ce"},
        {"0037-Drop-the-iOS-6-tuning-environment-switches-and-diagn.patch", "3e796d88df3d1efbb362fe4742f00df95ea468cd17a8ae4247cd74da53ff07c6"},
        {"0038-Drop-the-iOS-6-tuning-environment-switches-from-WTF.patch", "67e59f492dfe120771e7d1792eb4f38ea10bb458e45b69cdd17a0e471c6ffb3b"},
        {"0039-Drop-the-iOS-6-tuning-environment-switches-and-diagn.patch", "f02f21c06777294d4f89b2edddec85f56e7a5cd470e6b1cd652d15f05125903a"},
        {"0040-Drop-the-iOS-6-diagnostics-and-the-tmp-trace-from-We.patch", "97ba75e38db8876a1193e08b088f3b536c0f382ba3b796bf15e8255ad61f81a4"},
        {"0041-Drop-the-always-on-runloop-diagnostic-from-the-iOS-6.patch", "f6250aeb76fa960dad06d3c951a39a0812ef26d73aba8a88913a6a86c653e040"},
        {"0042-Drop-the-always-on-diagnostic-logs-from-the-iOS-6-ho.patch", "c144ef0d48d3b1adbefbb7b0f837f4866a0393cc7e8387c795903cb81417562d"},
        {"0043-Keep-the-decode-refused-log-free-of-the-page-URL.patch", "4f29f22e562c3833a57e93fb1c3c8dd0b37c1a43643bf64c073242238bab2e73"},
        {"0044-KeyframeEffectStack-restore-the-weak-effects-snapsho.patch", "395a385ba7ab63a599bc57379f1b827efdcafffbf500b2028de304330fc99305"},
        {"0045-WTF-keep-the-resident-size-as-the-iOS-6-footprint.patch", "a79892a767caf05b81dc4c7e54d5c4175090b71de835d5a57f8399a00949dc93"},
        {"0046-WebCore-bound-the-MatchResultCache-on-iOS-6.patch", "b5209ea61666ae1f4f95935e5f78df4c7d412559ffdee6da7ddf1fe7f64bc6bd"},
        {"0047-WebCore-raise-the-iOS-6-pending-draw-flag-when-a-lay.patch", "7ffd07c6b9aa7bacb2c45faebd56f16723376c22bd7e2a93db3a68abd9009b34"}}}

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
