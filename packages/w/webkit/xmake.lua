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
        {"0001-Configure-the-Cocoa-port-for-armv7-and-iOS-6-with-CM.patch", "b6f2629021dcc9d95d9700e4c30b101355f36a3e87e434a03729c1f552d2b53e"},
        {"0002-bmalloc-carry-the-allocator-variant-a-512-MB-armv7-d.patch", "cc871d2dfe2a85f8dc3b5eb2be86a5984c23103e2fc70a8864313c756c0b736e"},
        {"0003-WTF-run-on-the-libSystem-of-iOS-6-and-on-armv7.patch", "ff710da6a109c5731ad05170222e730f511af3d228e365c9a9769a7c55337e22"},
        {"0004-JavaScriptCore-restore-the-ARMv7-LLInt-and-offlineas.patch", "b94498cc3fb641eefef39d9c92dc25fa7d1ccf47df12346530a379137f3ae831"},
        {"0005-JavaScriptCore-carry-the-32-bit-JSValue-and-this-dev.patch", "ccab193732495b47df54d3ff08f4d988f9417a9897b780db156e54c4bcf6331d"},
        {"0006-JavaScriptCore-restore-the-ARMv7-assembler-and-basel.patch", "85e9f40831b5ac6628c5e2d7cba89193982af63c2544d8faf7a13949333a633b"},
        {"0007-JavaScriptCore-restore-the-32-bit-DFG.patch", "0d3d62018f3075ae675e8a36dd5c7faa7e524f84edf0032f2f34640690958c15"},
        {"0008-JavaScriptCore-keep-B3-Air-FTL-and-WebAssembly-build.patch", "f702050531099e6a7a7f628a46f808c90f7bc1166169f4a49368875f59d8cb9e"},
        {"0009-JavaScriptCore-put-ARMv7-back-into-the-Yarr-JIT.patch", "548c15bf4d6ac8d0ac90608230fa06fbbb72ec92f306e2629b3d76280fe7616a"},
        {"0010-WebCore-platform-draw-lay-out-text-and-load-on-a-201.patch", "a223a44f6fa5b6987e74c669035e38d0103ce65ac2d65e05b1f8267c7f2325fb"},
        {"0011-WebCore-adapt-the-engine-above-the-platform-layer-to.patch", "099f194257e458529a20b61b25dcc28af197435908f6ffa6bc30ab8060609c92"},
        {"0012-remove-machine-path-debug-switches-from-the-port.patch", "1ee429ad80e3fa5cf24d2f9102568e8c70ac52e6ac1917398f7880c3c6aad38a"},
        {"0013-make-the-iOS-6-tile-budget-a-constant.patch", "aeb966fad4e0b7657d6fdc05c6dc8159e5e0df51ecef0350e8751103b1da920c"},
        {"0014-Paint-colour-correctly-on-a-CoreGraphics-without-lin.patch", "cc5f3955c77fc694dafd0100275791eab7abb4e077ec99d1fd83d45aace865e4"},
        {"0015-Load-web-fonts-and-shape-text-on-the-CoreText-of-iOS.patch", "8b11f28ca680bd129ad1e66b99fb570271182a13b5ddfddd353dd9a2269a7f55"},
        {"0016-Decode-the-image-formats-the-web-serves-within-this-.patch", "ca503ac03cb0b5888b8b7d20a66cdc3de50c6d93b6df4d43a9064e39c999cc55"},
        {"0017-Play-media-and-capture-camera-and-microphone-on-AVFo.patch", "0f2b49436771142eec7dbfe3de89a09d0e86908a759e3e55926a710659cfa4cf"},
        {"0018-Fit-the-engine-to-a-phone-with-512-MB-that-jetsams-a.patch", "74a78761ff2e781ca12e2e8fbc5093b77f7c39d39ca2e598b7c78fbf3672f2d5"},
        {"0019-Network-and-storage-the-way-iOS-6-can.patch", "f4afcbbfe359625f6a3b97008af1bb2307e9213e00012983eb3c306e7f854d85"},
        {"0020-Perform-Web-Crypto-through-WebKit-s-OpenSSL-backend.patch", "cbd79bbd9f0acb6c6c81d2205ee6f9c64ad292a07d859788cb2bcf2fa79ee56c"},
        {"0021-WebGL-through-an-ANGLE-backend-on-EAGL.patch", "8fcd321b827226ae681f35132f022d8f382b3e1371a3f2bb7c88cbd183807641"},
        {"0022-Scroll-and-tap-the-way-iOS-6-delivers-touches.patch", "3e1b9ced4d10a1ace66464f6808662230ccfa7b7e71f14bce465d76db4090e69"},
        {"0023-Serve-Mobile-Safari-as-its-embedder-on-iOS-6.patch", "65c72dc37e231f5e578eb6213724a823e0fa7e88ecac621a5d554f7de4f3dd47"},
        {"0024-WebKitLegacy-reinstate-the-WebKit1-API-iOS-links.patch", "5bcf8c4c70f02be47390854bad6aaf2ec4efbdd7d549e6bfcd1203157b86eb4a"},
        {"0025-Describe-the-iOS-6-port-in-one-page.patch", "9a55ea6731f9d223997aa61954ce35d62bd6f7cdbc830ca1b8e1265d4fa3c859"},
        {"0026-Keep-the-webkitglib-2.54-state-these-files-had-in-th.patch", "ddc637aed0e2359e29a97946d1aabd2f8e819ccd114dbfcef831cf36cb5d37c8"},
        {"0027-Keep-the-compiler-the-build-was-configured-with.patch", "53c7859aa373ecba0f6199c5b6f3efd7f1f8135b1452ace4564113f4b338319f"},
        {"0028-Take-the-XPC-declarations-the-SDK-already-has.patch", "ef62d1e15773f6ab186e17e23e70a37df067ed57e5d7dde2ef459d4e4ec3f934"},
        {"0029-Leave-the-XPC-entitlement-checks-to-an-XPC-target.patch", "9c129d47d1895194e4066dbdbc5beda2cf0aff605ad8c08e30519e77995242ff"},
        {"0030-Stage-the-WebKit1-headers-the-iOS-sources-import.patch", "bd36139a642ccb9b51db7244e0fa1a8eba95254e3e75305715c6c58413a3e6e2"},
        {"0031-Stage-the-WebCore-headers-the-iOS-sources-import-by-.patch", "b8a4baf287b30c8e9257a35aca6c4c6521ff1ae85b522ed24a4002de636c6e8a"},
        {"0032-Leave-ARKit-to-the-iOS-releases-that-have-it.patch", "3ced06e77fa1cfe4ebfacfd45d50592dab1e08c2199f933c4a2246487e809ee7"},
        {"0033-Set-the-accessibility-importance-only-where-iOS-has-.patch", "53b03c6b0d69bedffbf624ce1b54dcb8ec9eb73114dca43da24779153764a379"},
        {"0034-Archive-the-engine-with-the-libtool-it-names.patch", "9aa113d4568432c665137b9903f64426abc8964e6288081ddab33a31f4dc2129"},
        {"0035-Cast-the-CoreLocation-authorization-status-the-SDK-t.patch", "529bb43c5cce3d27360adc6f8e29491d86f273397eff84763d87fff6eb51df14"},
        {"0036-Enable-Objective-C-before-the-compile-flags-are-mirr.patch", "74a50371b400d70ab4c65313f57b4ff38613d8bb2c59a3694064c4958e970e02"},
        {"0037-Drop-the-iOS-6-tuning-environment-switches-and-diagn.patch", "854af55876da0ae54d2b4ad5695794ed0d8b85af3446ace19c765d4898b5710e"},
        {"0038-Drop-the-iOS-6-tuning-environment-switches-from-WTF.patch", "7b4f15fa3e27254c7197b23af9774884f5c45958cf36e5be93bf1106c01760f4"},
        {"0039-Drop-the-iOS-6-tuning-environment-switches-and-diagn.patch", "de88a5453afdbba43775e54c71dca418aa0691cf5593c53a5e978aeb94b28875"},
        {"0040-Drop-the-iOS-6-diagnostics-and-the-tmp-trace-from-We.patch", "5619ec76a87b6b927318334256a4c4039b0cfbc743fb156d391edaa565802e48"},
        {"0041-Drop-the-always-on-runloop-diagnostic-from-the-iOS-6.patch", "fff6633d66d762a7351429790894ebb8a9d3392446b192665e1c967c52b7485a"},
        {"0042-Drop-the-always-on-diagnostic-logs-from-the-iOS-6-ho.patch", "4ee4eade04a080dbb4b2d3c0e7f23ed9e14b927a6f16ef77e4b5b1935fac06fb"},
        {"0043-Keep-the-decode-refused-log-free-of-the-page-URL.patch", "6322a4d74781cd3a68e4f71861a3b8687213bbbb9d7fced5c61a3654aa927031"},
        {"0044-KeyframeEffectStack-restore-the-weak-effects-snapsho.patch", "92d7336cd3166becb239809b9f592fc0ecdc64ad8b28315d1be8407f7df8837c"},
        {"0045-WTF-keep-the-resident-size-as-the-iOS-6-footprint.patch", "8e5b8e9d9a5d8a451c8cc1d1d98dc212af4ac8cedabcf0fe4675de8c85654f67"},
        {"0046-WebCore-bound-the-MatchResultCache-on-iOS-6.patch", "73ae5487f01c54b520a89f4ace6dfcca696ec945a5822a24e4cc16f538bbf18e"},
        {"0047-WebCore-raise-the-iOS-6-pending-draw-flag-when-a-lay.patch", "3efaaf6f4c87d33dbf4b28d9d699bb7e8d1ed0cb47b92d30df4ca8725fe8bc1a"},
        {"0048-WebCore-keep-the-context-alpha-as-the-drop-shadow-op.patch", "17763851578d12df8cc9e2d94430372e12b9c9065bfc7efeb666f925309d3170"},
        {"0049-WebCore-skip-unconstrained-layer-subtrees-after-scro.patch", "55aceb5efd5e091531f8128b9ac835b338d5236fed4238ae852a2e1a542eaf8f"},
        {"0050-WebCore-mark-the-overlap-extent-as-computed-on-every.patch", "a47620585691889c3dfc7412cbcd6063587a734028cd462bb1c49c94ea4826cf"},
        {"0051-WebCore-restore-the-null-check-of-the-containing-blo.patch", "599d6276093adba42490cbb353e7de3e8a114fc739934ec3514ee5a5f52f42bc"},
        {"0052-WebCore-guard-the-iOS-6-overflow-scroll-and-containi.patch", "35d5023b3b6d7df10c548164c858e74f2a21c33d1e0820a4e75a1ee644b4f859"}}}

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
