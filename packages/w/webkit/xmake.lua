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
        {"0001-Configure-the-Cocoa-port-for-armv7-and-iOS-6-with-CM.patch", "e5aac237be3c7f7f9a1a1ead6b573f271a89e5cc1f4237c01df8776ff8f0fd08"},
        {"0002-bmalloc-carry-the-allocator-variant-a-512-MB-armv7-d.patch", "a6c8f96228b9bf09b25b291c2bf22146d885e6399fc8801f66a4f283cef827b8"},
        {"0003-WTF-run-on-the-libSystem-of-iOS-6-and-on-armv7.patch", "26536c4e8140e19f89c7af1ab2f53447e029e07e0f4a344b9a339a3691d636e3"},
        {"0004-JavaScriptCore-restore-the-ARMv7-LLInt-and-offlineas.patch", "20c1336a738567cd3c903a06ea6352193f508e09869b0ad1f0fc715ae2c54a9d"},
        {"0005-JavaScriptCore-carry-the-32-bit-JSValue-and-this-dev.patch", "68b03b96efabcf0964360d4bd4d7b438e242d222254c7aad4a7f5e3d60f7f356"},
        {"0006-JavaScriptCore-restore-the-ARMv7-assembler-and-basel.patch", "dc6352000f9cffaa385b6b95e93c57f8a98ecfda8edb77b0236af5b574e61bf0"},
        {"0007-JavaScriptCore-restore-the-32-bit-DFG.patch", "62b31578ec2e576bf9bba44d1fff62fd3182702e720d4ad6fe30720ddc4b270c"},
        {"0008-JavaScriptCore-keep-B3-Air-FTL-and-WebAssembly-build.patch", "7d2b6e885804418af1da4a51e40f00f736b93b9b6c227a8753c1949be38774ea"},
        {"0009-JavaScriptCore-put-ARMv7-back-into-the-Yarr-JIT.patch", "eb6cb0c4aff15336515c0fc431de9b73f285ac91a139fdd7028edd2719cbf0a4"},
        {"0010-WebCore-platform-draw-lay-out-text-and-load-on-a-201.patch", "0a1fdaf7f8350557a31b21781b2261f63763a37a20aa02b9f74626d9df999813"},
        {"0011-WebCore-adapt-the-engine-above-the-platform-layer-to.patch", "6a68790e3f9c2082807e4d124cca689a7d15556dc29ba372bb21b0efe6a3aba9"},
        {"0012-remove-machine-path-debug-switches-from-the-port.patch", "85dadd6cb466183fc940eea9eae3aca927bb6f056a56e34c7b38a6f94701666c"},
        {"0013-make-the-iOS-6-tile-budget-a-constant.patch", "6adbc1bbfe6a5edc0b1a84327f153ea44a658b36d1d8a8bca7d3c7b97e80eadc"},
        {"0014-Paint-colour-correctly-on-a-CoreGraphics-without-lin.patch", "bcfd31c98bc26f682f254997aae6ea2f0abd17e32cff10d7104a30a2fe3fa352"},
        {"0015-Load-web-fonts-and-shape-text-on-the-CoreText-of-iOS.patch", "318a15f17a891d1f4d8220a8651ec4086462e8b9b749d7ab35f7e1b20ec3e1f2"},
        {"0016-Decode-the-image-formats-the-web-serves-within-this-.patch", "cca6e6ee1e345a3b0a106b0e507cf78a3d1d4d319152d115f727365df8375314"},
        {"0017-Play-media-and-capture-camera-and-microphone-on-AVFo.patch", "bc9dbcdfc84e985ab1844787fb64d9982c10cfcd2b0b32ebc83a607ec923a7e8"},
        {"0018-Fit-the-engine-to-a-phone-with-512-MB-that-jetsams-a.patch", "86c8b83e5c8a26157b331dab0e6ab2ad5c798c38edcdc518eefe21fa10b9740a"},
        {"0019-Network-and-storage-the-way-iOS-6-can.patch", "1709fad622b2310c2cffceb9563b8b1511c21d142e28abdd58e6d640748f65f8"},
        {"0020-Perform-Web-Crypto-through-WebKit-s-OpenSSL-backend.patch", "63126157748c9a08c437df14aa026d05d6ccc1a25f359e3e78dffec78e5441a9"},
        {"0021-WebGL-through-an-ANGLE-backend-on-EAGL.patch", "9b90737c7d5cedacd06493cd731eb2028fec660f401bb47dd2097aa6499ac070"},
        {"0022-Scroll-and-tap-the-way-iOS-6-delivers-touches.patch", "b08cbd4b2163525a87ddf2abdd105873aa5113e2ef5873243586b627829d5bcf"},
        {"0023-Serve-Mobile-Safari-as-its-embedder-on-iOS-6.patch", "7081d6b8c284831a5bf95e5f98d9df1e46313635c7c210c7f1febbb7acbd6cdb"},
        {"0024-WebKitLegacy-reinstate-the-WebKit1-API-iOS-links.patch", "868110e977e2d47c904e810e1253d41ea04f0eb5b66b8fc9b7cc6a6ccade0a1b"},
        {"0025-Describe-the-iOS-6-port-in-one-page.patch", "2b9abc792e43ec38022332ef095f92abced31edc1d79e5ea4d46b111602fe353"},
        {"0026-Keep-the-webkitglib-2.54-state-these-files-had-in-th.patch", "a5dfa15b42d2572636e73083360d73ae17cfec471d332d720a4e7a3a39972ea5"},
        {"0027-Keep-the-compiler-the-build-was-configured-with.patch", "6c26893ba29459cfdc337bb0f917a70f36dd1263d557314dc33c3ee4ae5a6595"},
        {"0028-Take-the-XPC-declarations-the-SDK-already-has.patch", "629b32507809b25e40ecc09685c176c573593348d194b734d46741b03972beb1"},
        {"0029-Leave-the-XPC-entitlement-checks-to-an-XPC-target.patch", "66f1b680df1e3d170a6eb1b57343f5937727590ab3fef479d22cfaaff415ffcf"},
        {"0030-Stage-the-WebKit1-headers-the-iOS-sources-import.patch", "59533f5fd0689fea8ef9b470dabded82268b9c6ca0ba9af957a5680230c18ccf"},
        {"0031-Stage-the-WebCore-headers-the-iOS-sources-import-by-.patch", "38316034b3c5c4ad9b4b43d7f2db0a49c02a55f150915d8319a12b50f2e0f59e"},
        {"0032-Leave-ARKit-to-the-iOS-releases-that-have-it.patch", "6e13a85a1bc5974da10c0be16613bb7d1a3540b10d5e4e3560e82acd634e7275"},
        {"0033-Set-the-accessibility-importance-only-where-iOS-has-.patch", "603e2a8bd2f0b62678e0517637cef7798c4ed8596d5580e757bb4629a0b907e5"},
        {"0034-Archive-the-engine-with-the-libtool-it-names.patch", "600357abb4b703bcdb424458c7bcb4c375c04ff2f86eb831c6d58a2f18b1812e"},
        {"0035-Cast-the-CoreLocation-authorization-status-the-SDK-t.patch", "c3d5cc15f5c9892a82841a9ae5a44ec02e12bec74122700b084de24614d09077"},
        {"0036-Enable-Objective-C-before-the-compile-flags-are-mirr.patch", "b58acb9d87a1aac6893cd0144de4021453e37075da7ce0bcb5dc03638dd464c2"},
        {"0037-Drop-the-iOS-6-tuning-environment-switches-and-diagn.patch", "121c142c503433b39886faad6a70a43971bd96525e4b4cafd2fe95ee5da292cb"},
        {"0038-Drop-the-iOS-6-tuning-environment-switches-from-WTF.patch", "6d3df62a2078a8bcb57634f659d24640e9ab8b37d81e1f20091b6987c8daacb6"},
        {"0039-Drop-the-iOS-6-tuning-environment-switches-and-diagn.patch", "ba77db6c26d34e030932d06cafbca6380bbb6fe665bbdb4e7e570e0231cc1dbf"},
        {"0040-Drop-the-iOS-6-diagnostics-and-the-tmp-trace-from-We.patch", "4629d37f85bab7e7450d4b730b933479baac639fb95a260f2dd06a56cccf6eae"},
        {"0041-Drop-the-always-on-runloop-diagnostic-from-the-iOS-6.patch", "2a749a18b523096a9abf9a1f1d548e98a4a7060b1c5cccc78e24c6087e07f07b"},
        {"0042-Drop-the-always-on-diagnostic-logs-from-the-iOS-6-ho.patch", "d2d5291b5fbd406f5106f937e1097cf29fcefe49122f259d1a38b5aa85f106b5"},
        {"0043-Keep-the-decode-refused-log-free-of-the-page-URL.patch", "b71cd70e389f76a3b9ced395123e730b3aa20a64dfe5b6c7d548a0967e110f60"},
        {"0044-KeyframeEffectStack-restore-the-weak-effects-snapsho.patch", "18a0d3f35882fa8f8b98a4313d5027037ad6a8cf6dc3fb64e86c8b4f122132f4"},
        {"0045-WTF-keep-the-resident-size-as-the-iOS-6-footprint.patch", "00f059138e72fc3eb01e42d78c054e6c0c03d3e4da936a07243e02c3d42abd13"},
        {"0046-WebCore-bound-the-MatchResultCache-on-iOS-6.patch", "0de3916e9b8f2fa0e1898f9677510d99a6540e7788507529ee9949665868a65f"},
        {"0047-WebCore-raise-the-iOS-6-pending-draw-flag-when-a-lay.patch", "8364308b30ba9f9c9f850626fb45d284296bb0616e1d44b127bdc6759ea71c5a"},
        {"0048-WebCore-keep-the-context-alpha-as-the-drop-shadow-op.patch", "ea37580adb534973af42696948bab629003f4dc6704ea354335a1bf13f04739a"}}}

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
