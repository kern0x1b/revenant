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
        {"0001-Configure-the-Cocoa-port-for-armv7-and-iOS-6-with-CM.patch", "e698b1774531c9b4d1b91674d435a7f6a398e8df4d2e3ef9a0551d091467f5c2"},
        {"0002-bmalloc-carry-the-allocator-variant-a-512-MB-armv7-d.patch", "6804f8608f8c793736f399ca688c4c78372a919e5cdefe32cffb0b0056970073"},
        {"0003-WTF-run-on-the-libSystem-of-iOS-6-and-on-armv7.patch", "99e65444b0eb69693174fdf5dc03beedb901b2a5872a7706896130884d228677"},
        {"0004-JavaScriptCore-restore-the-ARMv7-LLInt-and-offlineas.patch", "b75b6e78f9b4db35704553668e5a9e5f54d5885c5faba3f39cd12de87eec9dca"},
        {"0005-JavaScriptCore-carry-the-32-bit-JSValue-and-this-dev.patch", "6c19be1ec603d663d25b4cc1bba4e30c79d0ad17ecc99cfb79f5aa565ba65d7f"},
        {"0006-JavaScriptCore-restore-the-ARMv7-assembler-and-basel.patch", "f9ac2b9bbc98babc9a56420c6996714881008402532ff4f4a48f61121e28887d"},
        {"0007-JavaScriptCore-restore-the-32-bit-DFG.patch", "cd65ffed8b1217656bea6d3e489897a6f34a8b54920f814d0af706e7e6ea10bb"},
        {"0008-JavaScriptCore-keep-B3-Air-FTL-and-WebAssembly-build.patch", "340dc1095c3989d00f52cc88d2bc8c542707564fd6f1d7eda03e39b2cc7cdfcc"},
        {"0009-JavaScriptCore-put-ARMv7-back-into-the-Yarr-JIT.patch", "58413cf0ec089d50462ffbe4957852ab2d962914b03bac51ae3f862694dc9f7f"},
        {"0010-WebCore-platform-draw-lay-out-text-and-load-on-a-201.patch", "dab314a2c201faf48ccfc2bafee28cd6d5837602c41befd39fa0196d836d8f01"},
        {"0011-WebCore-adapt-the-engine-above-the-platform-layer-to.patch", "2e9d7554a39d71dd3239d68164ff65f51e05eb6c90bf10852b3c1d5999de852e"},
        {"0012-remove-machine-path-debug-switches-from-the-port.patch", "24caef04271d7ccd2a67711e1b8186977d664bc5f008c7de6c05e70eec1fcb94"},
        {"0013-make-the-iOS-6-tile-budget-a-constant.patch", "fb1d86f3d1ff35470c402da3ab58353e34422ab38630c2626da35a6c2128e0da"},
        {"0014-Paint-colour-correctly-on-a-CoreGraphics-without-lin.patch", "5b7908c4d877f904464808c4afa02dadeacfe09db311be06199a4e4478270d85"},
        {"0015-Load-web-fonts-and-shape-text-on-the-CoreText-of-iOS.patch", "9dfced4766c11d6b97b4317e53711b199fd78bd59f215eedd6524682b9229d25"},
        {"0016-Decode-the-image-formats-the-web-serves-within-this-.patch", "2879636d927f3d6d42e3bf8bed1be4072526bf2952a02789080843d83d843e0b"},
        {"0017-Play-media-and-capture-camera-and-microphone-on-AVFo.patch", "cf3adc399e23b406ee8902bc17e50562954400b52db70c5f3be2ee328ec8e569"},
        {"0018-Fit-the-engine-to-a-phone-with-512-MB-that-jetsams-a.patch", "eadd0639053e694fd21890f7520a6ecd0109c668a990aee3d9dc6947463ea41c"},
        {"0019-Network-and-storage-the-way-iOS-6-can.patch", "44bde79b651b7b8d9e30b0979f19c140a35aff2f09627c71efef2801679aa99f"},
        {"0020-Perform-Web-Crypto-through-WebKit-s-OpenSSL-backend.patch", "ae5802fa79c9e9b53ab780de3099383b7dd127490ef5cc4c7cb3e71c5e5bac77"},
        {"0021-WebGL-through-an-ANGLE-backend-on-EAGL.patch", "4197e5f41d868341a7b812261018e975af10de4f3dd90e2f7ddd763e2466adfe"},
        {"0022-Scroll-and-tap-the-way-iOS-6-delivers-touches.patch", "dd67b8a765fea48c01204e46f893d35b17a2fb1384d4a10d8e824e94abc9262e"},
        {"0023-Serve-Mobile-Safari-as-its-embedder-on-iOS-6.patch", "206e2be6969945e63b18f46749273fdb1caa155f398a91f241a8e840b3c8259d"},
        {"0024-WebKitLegacy-reinstate-the-WebKit1-API-iOS-links.patch", "212c49768389a86ed26e01b2c40a333acd9dfa698b772adf453ba5e43ff4c4f3"},
        {"0025-Describe-the-iOS-6-port-in-one-page.patch", "8150f6fd082c50ad8624a29bd9da509b832fa3cc94846863438032d11016d173"},
        {"0026-Keep-the-webkitglib-2.54-state-these-files-had-in-th.patch", "ed31637b801e1977d43de0242f44bf2670b417b5d7f076ab638ac72c06be088b"},
        {"0027-Keep-the-compiler-the-build-was-configured-with.patch", "cd45fc11a8554539cf154fd17df173947899ae2eeae5dd76dd612bee30e607c4"},
        {"0028-Take-the-XPC-declarations-the-SDK-already-has.patch", "bafd6376e9873ca99157c6c2838b15730acc468b81d4da889c23685e279869a4"},
        {"0029-Leave-the-XPC-entitlement-checks-to-an-XPC-target.patch", "47420af58349b7a9e3467e7e42157bd3a828398c13d65828f9217e95bb7aece6"},
        {"0030-Stage-the-WebKit1-headers-the-iOS-sources-import.patch", "145f8e1a0bfa117eb7b9216fa93521fe6d30e37588b199c08b569fdaf4b735cd"},
        {"0031-Stage-the-WebCore-headers-the-iOS-sources-import-by-.patch", "7e1f3b55ec3a737b187b7589fe8e829a01161e3e1cea49e779c11ead9cfa97de"},
        {"0032-Leave-ARKit-to-the-iOS-releases-that-have-it.patch", "1eb9ca17db18a21ca842650ff2963b3c4c2197e9efa90bc9f5679f27fd1ce350"},
        {"0033-Set-the-accessibility-importance-only-where-iOS-has-.patch", "23fc5c924d37d79336103d45e0cb2dfd38b2a857af1843f9d06506ea1bf6b36a"},
        {"0034-Archive-the-engine-with-the-libtool-it-names.patch", "a0bafc8f7eb5d0a01e9d1d92c33668998f2c3abbdda69c63b10c04c9b0317430"},
        {"0035-Cast-the-CoreLocation-authorization-status-the-SDK-t.patch", "b051beb6e3cb2d798d6f6bbaedb7d283b8a95182470e88388689a5146360aae4"},
        {"0036-Enable-Objective-C-before-the-compile-flags-are-mirr.patch", "882ce7446f0e30ab720e76e53e9d62c990b3e2dfa49f62467c46d55f5853da8d"},
        {"0037-Drop-the-iOS-6-tuning-environment-switches-and-diagn.patch", "ea5acbd96c80c3417e0d5f2a9eea48ba7d5a00ba2173c79e7eb0cf0d9a49edba"},
        {"0038-Drop-the-iOS-6-tuning-environment-switches-from-WTF.patch", "6a3b05ca8dbc54109242669a1146c1745dba805b3b386fed85e5acbdd224d760"},
        {"0039-Drop-the-iOS-6-tuning-environment-switches-and-diagn.patch", "d173f3f0ebb146bf24bf1b6327c8adc7d58c5e4cb4b926c2eafe2e5c28a9407c"},
        {"0040-Drop-the-iOS-6-diagnostics-and-the-tmp-trace-from-We.patch", "027f0a64d119df1db6152fd594b6e9165ca0d072ec16669c9f3be3d983d350de"},
        {"0041-Drop-the-always-on-runloop-diagnostic-from-the-iOS-6.patch", "eb128f64670f62e0a3d3f6b2298769a6464bd70d90e5ab7c2b4d78606b416d43"},
        {"0042-Drop-the-always-on-diagnostic-logs-from-the-iOS-6-ho.patch", "00683f14149819e1a157c9fc3495a8af79aadcd0a72fd2aa1f6995e77ca5438d"},
        {"0043-Keep-the-decode-refused-log-free-of-the-page-URL.patch", "ebe21725e3c93dd7791e209cc8817fa0a76a5b2fb654fa541f700c68a5797ee9"},
        {"0044-KeyframeEffectStack-restore-the-weak-effects-snapsho.patch", "2ae3b33331ddbd4aba56115bb0f31bd05298f5cd5798397622faae6e0300ed11"},
        {"0045-WTF-keep-the-resident-size-as-the-iOS-6-footprint.patch", "cb3df97fab51df1bbb5918d36b0c92e1cd89ad137bdb1d2dabec60a04de1a8b3"},
        {"0046-WebCore-bound-the-MatchResultCache-on-iOS-6.patch", "f5e70e66c99275b58d5aa417d3d62fd19fd5d2a55ac33d15a252d1e19b8d51ee"},
        {"0047-WebCore-raise-the-iOS-6-pending-draw-flag-when-a-lay.patch", "6584da3ea9e5834fe2e2c529a27b76f03be2bfc9132c60f35b525debc9ba45fe"},
        {"0048-WebCore-keep-the-context-alpha-as-the-drop-shadow-op.patch", "9cf71a43caef4b6a1e522fb744533ad5e4b169925db184107a6bd21b8df8a600"},
        {"0049-WebCore-skip-unconstrained-layer-subtrees-after-scro.patch", "69474b72f73c389d5a075899ea95eb6f5c1a99e70ba2ca256d0432a19d4e02de"},
        {"0050-WebCore-mark-the-overlap-extent-as-computed-on-every.patch", "ff81e476a4ee6cc05ce63d971328bb7df7a1e57a0b62e6600fba713e09b27f41"}}}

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
