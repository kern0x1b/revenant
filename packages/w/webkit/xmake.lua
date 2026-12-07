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
        {"0001-Configure-the-Cocoa-port-for-armv7-and-iOS-6-with-CM.patch", "147c64aed32703704a7c2bbd874f37be446ab03f1fb4d795ba112a489493fa9e"},
        {"0002-bmalloc-carry-the-allocator-variant-a-512-MB-armv7-d.patch", "9296bd421fec82332fc5d12ba8acd4d016171ec30c97054deb4b13c8f85ca595"},
        {"0003-WTF-run-on-the-libSystem-of-iOS-6-and-on-armv7.patch", "1a3468d749fbafd6af60a8da368abd4c599ba965af96f1726889d33d8e7ec422"},
        {"0004-JavaScriptCore-restore-the-ARMv7-LLInt-and-offlineas.patch", "a8818a531f3950476ba734bf8d3837025d962d8e7ed043a1b0e395fdd9feece0"},
        {"0005-JavaScriptCore-carry-the-32-bit-JSValue-and-this-dev.patch", "4ca5f5560e2e021d44b4bf8703238788c92f412c5024329732fed343859d872a"},
        {"0006-JavaScriptCore-restore-the-ARMv7-assembler-and-basel.patch", "9b33cc4ad5d77dba49fb24405a9d68929b00f355d4d1adb1462f25a992beadee"},
        {"0007-JavaScriptCore-restore-the-32-bit-DFG.patch", "a90b437409a2b35ae1f3547fc6250c8c9177771704488db7e84615045aeb5011"},
        {"0008-JavaScriptCore-keep-B3-Air-FTL-and-WebAssembly-build.patch", "a3a7126e6f39016f80abc5d9f18b4b7b0e904208b43d8e493b342d68e614a8f6"},
        {"0009-JavaScriptCore-put-ARMv7-back-into-the-Yarr-JIT.patch", "10a43f6dd774c0d7628ac75a41a02de3e30268d79e102f81b278685d8f8a4025"},
        {"0010-WebCore-platform-draw-lay-out-text-and-load-on-a-201.patch", "378737e127d387bd3c3d2e2cfe179a44c0f38e6e384d938f7920b9ed3de43e1f"},
        {"0011-WebCore-adapt-the-engine-above-the-platform-layer-to.patch", "b55ba582bdbccc3ca12eb32cdfdc5772f790e5f033484237f467a3f55474eaed"},
        {"0012-remove-machine-path-debug-switches-from-the-port.patch", "4ba23ab383001e5862b35796e52c3e35dea7b01a22d8a46c189e34f7e7d985b4"},
        {"0013-make-the-iOS-6-tile-budget-a-constant.patch", "390a8c7f15a2ae9404477d7bb8439d3dbe91160e7419064053dac7299184e06d"},
        {"0014-Paint-colour-correctly-on-a-CoreGraphics-without-lin.patch", "fc14825b9c2162f64f2492260254665f0d15259b4a14ecfe12559a6fb3292c68"},
        {"0015-Load-web-fonts-and-shape-text-on-the-CoreText-of-iOS.patch", "5d3a6be85a623e0fa6060189cc45760a4478433f16d8aa5f44f3697aa0e01dfc"},
        {"0016-Decode-the-image-formats-the-web-serves-within-this-.patch", "867bdcdab94205e9786459fff4a3f3ce61fd8925c2989576513d584b995d27dc"},
        {"0017-Play-media-and-capture-camera-and-microphone-on-AVFo.patch", "e28474037783d240ab35219c7983f381b1c8e1f6ec4c381a1eb131c74b506508"},
        {"0018-Fit-the-engine-to-a-phone-with-512-MB-that-jetsams-a.patch", "b61bddf2dda9bfb04af4e75daaa63de2ff14f2a306d815a1bc6c01cdfe72009f"},
        {"0019-Network-and-storage-the-way-iOS-6-can.patch", "8d7dae5eb02c8926ee51543b92a532eb4917d793262066924518508690f81315"},
        {"0020-Perform-Web-Crypto-through-WebKit-s-OpenSSL-backend.patch", "805222dee2cb8dc1824e958a730ef94401021de68ffd1f9d3d62bcb2e9f3f453"},
        {"0021-WebGL-through-an-ANGLE-backend-on-EAGL.patch", "455af365412010c895c042af36ed7384111ca4a04c6fbd9fbf8d53c9b81b1cf7"},
        {"0022-Scroll-and-tap-the-way-iOS-6-delivers-touches.patch", "79873274530453dbd5d3ef0631b0bf205c4cb288697df117f3846e5195f9b070"},
        {"0023-Serve-Mobile-Safari-as-its-embedder-on-iOS-6.patch", "f43cff85b2046618d55fe16e05dde4a48d7fc09ceae9417fba4f7c576a9bd2a5"},
        {"0024-WebKitLegacy-reinstate-the-WebKit1-API-iOS-links.patch", "0b121a03c296bd8eecf72de8c699dfd47c8f7f978b77e6b779fc7fcc142d6f3c"},
        {"0025-Describe-the-iOS-6-port-in-one-page.patch", "43a1e892e22cc66e7a7082f70df33b9549ffd4e406c79daad21e1df20faa756d"},
        {"0026-Keep-the-webkitglib-2.54-state-these-files-had-in-th.patch", "04ca1d86a133123ffd8652b18474cd715f1cfeae3c942072b173aa8f67190522"},
        {"0027-Keep-the-compiler-the-build-was-configured-with.patch", "0d6c812e9c9eaf311283769e4aa7f40147ec0bab84b7bd3215362c6f1831203d"},
        {"0028-Take-the-XPC-declarations-the-SDK-already-has.patch", "9b895e40b530e592a4fbb468df4b29b8321a967fc89d9537743ec9922f41035e"},
        {"0029-Leave-the-XPC-entitlement-checks-to-an-XPC-target.patch", "749eab4fbebaa225a8c60a22bd5c29b2c197e1d8989c1ac504aab3cc9ec6ceb5"},
        {"0030-Stage-the-WebKit1-headers-the-iOS-sources-import.patch", "60583bcaceb52cbfc7b539237b1f2ad850f478064f7c54881139f754a6e541de"},
        {"0031-Stage-the-WebCore-headers-the-iOS-sources-import-by-.patch", "73d961799769897ca4fada78d9f6cbfd827e83852d0ab7c4dba02d0cc71eaa83"},
        {"0032-Leave-ARKit-to-the-iOS-releases-that-have-it.patch", "9f558d20c08e2e6168ec1a0ad68eb1216e066e07b8cfbc8d05e5a7155f3428ea"},
        {"0033-Set-the-accessibility-importance-only-where-iOS-has-.patch", "7f8b9894fb44b7891f196853b636522b5c0d91f2725e0cf5439fe3ac193b4aa3"},
        {"0034-Archive-the-engine-with-the-libtool-it-names.patch", "417b0cd2f136a705071af3b780d03a13ec283c866fb7a8d58719dfae2184112d"},
        {"0035-Cast-the-CoreLocation-authorization-status-the-SDK-t.patch", "3ebb862bd8ac978addd85af5f8cd99599944f7a37ec1db119b3117dd4f3d11a8"},
        {"0036-Enable-Objective-C-before-the-compile-flags-are-mirr.patch", "0fc082960ddeedcaee4a7657793a6cfd0c9b8988c3f15303046d32c47f3981dc"},
        {"0037-Drop-the-iOS-6-tuning-environment-switches-and-diagn.patch", "24cf830b2885d35d1c2483bcdfe3cd88976df09dd2d9c329799fb922e7ecd7e3"},
        {"0038-Drop-the-iOS-6-tuning-environment-switches-from-WTF.patch", "7311074eaa42e0f05da5be145d9388c0eef521eb62f06bee6f6e6fd2b6f572bd"},
        {"0039-Drop-the-iOS-6-tuning-environment-switches-and-diagn.patch", "5e4a6fb0ae218e667b434b66cb0e500de2a3d62c2daf26e0db6ed9a2c21e75cf"},
        {"0040-Drop-the-iOS-6-diagnostics-and-the-tmp-trace-from-We.patch", "b747a4104505721af74cdf885b9c5a6ed91a44aa9a554900f4680789db57a896"},
        {"0041-Drop-the-always-on-runloop-diagnostic-from-the-iOS-6.patch", "f935b28cb8e0de06d885af5995eaa4fb8b27855bf7b1f09abcb91d02003c8aee"},
        {"0042-Drop-the-always-on-diagnostic-logs-from-the-iOS-6-ho.patch", "57eb985e14065b9a4c2ea579bc68d6849c894e427678b96b6074ef16cc61897b"},
        {"0043-Keep-the-decode-refused-log-free-of-the-page-URL.patch", "acc99c4a8d38456ae1367894356c1cf9d627ceaeeebe88cbc48fa30b0ae48167"},
        {"0044-KeyframeEffectStack-restore-the-weak-effects-snapsho.patch", "04b63edb7b704274e5136eeacf003fbcfb0ba25e405c2835e3985ca23b9c9bb6"},
        {"0045-WTF-keep-the-resident-size-as-the-iOS-6-footprint.patch", "9cb84e5a7e555ac363e0dc30c8b6f6a476d33ab096d99a4a84342d7385769e66"},
        {"0046-WebCore-bound-the-MatchResultCache-on-iOS-6.patch", "7942edc4e94f8dd70fd956507b3add0c0b4d17e74ff3ef32fee7d3ae82e33221"},
        {"0047-WebCore-raise-the-iOS-6-pending-draw-flag-when-a-lay.patch", "b5e7801f69baf4f4d5f1456ab4a623bd84fbc3bfa6a8f467b7e74c70495c0ac4"},
        {"0048-WebCore-keep-the-context-alpha-as-the-drop-shadow-op.patch", "ce8a24d36d9279601c0704e10a3b6d7a5c78b89afa77266d89b50f090b25b4a1"},
        {"0049-WebCore-skip-unconstrained-layer-subtrees-after-scro.patch", "9ece85316a8d27da10ec16d4b13d483c0807a0862d51f7b4a6440a27b3d9e36c"},
        {"0050-WebCore-mark-the-overlap-extent-as-computed-on-every.patch", "f08002e9f6ca231a00d7a379afc2263a76a8b2ebec6c8ce3f22249f29fc9e12c"},
        {"0051-WebCore-restore-the-null-check-of-the-containing-blo.patch", "be41aa8f9ed9ccf09af37aa55953c7913bf26e5682fb5422a3ae009383261824"}}}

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
