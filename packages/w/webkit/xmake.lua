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
        {"0001-Configure-the-Cocoa-port-for-armv7-and-iOS-6-with-CM.patch", "9357fb0f07d6e23a7168ceb1f2ee5c823803d16de2b0620f5875e89edbffe590"},
        {"0002-bmalloc-carry-the-allocator-variant-a-512-MB-armv7-d.patch", "5d44a92c24d292ef94e9edb38095326e18b6f650908fcc664c33d778c8546c52"},
        {"0003-WTF-run-on-the-libSystem-of-iOS-6-and-on-armv7.patch", "2ec559d67a2f0b15691e605e3f8a22c6509619d096244dadf3e5724a27c11a3d"},
        {"0004-JavaScriptCore-restore-the-ARMv7-LLInt-and-offlineas.patch", "c06ee8f66e35a12d6337865cc4283d5b555c7ea710dfe801df7026240370d1da"},
        {"0005-JavaScriptCore-carry-the-32-bit-JSValue-and-this-dev.patch", "efb498d0e30b7dbc9652afe088343de92bc0160849163d2d93ee45bca3ce80d3"},
        {"0006-JavaScriptCore-restore-the-ARMv7-assembler-and-basel.patch", "2423533b929a74dce4fd42dca0bf660dcac1499cf715b266762963c599b16594"},
        {"0007-JavaScriptCore-restore-the-32-bit-DFG.patch", "79309a8df6a8329eb406196900b5fb2eda217e04f1836e8543f8d1623fcce414"},
        {"0008-JavaScriptCore-keep-B3-Air-FTL-and-WebAssembly-build.patch", "6d7194f7e65224e02f0a6efa46d1143e420dd399b5b6077c4202229f27eeead3"},
        {"0009-JavaScriptCore-put-ARMv7-back-into-the-Yarr-JIT.patch", "70f62a4eaa109dd5ff5e02611ae8c88480f6171ef7ad878d9417233ec7956589"},
        {"0010-WebCore-platform-draw-lay-out-text-and-load-on-a-201.patch", "226e58ce9a0c75129301ce9516ce44aea16f4da2bd53dd2fe959b7a698bb771a"},
        {"0011-WebCore-adapt-the-engine-above-the-platform-layer-to.patch", "6a5c2c1cc2bfc2210d8ed7f97ef184664c550c00ef5ab708b4c154c64459e4b9"},
        {"0012-remove-machine-path-debug-switches-from-the-port.patch", "b6125ddd2d74f6c69d9e94c6a39ffb63f461f567b0b574573e584ef2deeef0c9"},
        {"0013-make-the-iOS-6-tile-budget-a-constant.patch", "b8c9335302eae1798e0698399f4a6972eac691d40a968e362c46298eeb5bfcaa"},
        {"0014-Paint-colour-correctly-on-a-CoreGraphics-without-lin.patch", "41c892098dc343e137908a6a9b3798a56eb79aa6efcae4a3023fe86bee8d6ce3"},
        {"0015-Load-web-fonts-and-shape-text-on-the-CoreText-of-iOS.patch", "b5137f0c1fa08581382e8ce67c32e0566d214cf05fbca403fb0d922f0a454539"},
        {"0016-Decode-the-image-formats-the-web-serves-within-this-.patch", "4c5b13469530134c8ed9ad14bb7d0e1fbc141e5aedef208d0dc61ac3dc228f84"},
        {"0017-Play-media-and-capture-camera-and-microphone-on-AVFo.patch", "1d1b1989427db9ff61377679938121e2f75fc2670537a12fe0e9d30d60b6ad67"},
        {"0018-Fit-the-engine-to-a-phone-with-512-MB-that-jetsams-a.patch", "fa6f3f35528f7183b26c8e7eb417c33bea37fee004a65573841f2540648acd0c"},
        {"0019-Network-and-storage-the-way-iOS-6-can.patch", "0706917482d413b21c57969dbfaea753f5f714c80dadd2f070b8a2e859c48505"},
        {"0020-Perform-Web-Crypto-through-WebKit-s-OpenSSL-backend.patch", "c446655b832712f2d63726e39ba2bcae66ba6d4f2a141b61d5332be5b5d63685"},
        {"0021-WebGL-through-an-ANGLE-backend-on-EAGL.patch", "a8bb268359df7c899ac25c06e8d393b95bb5fbf9b6c50dc7c99f962e1275f7a8"},
        {"0022-Scroll-and-tap-the-way-iOS-6-delivers-touches.patch", "301d0113af91bf960fd9417b202d53e0292381da3c9802d9ffc79b51f7104f6b"},
        {"0023-Serve-Mobile-Safari-as-its-embedder-on-iOS-6.patch", "a63aab7d12787e41648b7ddcbdda76b002bbd406a9bd5e876e1d132883d3e2cb"},
        {"0024-WebKitLegacy-reinstate-the-WebKit1-API-iOS-links.patch", "cdd09186867e8fe7d813c46245f6259557f4d2d09c048a7ffbf6afa9067b9cb5"},
        {"0025-Describe-the-iOS-6-port-in-one-page.patch", "41fde0349f8536b11d74df31262b423d585d80da45d63ca656bac849790c1ad0"},
        {"0026-Keep-the-webkitglib-2.54-state-these-files-had-in-th.patch", "638d272388cdb0061716663bc20303a8e2f508aee02671721facc60d1f996bd8"},
        {"0027-Keep-the-compiler-the-build-was-configured-with.patch", "91d4a689cdb577653a0e798eb9d5cfb3fc04716df51c35892d822bafc4285e7d"},
        {"0028-Take-the-XPC-declarations-the-SDK-already-has.patch", "3ab6ec08cb6514da53d087e731516391428882c615f5df20c7a71cf10ea92877"},
        {"0029-Leave-the-XPC-entitlement-checks-to-an-XPC-target.patch", "02c3b13b57a0385df71bb6f6026a95de35fd6dd3239c0ebd6bd64c3c49c18a28"},
        {"0030-Stage-the-WebKit1-headers-the-iOS-sources-import.patch", "f62ceee7351ddaf7308a8553e8d0483097b7cfcd6c110f93b79052f3c34206a3"},
        {"0031-Stage-the-WebCore-headers-the-iOS-sources-import-by-.patch", "557eba344b9ae6ac007b97f1bad503fde20c0067ab40f911cf7363a4a8ba630c"},
        {"0032-Leave-ARKit-to-the-iOS-releases-that-have-it.patch", "24e263f9b3f3ca6a49bbb0597918b7fe38c5f53da200906e4a27dbf79c66ba22"},
        {"0033-Set-the-accessibility-importance-only-where-iOS-has-.patch", "f753a4ade372d2a843935fc58685db43b296c2906bcfeb45ac95a2daf0e8dd6d"},
        {"0034-Archive-the-engine-with-the-libtool-it-names.patch", "1ab9185d181c35cc8056b439db1211ca5ed3419a9e92c35b55c9c8d1d769990b"},
        {"0035-Cast-the-CoreLocation-authorization-status-the-SDK-t.patch", "d404f40c1a97168a5b6e31a8d1b799f96c737b34f021a6b3a3609b226a1d6815"},
        {"0036-Enable-Objective-C-before-the-compile-flags-are-mirr.patch", "7dc90b5fda967d1326f6fd5c38accc0f07c2db14640f61fdc6ce008849f51344"},
        {"0037-Drop-the-iOS-6-tuning-environment-switches-and-diagn.patch", "61e271c95362065763c2ca9aabdcbbca7272d1793f8417f96323ef2bb57e4563"},
        {"0038-Drop-the-iOS-6-tuning-environment-switches-from-WTF.patch", "8e5ad3133aa50abbd3de9144d8192685fa94b1af7b68c6cb2ec93185308558e6"},
        {"0039-Drop-the-iOS-6-tuning-environment-switches-and-diagn.patch", "c7b2992338f6777f4e4d713b9fe5ef4131cfd5c81d9ce1a7e2bcaca90b9047c2"},
        {"0040-Drop-the-iOS-6-diagnostics-and-the-tmp-trace-from-We.patch", "b264b5a60d43990dca70b6589578ced0cc3a0708b67cc87af1b7a4b6d1eab1e2"},
        {"0041-Drop-the-always-on-runloop-diagnostic-from-the-iOS-6.patch", "1267332c551135fe7d33f2423fee3d5e1577ed3c05eaf6a3683785cc872399b2"},
        {"0042-Drop-the-always-on-diagnostic-logs-from-the-iOS-6-ho.patch", "5d86ec38516cf0d0c0f8495871f5979e60250433c8f0fb5051cc7582883c8c06"},
        {"0043-Keep-the-decode-refused-log-free-of-the-page-URL.patch", "c61751260e1be77bc9f18565b9465609714c033f41fece413988887f0e645bd6"}}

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
