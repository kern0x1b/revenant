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
    add_deps("revenant@firmware-tools >=1.1.0", {alias = "firmware-tools", host = true})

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
        assert(kernel == string.pack("<I4", 0xfeedface), "the kernelcache is not a 32-bit Mach-O file")
    end)
