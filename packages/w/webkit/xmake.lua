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
        {"0001-Configure-the-Cocoa-port-for-armv7-and-iOS-6-with-CM.patch", "b9f32cb6db836bdddf185ebfba49b8d903eb9eebcecdbd37fdf7c5a1f78df71e"},
        {"0002-bmalloc-carry-the-allocator-variant-a-512-MB-armv7-d.patch", "7e9ce076ef58c3df9c4896ff89f22c86134c897057ab711e30cad5bf4b996f18"},
        {"0003-WTF-run-on-the-libSystem-of-iOS-6-and-on-armv7.patch", "d601a8c4f9b8cca128224206df9fac32e077e8662de1909c9a91e219ec284394"},
        {"0004-JavaScriptCore-restore-the-ARMv7-LLInt-and-offlineas.patch", "e68bf7c79bbec3767d4be3b4e110fc90bc80ea0f3afeac929ad08c57c927b83c"},
        {"0005-JavaScriptCore-carry-the-32-bit-JSValue-and-this-dev.patch", "91ecca3c7b412987b90bee39b0ad30d31e765c66d6116d23fab7c521ff342c9f"},
        {"0006-JavaScriptCore-restore-the-ARMv7-assembler-and-basel.patch", "9509b2eb09023141464e29a1ec0b8e07135231e7823dbb4d05ef30a3ebaa4308"},
        {"0007-JavaScriptCore-restore-the-32-bit-DFG.patch", "9750b42bb448bb5369550fd038afc104b678eb5a8619a52f3cd9e829ae6f876b"},
        {"0008-JavaScriptCore-keep-B3-Air-FTL-and-WebAssembly-build.patch", "84bfb48649dd32dd6cce5bcfd3b84906c01d1ceff706bf68103b75adfe9218e6"},
        {"0009-JavaScriptCore-put-ARMv7-back-into-the-Yarr-JIT.patch", "09ffd99a3ce11b947511b31a0cc0fc4fdb33b9e29f4c9fb65c5c010d7043b2fc"},
        {"0010-WebCore-platform-draw-lay-out-text-and-load-on-a-201.patch", "552ff179ad72fe99f41d41342adfc66d3e216d5b838aaf45b79988a328d55407"},
        {"0011-WebCore-adapt-the-engine-above-the-platform-layer-to.patch", "c4650cb2e9f77dc0acfd4b89915b03e70fe526334a248f50d6a807653f33a102"},
        {"0012-remove-machine-path-debug-switches-from-the-port.patch", "ce0c3ef2a3275a66fef4c251448ae08eced3f245b54036b7bb373be565265f3e"},
        {"0013-make-the-iOS-6-tile-budget-a-constant.patch", "6de6141c2df16ac4a3917d6be2c91480aae376ada638a213fd588c4de0e7fc21"},
        {"0014-Paint-colour-correctly-on-a-CoreGraphics-without-lin.patch", "5821f438f8abb81e258af0fe58c0ed14035a81ec530c735d497d101b9967a38d"},
        {"0015-Load-web-fonts-and-shape-text-on-the-CoreText-of-iOS.patch", "92c2a9b631988182731e1af816a005d5ab25b24d16e3af0ab9a85803c0febcff"},
        {"0016-Decode-the-image-formats-the-web-serves-within-this-.patch", "84d4860c81274320c7f1bf82d439275d14c7ed9d9a161f4428c64b519fd4ef2c"},
        {"0017-Play-media-and-capture-camera-and-microphone-on-AVFo.patch", "3adb4f2099f332e47d499e1fee51c9a8ced51fb766491f62b59f8ddd7575f8e2"},
        {"0018-Fit-the-engine-to-a-phone-with-512-MB-that-jetsams-a.patch", "93281fa46f3a014fd7f42c6c62299c631e6ee96c55eec466ec59e917be0a6aaf"},
        {"0019-Network-and-storage-the-way-iOS-6-can.patch", "bde1a0525a0e7cf581a8efb2bfb0d07ecc9434508d07e0f6ecfe5d4f236628a4"},
        {"0020-Perform-Web-Crypto-through-WebKit-s-OpenSSL-backend.patch", "11ff766c74bc5c47a0823955470375d48e50402bd37be0b88a7f8d0f03e8cba9"},
        {"0021-WebGL-through-an-ANGLE-backend-on-EAGL.patch", "7604ea14fa87d24fc516652ef441ff3f8d57220278f4b8d823fef604fbb2aff1"},
        {"0022-Scroll-and-tap-the-way-iOS-6-delivers-touches.patch", "ae8409e35bcd9e8c8bf6e93c3ddb563a7160fce6723e30dfb66aad9b10c04ca0"},
        {"0023-Serve-Mobile-Safari-as-its-embedder-on-iOS-6.patch", "26ed47403a9df95cafc6ccc7ccfdeb52b91d8d3cfd4a8873129db91cfd0b163f"},
        {"0024-WebKitLegacy-reinstate-the-WebKit1-API-iOS-links.patch", "3ee4ab6226eb6003bb9b39e1cacb1a7274f6e6de2a227d8f7db155ae7275d90d"},
        {"0025-Describe-the-iOS-6-port-in-one-page.patch", "5ac857f8d0d0ff3f0c5244fba6c1e8e5170634b0f6aa22d82f786d82d9070699"},
        {"0026-Keep-the-webkitglib-2.54-state-these-files-had-in-th.patch", "e008b818c0dbbc0fa6ebde8d460212a90a1a25eac0347bf7c39e72f4dec03261"},
        {"0027-Keep-the-compiler-the-build-was-configured-with.patch", "8a010557877ae09df0e1c653d7dbfff35377c1868f6d6c3902da67292f344ee2"},
        {"0028-Take-the-XPC-declarations-the-SDK-already-has.patch", "d66069cd38d74e345d630db45127c4041e13f74ec4a98f1d135eeec70f754b5f"},
        {"0029-Leave-the-XPC-entitlement-checks-to-an-XPC-target.patch", "21130fa71d5faea02de5809191e21da8ccc0b95b882d4080cc12afcf37c82fd1"},
        {"0030-Stage-the-WebKit1-headers-the-iOS-sources-import.patch", "e771a3d1ca5ea20fd2e8b3fc2d506f15209ba6de7fd964148f62c3e4b8bfa891"},
        {"0031-Stage-the-WebCore-headers-the-iOS-sources-import-by-.patch", "ef3c3f7eccaa9fdd8e47b3c39cc56ad11775911797eed8f67e89037db3038694"},
        {"0032-Leave-ARKit-to-the-iOS-releases-that-have-it.patch", "01a8da6b1aff079f9c7661512e5734a4c927a0143c2b75beb6865973b21d14d6"},
        {"0033-Set-the-accessibility-importance-only-where-iOS-has-.patch", "dd3db893132746d6df0f15fc3c3f11f65d34d721287fdf745a09870fde6477cb"},
        {"0034-Archive-the-engine-with-the-libtool-it-names.patch", "9f71b17008c3ffe037b0a7adfe473d11acbf5b1cd7df822699bdc8fcce87c2bf"},
        {"0035-Cast-the-CoreLocation-authorization-status-the-SDK-t.patch", "07b55ba6d3cb795a222c529b6f09d6bb9f73cf8d507766f18c0f07fcd28301ba"},
        {"0036-Enable-Objective-C-before-the-compile-flags-are-mirr.patch", "19930e58904ff82aeee170a23316ccabdb088f8b6fccd53b111b0acfa76f8384"},
        {"0037-Drop-the-iOS-6-tuning-environment-switches-and-diagn.patch", "78d9368861f539aa806d635fdb672a02266d387150390d775b2523bb09f80441"},
        {"0038-Drop-the-iOS-6-tuning-environment-switches-from-WTF.patch", "86a45695f2f4633c6ff437b832130812e895d0539c11dfae936eb17ba1a41ab1"},
        {"0039-Drop-the-iOS-6-tuning-environment-switches-and-diagn.patch", "1dcbf67baa94307d0769f18f6fe5be1c6be42375c2c54a7f82fe44271939be30"},
        {"0040-Drop-the-iOS-6-diagnostics-and-the-tmp-trace-from-We.patch", "b20fa0a3afd364deb781f0721789c039b0e76470434e093cc28c0e09b82afe96"},
        {"0041-Drop-the-always-on-runloop-diagnostic-from-the-iOS-6.patch", "dbc54d1f2044692bd353955fd6c493b666045e4612d2f8e06b27e030f0a48842"},
        {"0042-Drop-the-always-on-diagnostic-logs-from-the-iOS-6-ho.patch", "47111878599b8022a5b92b3e008a4e8cf8eea3a5803317111c71633100f302a9"},
        {"0043-Keep-the-decode-refused-log-free-of-the-page-URL.patch", "408257cad46fdc514780d1466723352d9177559d4fca2879e3edc86a9053d44e"},
        {"0044-KeyframeEffectStack-restore-the-weak-effects-snapsho.patch", "9cd3995928bac3c87a50bdf92ccd6496c6874d7e637a986fd8d285da9e3035a9"},
        {"0045-WTF-keep-the-resident-size-as-the-iOS-6-footprint.patch", "d235ebf42fe5a7b4a5056f6311d74cf9939a37e049c78211d1b417f3cfe2b520"},
        {"0046-WebCore-bound-the-MatchResultCache-on-iOS-6.patch", "be1c332a3dddf06c45cba07dcc6d2bfde3bc59d6a5efb11a068977fc6285f3cd"},
        {"0047-WebCore-raise-the-iOS-6-pending-draw-flag-when-a-lay.patch", "890823680242bffa21d407586658c5d1465494057728af29e9150a9322721770"},
        {"0048-WebCore-keep-the-context-alpha-as-the-drop-shadow-op.patch", "ce7e17246a7c7e46d78d938a03dec787a0a54a9135532231c75108736ee2caf0"},
        {"0049-WebCore-skip-unconstrained-layer-subtrees-after-scro.patch", "133534b56090bf44ff90646fdb0a4332186e9b3f393eaecfd7f04a2cab251d45"},
        {"0050-WebCore-mark-the-overlap-extent-as-computed-on-every.patch", "ef7109e8814ef3df35ea90c5f9971467340af63efe2ec4b65b1294b0dde1c724"},
        {"0051-WebCore-restore-the-null-check-of-the-containing-blo.patch", "717f36e6d528f4261f6b57154bfb2104096f3768c7b4d69c60cf48548215b1e8"},
        {"0052-WebCore-guard-the-iOS-6-overflow-scroll-and-containi.patch", "5d03d8a9565af0a919bac9bf57734f735900b1ed4bbcd0b9f53418e148ce5b98"},
        {"0053-WebCore-return-early-from-updateObservations-when-no.patch", "83048fc70dcb29c7bb156efec1d76625c034b608a56bb419efd932f0bba7ba86"},
        {"0054-WebCore-assert-that-site-isolation-stays-off-on-iOS-.patch", "294c8dcafd9663de507cd7fb531fdb6f6efbebc58af2337598d723880d24d24d"},
        {"0055-WebCore-skip-the-layout-dependent-reposition-of-a-po.patch", "e5e988f92b1de12f7945ac7ae75be51006f95377fc01397f3250447ec3372af0"},
        {"0056-WebCore-restore-the-port-s-scrollbar-affected-sizes-.patch", "6185aa6ea087df1f0c1019d72f271e3d4c6ea55339adb0ef40ede070269ce224"},
        {"0057-WebCore-keep-floats-of-an-empty-block-that-avoids-fl.patch", "b3aa88b574d14d5f1d2f11df26bd5191590a8e58ee20b6365c96788c285073bc"},
        {"0058-WebCore-hold-the-cached-image-across-the-paint-accou.patch", "fd04ed18ad2e99b37fc1cc187cd60f45baa81c909273d5d39e44e06e27369e92"},
        {"0059-WebCore-keep-four-inline-original-properties-per-mat.patch", "d0a9de667b37b872214f5c333f6c337b04fbdaefd84586a49e35a8e8d4b73614"}}}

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
