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
        {"0001-Configure-the-Cocoa-port-for-armv7-and-iOS-6-with-CM.patch", "94bf6427f27f33c9fdc9459ae4bdbdf59618a5c1e2faa32e40b356d42e8ee18e"},
        {"0002-bmalloc-carry-the-allocator-variant-a-512-MB-armv7-d.patch", "1dc033cc456e3875500f1db1872255e562e7b9b517501214359fcbb8ea070100"},
        {"0003-WTF-run-on-the-libSystem-of-iOS-6-and-on-armv7.patch", "0aae67210c74a8fcbd4077258dbe78de57c2d268db3e68848ccce637ceff1267"},
        {"0004-JavaScriptCore-restore-the-ARMv7-LLInt-and-offlineas.patch", "63b86f9485e6684a4aebaf3fcf1aff2953e47f2fddafb15b5487f2c995f44d04"},
        {"0005-JavaScriptCore-carry-the-32-bit-JSValue-and-this-dev.patch", "373cb10de749273f22db0324e39950f5e08fa519440546343926e9ff25499713"},
        {"0006-JavaScriptCore-restore-the-ARMv7-assembler-and-basel.patch", "a86d6d3596c573f363b5dcc6d2d74bbd6dba3cdea30bfca94ecf8f7a44feaeaa"},
        {"0007-JavaScriptCore-restore-the-32-bit-DFG.patch", "322ab4ef1838557671a91a649cdd4f8d02e7f1c2e5c73ed2e5ccbcb9af76ee90"},
        {"0008-JavaScriptCore-keep-B3-Air-FTL-and-WebAssembly-build.patch", "4febddad173dbbe36f748a67e9fed50360dd1f79aa6d757eeeca81c14be056ad"},
        {"0009-JavaScriptCore-put-ARMv7-back-into-the-Yarr-JIT.patch", "63cb205980ef48ad775df7f3eeb22038ee186acc998424be804f5a855ce8893c"},
        {"0010-WebCore-platform-draw-lay-out-text-and-load-on-a-201.patch", "1caa33664863173a44e93935fc92fa56878343c31bcd67bef72945082783ed63"},
        {"0011-WebCore-adapt-the-engine-above-the-platform-layer-to.patch", "6962ecd1411677710ad64c93a98524dd09ee289394c25c5cd3f2cb8998e07d2c"},
        {"0012-remove-machine-path-debug-switches-from-the-port.patch", "282487791d3027938e1421886944b9d0004f2b67cd3f1c1ab88779d41a2ccc48"},
        {"0013-make-the-iOS-6-tile-budget-a-constant.patch", "9a6cde1032a51f8ca1dc3c89e9d64d2fe26bd535156dee19fdfe1f0cc3e36705"},
        {"0014-Paint-colour-correctly-on-a-CoreGraphics-without-lin.patch", "60b4a39bb3ac5a94e2e2662186388355163f7723df97f4078c8be7450e940743"},
        {"0015-Load-web-fonts-and-shape-text-on-the-CoreText-of-iOS.patch", "fa88c1181680f03dc50d83705d5e741e30de6bc6d9509f4386f673cdcb0731a3"},
        {"0016-Decode-the-image-formats-the-web-serves-within-this-.patch", "fd8fa278b27a842d624f1c3c673ea18d9d2ae30298fbcc5ff16d0b0e7db9d6c0"},
        {"0017-Play-media-and-capture-camera-and-microphone-on-AVFo.patch", "9d79f55f532fee8d4a3576f4e8bf013c8f5814082161ecc0d60a1cf10d03373b"},
        {"0018-Fit-the-engine-to-a-phone-with-512-MB-that-jetsams-a.patch", "bf9144c2d8bd354199f0c1e1eb930257f9cf014e77784750a39a8186e92e7a9d"},
        {"0019-Network-and-storage-the-way-iOS-6-can.patch", "6fc9161efc9174f2dbbc30c1bb05e642bb67a9203d3581403bbc61e1170d87d6"},
        {"0020-Perform-Web-Crypto-through-WebKit-s-OpenSSL-backend.patch", "e73fe194ff8f52fcbc801778337b5921f9761f22fe7056f15d1fca3e67189db3"},
        {"0021-WebGL-through-an-ANGLE-backend-on-EAGL.patch", "5e98fa1f6c0409c7791f40edb53cff00810b4c8007796ea7656d448d645e1019"},
        {"0022-Scroll-and-tap-the-way-iOS-6-delivers-touches.patch", "ffc5fc76b4d59cded82a08b1ed70998e94144ef03202f1a1e8cfb0c725e2ddb3"},
        {"0023-Serve-Mobile-Safari-as-its-embedder-on-iOS-6.patch", "1009559a4afc8b97bdd926601a508e39ddd671149af59c90272821437da5c105"},
        {"0024-WebKitLegacy-reinstate-the-WebKit1-API-iOS-links.patch", "8b7e753ee03d95acc065179b4876b685f2fc19962ad3707dca1a00ff9d2b20d8"},
        {"0025-Describe-the-iOS-6-port-in-one-page.patch", "7728353dc4890c4829bea1123eb61889ab6e0c050fa660a7c783bb6064975c4f"},
        {"0026-Keep-the-webkitglib-2.54-state-these-files-had-in-th.patch", "8f5bd7324c41fb526bbdf1d08ed35242a5484ddcc72e374157ef4ff4fe971884"},
        {"0027-Keep-the-compiler-the-build-was-configured-with.patch", "7db894ae944bd7ac4e725eaa59997c91dfcf27f9bf1474974bdd259b0ac8c021"},
        {"0028-Take-the-XPC-declarations-the-SDK-already-has.patch", "ee1fb7fee5f09cd598d4d5501a01e9b075c8e6d4f8ddfa33a42855fe78e48e1e"},
        {"0029-Leave-the-XPC-entitlement-checks-to-an-XPC-target.patch", "56f167bfb20955a4ca93fb42ca22607697601c36ede2b0f2ecf98bcdf2217a76"},
        {"0030-Stage-the-WebKit1-headers-the-iOS-sources-import.patch", "d58d19d6354121244002fc965cf6405dcf289f5e7541cc244b5ece428853cbde"},
        {"0031-Stage-the-WebCore-headers-the-iOS-sources-import-by-.patch", "43642fcffc89fa5e024085c28f230788f382e6d98fd9632762cb7a8309e1774f"},
        {"0032-Leave-ARKit-to-the-iOS-releases-that-have-it.patch", "4699f8dbbcd7ddeda867a6fd510df1d2f1210e7a359bcac53d03c824cd7373ea"},
        {"0033-Set-the-accessibility-importance-only-where-iOS-has-.patch", "c633f7d93c8b2873d0c6f5d40a10e2807167954a3a4266e178791130210a306b"},
        {"0034-Archive-the-engine-with-the-libtool-it-names.patch", "d00050d24aefc39f83f03bf167e8ced4b5ff297bee55e9f25840bb9d371e9c9f"},
        {"0035-Cast-the-CoreLocation-authorization-status-the-SDK-t.patch", "b57ef65b5081bbccb1362d1ff9968c3e49b394e92f747ea6b24110753e2c9673"},
        {"0036-Enable-Objective-C-before-the-compile-flags-are-mirr.patch", "1aa4fe90de66eb9a76106220a7eed36d7ef6f65094cff48f2c018d6b535f7204"},
        {"0037-Drop-the-iOS-6-tuning-environment-switches-and-diagn.patch", "92e8f2306f1c672bf18d92d1663c2b50280872c8822122adfc9b42ad74345043"},
        {"0038-Drop-the-iOS-6-tuning-environment-switches-from-WTF.patch", "50bb7c64489212311b90a6a8297c8e14c826fca5a6e28cbd1dcd9033da27e588"},
        {"0039-Drop-the-iOS-6-tuning-environment-switches-and-diagn.patch", "7134c39a0cec79285c115b1e9c6377582955d6ddc6c371c6c81c3bf01caeec39"},
        {"0040-Drop-the-iOS-6-diagnostics-and-the-tmp-trace-from-We.patch", "19e6532f374258a92e7db177ed7db9fc8c78d5fdb99bbe4ca0a2418fa7a9377f"},
        {"0041-Drop-the-always-on-runloop-diagnostic-from-the-iOS-6.patch", "3a15e200222528cc2c9e8cddc32a737347bdc886f443b1b34dca3308af6135d9"},
        {"0042-Drop-the-always-on-diagnostic-logs-from-the-iOS-6-ho.patch", "1d6d14d44a2d7c73025352c4892ba55996362034755421ffaf12939018b80894"},
        {"0043-Keep-the-decode-refused-log-free-of-the-page-URL.patch", "86ae37ad22a8efc92764350df9b5c4e14f0b91cbd2779db6adcfe5b1a4a58ebb"},
        {"0044-KeyframeEffectStack-restore-the-weak-effects-snapsho.patch", "ac99eacb4aa57ac914937879c82a95e4ea2ff7ca9e5be6c422d460bbab11a4ff"},
        {"0045-WTF-keep-the-resident-size-as-the-iOS-6-footprint.patch", "7c1d2c8550ef17462f2c3342d111f926e85f465373bdef20d2e6c099c148441c"},
        {"0046-WebCore-bound-the-MatchResultCache-on-iOS-6.patch", "7d109fe0369216036f2acd0f888c174d04e84bdac278ddea7eae9bb2d5bab085"},
        {"0047-WebCore-raise-the-iOS-6-pending-draw-flag-when-a-lay.patch", "5138daeaf0a5d4baf5551f702dd8e79fcea7218336e9b49b676095b2ab28666f"},
        {"0048-WebCore-keep-the-context-alpha-as-the-drop-shadow-op.patch", "b8157b55c4a51a24e9de9effe029a0605dfedb590a89bd442eb45077d980e980"},
        {"0049-WebCore-skip-unconstrained-layer-subtrees-after-scro.patch", "8b4bfe57c4234dcfad8318f57756a34ecc38744210d5cf9105175c939aa25e59"},
        {"0050-WebCore-mark-the-overlap-extent-as-computed-on-every.patch", "6c7fac2176dc47db1430e50b0774b626fae7307f724d9e815fd179f73dd6732e"},
        {"0051-WebCore-restore-the-null-check-of-the-containing-blo.patch", "e4a3ec45730eaece6b8def2e79a3ed58779377e5f279bf13ceb27063631a17a1"},
        {"0052-WebCore-guard-the-iOS-6-overflow-scroll-and-containi.patch", "3cde203d3f176feff258800492838188faac43d9dd97799a672ca57bd5693e53"},
        {"0053-WebCore-return-early-from-updateObservations-when-no.patch", "aff510e6156386b919d0bf6b82ca879ec86d64928e3643cea13fa8214d81246f"},
        {"0054-WebCore-assert-that-site-isolation-stays-off-on-iOS-.patch", "6e56c8f4ff15a89189cbff60b2892a3786b0f2c7151b4abc59e514d5ea8f0e41"},
        {"0055-WebCore-skip-the-layout-dependent-reposition-of-a-po.patch", "e268bb73fc655b114a9b2b088a7ef564392924aea52f01cb4181b33763b22ebf"},
        {"0056-WebCore-restore-the-port-s-scrollbar-affected-sizes-.patch", "c0a2976b11bc5879188f6bf69024dc489d6bb3ec4e8663a6115e262e621682e6"},
        {"0057-WebCore-keep-floats-of-an-empty-block-that-avoids-fl.patch", "5da3c3f451c88382abf907f78434d7b0fe161a625b0ec87d57e623d37bbe3784"},
        {"0058-WebCore-hold-the-cached-image-across-the-paint-accou.patch", "94cff74269084540ff0103b5ff85c55502dcb38ab5d9933ea83d8d9c7cb25c9a"},
        {"0059-WebCore-keep-four-inline-original-properties-per-mat.patch", "749f774499177e0cd715ef3eac6daaa1dc69fa090223599e6c04cc26a4aa867b"},
        {"0060-WebCore-declare-the-layout-context-once-in-layoutBlo.patch", "06e572e6d38297d3655c524d53c8fac120994a9568ad9b8f88f7c44ab2c70f1b"},
        {"0061-WebCore-rebuild-the-placed-floats-of-an-empty-block-.patch", "1edac8af526311e9e89a1cc76533af87aea131fc206d55f93fa8772742bf1f94"},
        {"0062-WebCore-keep-the-inline-original-properties-of-the-m.patch", "91badf982ce55a91af351ff3b66b164d85b3178ad6453573b131c9e2b03fa53a"},
        {"0063-WebCore-drop-the-early-return-from-updateObservation.patch", "6fcc3cf139d86ac34a24801276f50b0f92202147e0e0d46c4209032ac6897b45"},
        {"0064-WebCore-keep-the-iOS-6-scrollbar-affected-sizes-of-a.patch", "be9ac6d1d18e51657078897f9b6906bc49117f8ed06adc88f83863706d3b6d5a"},
        {"0065-WebCore-hold-the-cached-image-across-the-paint-accou.patch", "6eec2af1e1ed6651589f6e6132850db9ecd801bf14d1e54cf9b362822d1330cb"}}}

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
