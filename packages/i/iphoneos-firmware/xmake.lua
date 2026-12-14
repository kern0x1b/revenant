package("iphoneos-firmware")
    set_kind("binary")
    set_homepage("https://theapplewiki.com/wiki/Firmware_Keys")
    set_description("The root filesystem and the decoded kernelcache of one Apple firmware, named by release and device, for builds, tests and the emulator to read")
    set_license("LicenseRef-Apple-Firmware")

    local firmwares = {
        ["6.0+iPod4.1"] = {
            url = "https://secure-appldnld.apple.com/iOS6/Restore/041-0807.20120919.soT6X/iPod4,1_6.0_10A403_Restore.ipsw",
            sha256 = "e7d79e03bcc8dd2d9c8836d555ff7ecb7739392ea754e138d572d94fb751ced6",
            rootfs = "038-1142-304.dmg",
            rootfs_key = "4ca4fb440f88acfd8333efa0b171b02bc76942d448a71922da6a4502e63d8f28bc9d958f",
            kernelcache = "kernelcache.release.n81",
            kernelcache_key = "53503a0603a5e4192df5985ac5817eb1001abaa23e9fc6735dee392a4c063934",
            kernelcache_iv = "c856cb32d49cf677b1031582560c07f6"
        },
        ["6.0+iPhone5.1"] = {
            url = "https://secure-appldnld.apple.com/iOS6/Restore/041-7169.20120919.5Mial/iPhone5,1_6.0_10A405_Restore.ipsw",
            sha256 = "dcd8bb200796ad7fc98e529ca26dcdf41c9ea56a77fb5a415ad2e4b0ce3559e0",
            rootfs = "038-6485-002.dmg",
            rootfs_key = "64222b62d812d68e883b71c22a25b20b533dadad0333a54079d71995fb6ceb02b3536c99",
            kernelcache = "kernelcache.release.n41",
            kernelcache_key = "129380581d7d1e4b0d535c0ba22d1639a9de25b1c88df96ed0a4781b75ea9c77",
            kernelcache_iv = "0253a2c484b0fef5fb44acb9e4093d41"
        },
        ["7.0.1+iPhone6.1"] = {
            url = "https://secure-appldnld.apple.com/iOS7/031-0290.20130914.khyTp/iPhone6,1_7.0.1_11A470a_Restore.ipsw",
            sha256 = "babfec753f607bf7c61f5f802f458155a545b1711af1c95f7e036c8b69e1b6de",
            rootfs = "048-8562-009.dmg",
            rootfs_key = "7d68225f85c5be2ac566860d0e181fbce3f373366d50fcf77a4b9ef7693fac676d3703e5",
            kernelcache = "kernelcache.release.n51",
            kernelcache_key = "f3d972dd52fbd6d21d04190609f4517e22581a36fdc932078bec470ffb80ed82",
            kernelcache_iv = "e52666d283af269ed8c9519cf00c0b60"
        },
        ["6.1.3+iPhone4.1"] = {
            url = "https://secure-appldnld.apple.com/iOS6.1/091-2611.20130319.Fr54r/iPhone4,1_6.1.3_10B329_Restore.ipsw",
            sha256 = "601d51123257da0e678816e95d50a21f74b53864d2ed6d310b765eb3e8aa56d2",
            rootfs = "048-2613-005.dmg",
            rootfs_key = "d4685a3c01a0b6f762350191d98b8964d4c7af349aa84bacef828be9683514ccf44a8426",
            kernelcache = "kernelcache.release.n94",
            kernelcache_key = "a374109c958957200f879f7b6ef34437fbde1a9f178b7c2412755cf9a3ed2d72",
            kernelcache_iv = "8a2c03ef8a0e45947780cdde01be40fb"
        }
    }

    add_urls("$(version)", {version = function (version)
        return firmwares[tostring(version)].url
    end})
    for version, firmware in pairs(firmwares) do
        add_versions(version, firmware.sha256)
    end
    add_deps("revenant@firmware-tools >=1.2.0", {alias = "firmware-tools", host = true})

    on_install("@macosx", function (package)
        local firmware = firmwares[package:version_str()]
        local tool = path.join(package:dep("firmware-tools"):installdir("bin"), "revenant-firmware")
        os.vrunv("unzip", {"-o", "-q", package:originfile(), "BuildManifest.plist", firmware.rootfs, firmware.kernelcache})
        local function manifest_path(name)
            return os.iorunv("plutil", {"-extract", "BuildIdentities.0.Manifest." .. name .. ".Info.Path", "raw", "-o", "-", "BuildManifest.plist"}):trim()
        end
        if manifest_path("OS") ~= firmware.rootfs then
            raise("%s names %s as its root filesystem, and the recipe holds the key of %s", firmware.url, manifest_path("OS"), firmware.rootfs)
        end
        if manifest_path("KernelCache") ~= firmware.kernelcache then
            raise("%s names %s as its kernelcache, and the recipe holds the key of %s", firmware.url, manifest_path("KernelCache"), firmware.kernelcache)
        end
        os.vrunv(tool, {"kernelcache", firmware.kernelcache, firmware.kernelcache_key, firmware.kernelcache_iv, path.join(package:installdir(), "kernelcache")})
        local image = path.absolute("rootfs.dmg")
        os.vrunv(tool, {"filevault", firmware.rootfs, firmware.rootfs_key, image})
        os.rm(firmware.rootfs)
        local mount = path.absolute("rootfs.mount")
        os.mkdir(mount)
        os.vrunv("hdiutil", {"attach", "-nobrowse", "-noverify", "-noautoopen", "-owners", "off", "-shadow", image .. ".shadow", "-mountpoint", mount, image})
        local failure
        try {
            function ()
                os.vrunv("chmod", {"-R", "u+rwX", mount})
                os.vrunv("ditto", {mount, path.join(package:installdir(), "rootfs")})
            end,
            catch {
                function (errors)
                    failure = errors
                end
            },
            finally {
                function ()
                    os.vrunv("hdiutil", {"detach", mount})
                end
            }
        }
        if failure then
            raise("cannot copy the root filesystem of %s out of %s: %s", firmware.url, image, tostring(failure))
        end
        local rootfs = path.join(package:installdir(), "rootfs")
        local libraries = {}
        for _, top in ipairs({"usr/lib", "System/Library/Frameworks", "System/Library/PrivateFrameworks"}) do
            for _, file in ipairs(os.files(path.join(rootfs, top, "**"))) do
                if not os.islink(file) then
                    local handle = io.open(file, "rb")
                    local magic = handle:read(4)
                    handle:close()
                    if magic == "\xce\xfa\xed\xfe" or magic == "\xcf\xfa\xed\xfe" or magic == "\xca\xfe\xba\xbe" then
                        table.insert(libraries, path.unix(path.relative(file, rootfs)))
                    end
                end
            end
        end
        table.sort(libraries)
        io.writefile(path.join(package:installdir(), "libraries.txt"), table.concat(libraries, "\n") .. "\n")
        os.rm(image)
        os.rm(image .. ".shadow")
        os.rm(firmware.kernelcache)
    end)

    on_test(function (package)
        local version = path.join(package:installdir(), "rootfs", "System", "Library", "CoreServices", "SystemVersion.plist")
        local release = os.iorunv("plutil", {"-extract", "ProductVersion", "raw", "-o", "-", version}):trim()
        local wanted = package:version_str():split("+", {plain = true})[1]
        assert(release == wanted, string.format("%s names iOS %s, not %s", version, release, wanted))
        local kernel = io.readfile(path.join(package:installdir(), "kernelcache"), {encoding = "binary"}):sub(1, 4)
        assert(kernel == string.pack("<I4", 0xfeedface) or kernel == string.pack("<I4", 0xfeedfacf), "the kernelcache is not a Mach-O file")
        for line in io.readfile(path.join(package:installdir(), "libraries.txt")):gmatch("[^\n]+") do
            assert(os.isfile(path.join(package:installdir(), "rootfs", line)), string.format("libraries.txt lists %s, which the root filesystem lacks", line))
        end
    end)
