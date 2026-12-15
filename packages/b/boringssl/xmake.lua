package("boringssl")
    set_kind("library")
    set_policy("package.strict_compatibility", true)
    set_homepage("https://boringssl.googlesource.com/boringssl")
    set_description("BoringSSL at master-with-bazel commit cf686573 (2024-03-06), the snapshot Telegram vendors, as libcrypto and libssl for armv7 iOS 6 with its 32-bit ARM assembly: target.h keeps the assembly on Apple, the ios32 perlasm output is generated into apple-arm/ and listed by CMake, and the system random source reads /dev/urandom where CCRandomGenerateBytes is absent")
    set_license("OpenSSL")
    if is_mode("debug") then
        add_configs("debug", {description = "Build in the Debug configuration, which the debug mode of the project asks for.", default = true, readonly = true})
    end


    add_urls("https://github.com/revenant-ios/boringssl/archive/4d8bb253dae5755eccc6c95fd05400cac8775cfa.tar.gz")
    add_versions("2024.03.06", "f83bac0b4512118a48daa64526eb5d08209793c7c8feca882d0c6112832016ca")
    add_links("ssl", "crypto")
    if is_plat("iphoneos") then
        add_deps("revenant@libcxx", {alias = "libcxx"})
        add_deps("revenant@apple-compat", {alias = "apple-compat"})
    end

    on_install("iphoneos", "macosx", function (package)
        if package:is_plat("iphoneos") and package:is_arch("armv7") then
            for _, item in ipairs({
                {"apple-arm/crypto/chacha/chacha-armv4-apple.S", "src/crypto/chacha/asm/chacha-armv4.pl"},
                {"apple-arm/crypto/fipsmodule/aesv8-armv7-apple.S", "src/crypto/fipsmodule/aes/asm/aesv8-armx.pl"},
                {"apple-arm/crypto/fipsmodule/armv4-mont-apple.S", "src/crypto/fipsmodule/bn/asm/armv4-mont.pl"},
                {"apple-arm/crypto/fipsmodule/bsaes-armv7-apple.S", "src/crypto/fipsmodule/aes/asm/bsaes-armv7.pl"},
                {"apple-arm/crypto/fipsmodule/ghash-armv4-apple.S", "src/crypto/fipsmodule/modes/asm/ghash-armv4.pl"},
                {"apple-arm/crypto/fipsmodule/ghashv8-armv7-apple.S", "src/crypto/fipsmodule/modes/asm/ghashv8-armx.pl"},
                {"apple-arm/crypto/fipsmodule/sha1-armv4-large-apple.S", "src/crypto/fipsmodule/sha/asm/sha1-armv4-large.pl"},
                {"apple-arm/crypto/fipsmodule/sha256-armv4-apple.S", "src/crypto/fipsmodule/sha/asm/sha256-armv4.pl"},
                {"apple-arm/crypto/fipsmodule/sha512-armv4-apple.S", "src/crypto/fipsmodule/sha/asm/sha512-armv4.pl"},
                {"apple-arm/crypto/fipsmodule/vpaes-armv7-apple.S", "src/crypto/fipsmodule/aes/asm/vpaes-armv7.pl"},
                {"apple-arm/crypto/test/trampoline-armv4-apple.S", "src/crypto/test/asm/trampoline-armv4.pl"}}) do
                os.mkdir(path.directory(item[1]))
                os.vrunv("perl", {item[2], "ios32", item[1]})
            end
        end
        local configs = {"-DCMAKE_POLICY_VERSION_MINIMUM=3.5", "-DBUILD_TESTING=OFF", "-DBUILD_SHARED_LIBS=OFF"}
        if package:is_plat("iphoneos") then
            local cmake = import("@addon.toolchain.revenant.apple.cmake", {anonymous = true})
            local builddir = cmake.install(package, configs,
                {deps = {"libcxx"}, targets = {"crypto", "ssl"}, install = false, licenses = "LICENSE"})
            os.cp(path.join(builddir, "libcrypto.a"), package:installdir("lib"))
            os.cp(path.join(builddir, "libssl.a"), package:installdir("lib"))
            local function runtime_imports(archive)
                local defined = {}
                for line in os.iorunv("xcrun", {"nm", "-gU", archive}):gmatch("[^\n]+") do
                    local name = line:match("(%S+)$")
                    if name and not name:endswith(":") then
                        defined[name] = true
                    end
                end
                local imported = {}
                for line in os.iorunv("xcrun", {"nm", "-u", archive}):gmatch("[^\n]+") do
                    local name = line:match("(%S+)$")
                    if name and not name:endswith(":") and not defined[name] and (name:startswith("__Z") or name:find("^___?cxa_")) then
                        imported[name] = true
                    end
                end
                return imported
            end
            local imported = {}
            for _, archive in ipairs({"libcrypto.a", "libssl.a"}) do
                for name in pairs(runtime_imports(path.join(package:installdir("lib"), archive))) do
                    imported[name] = true
                end
            end
            local names = table.orderkeys(imported)
            if #names ~= 1 or names[1] ~= "__ZdlPv" then
                raise("BoringSSL's archives import %s from the C++ runtime, and the TLS backport links only operator delete (__ZdlPv) from it: revise the TLS link before this import is accepted", table.concat(names, ", "))
            end
            local runtime = package:dep("libcxx")
            local compat = package:dep("apple-compat")
            os.mkdir(package:installdir("share", "revenant"))
            io.writefile(path.join(package:installdir("share", "revenant"), "runtime-archives"),
                         runtime:installdir("lib", "libc++.a") .. "\n" .. runtime:installdir("lib", "libc++abi.a") .. "\n"
                         .. compat:installdir("lib", "libapple-compat.a") .. "\n")
        else
            local builddir = path.absolute("build_revenant")
            import("package.tools.cmake").build(package, configs, {builddir = builddir})
            os.cp(path.join(builddir, "libcrypto.a"), package:installdir("lib"))
            os.cp(path.join(builddir, "libssl.a"), package:installdir("lib"))
        end
        os.cp("src/include/openssl", package:installdir("include"))
    end)
