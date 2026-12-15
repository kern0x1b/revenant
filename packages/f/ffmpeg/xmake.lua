package("ffmpeg")
    set_kind("library")
    set_homepage("https://ffmpeg.org")
    set_description("FFmpeg 8.1.2 as Telegram configures it for armv7 iOS 6: AudioToolbox AAC, ALAC and GSM, libopus, libvpx and libdav1d with their ARM assembly, at upstream n8.1.2 commit 38b88335 plus Telegram's VERSION and mov.c delta and a UInt32 out-parameter fix as commits of revenant-ios/FFmpeg on patched/n8.1.2")
    set_license("LGPL-2.1-or-later")
    if is_mode("debug") then
        add_configs("debug", {description = "Build in the Debug configuration, which the debug mode of the project asks for.", default = true, readonly = true})
    end

    add_urls("https://github.com/revenant-ios/FFmpeg/archive/0a1b9fbb20a91ec16d465c7fec6f531da31139a0.tar.gz")
    add_versions("8.1.2", "ecec73cb01ab84d0575719d6d313acd300f4d0a45389000f3076e85735f2919f")
    if is_plat("iphoneos") then
        add_links("avformat", "avcodec", "swresample", "avutil")
        add_deps("revenant@libcxx", {alias = "libcxx"})
        add_deps("revenant@opus", {alias = "opus"})
        add_deps("revenant@vpx", {alias = "vpx"})
        add_deps("revenant@dav1d", {alias = "dav1d"})
        add_deps("pkgconf", {kind = "binary", host = true})
    else
        add_links("avcodec", "avutil")
        add_syslinks("iconv")
    end

    on_install("macosx", function (package)
        local parallel = import("@addon.toolchain.revenant.parallel", {anonymous = true})
        local build = path.absolute("build-ffmpeg")
        os.mkdir(build)
        os.vrunv(path.absolute("configure"), {"--prefix=" .. package:installdir(), "--disable-programs", "--disable-doc",
            "--disable-network", "--disable-everything", "--disable-avformat", "--disable-avfilter", "--disable-avdevice",
            "--disable-swresample", "--disable-swscale", "--enable-avcodec", "--enable-avutil",
            "--enable-decoder=hevc", "--enable-parser=hevc"}, {curdir = build})
        parallel.hold(nil, function (width)
            os.vrunv("make", {"-j" .. width}, {curdir = build})
        end)
        os.vrunv("make", {"install"}, {curdir = build})
    end)

    on_install("iphoneos", function (package)
        local parallel = import("@addon.toolchain.revenant.parallel", {anonymous = true})
        local cmake = import("@addon.toolchain.revenant.apple.cmake", {anonymous = true})
        local chosen = cmake.toolchain(package)
        local deployment = chosen:config("deployment")
        local target = table.concat({"-target", package:arch() .. "-apple-ios" .. deployment, "-isysroot", chosen:config("sdkdir")}, " ")
        local cc = chosen:tool("cc") .. " " .. target
        local libcxx = import("@addon.toolchain.revenant.apple.deps", {anonymous = true}).flags(package, "libcxx")
        local pc = path.absolute("pc")
        os.mkdir(pc)
        for _, item in ipairs({
            {name = "opus", lib = "opus", version = "1.5.1", include = "/opus"},
            {name = "vpx", lib = "vpx", version = "1.13.0", include = ""},
            {name = "dav1d", lib = "dav1d", version = "1.5.0", include = ""}}) do
            io.writefile(path.join(pc, item.name .. ".pc"), table.concat({
                "prefix=" .. package:dep(item.name):installdir(),
                "libdir=${prefix}/lib",
                "includedir=${prefix}/include",
                "",
                "Name: " .. item.name,
                "Description: " .. item.name,
                "Version: " .. item.version,
                "Cflags: -I${includedir}" .. item.include,
                "Libs: -L${libdir} -l" .. item.lib,
                ""}, "\n"))
        end
        local pkgconf_home = package:dep("pkgconf"):installdir()
        local tools = path.absolute("tools")
        os.mkdir(tools)
        local pkgconf = path.join(tools, "pkg-config")
        os.cp(path.join(pkgconf_home, "bin", "pkgconf"), pkgconf)
        local built_against = nil
        for line in os.iorunv("otool", {"-L", pkgconf}):gmatch("[^\n]+") do
            built_against = built_against or line:match("^%s*(%S*libpkgconf%S*)")
        end
        os.vrunv("install_name_tool", {"-change", built_against, path.join(pkgconf_home, "lib", "libpkgconf.7.dylib"), pkgconf})
        os.vrunv("codesign", {"--force", "--sign", "-", pkgconf})
        local envs = {PKG_CONFIG_LIBDIR = pc, SOURCE_DATE_EPOCH = "0", IPHONEOS_DEPLOYMENT_TARGET = deployment}
        local options = {"--prefix=" .. package:installdir(), "--target-os=darwin", "--arch=" .. package:arch(),
            "--cc=" .. cc, "--as=" .. cc .. " -c", "--enable-cross-compile", "--pkg-config=" .. pkgconf,
            "--disable-programs", "--disable-armv5te", "--disable-armv6", "--disable-armv6t2", "--disable-doc",
            "--enable-pic", "--disable-all", "--disable-everything", "--enable-avcodec", "--enable-swresample",
            "--enable-avformat", "--disable-xlib", "--enable-libopus", "--enable-libvpx", "--enable-libdav1d",
            "--enable-bsf=aac_adtstoasc,vp9_superframe,h264_mp4toannexb",
            "--enable-decoder=h264,libvpx_vp9,hevc,libopus,flac,pcm_s16le,pcm_s24le,pcm_f32le,libdav1d,av1,mp3",
            "--enable-demuxer=aac,mov,m4v,mp3,ogg,libopus,flac,wav,aiff,matroska,mpegts",
            "--enable-parser=aac,h264,mp3,libopus", "--enable-protocol=file",
            "--enable-muxer=mp4,matroska,ogg,mpegts",
            "--enable-audiotoolbox", "--enable-decoder=alac_at,gsm_ms_at,aac_at", "--enable-encoder=libvpx_vp9,aac_at",
            "--extra-cflags=-DCONFIG_SAFE_BITSTREAM_READER=1",
            "--extra-ldflags=" .. table.concat(table.join({target}, libcxx.ldflags), " "), "--extra-libs=-lc++"}
        local build = path.absolute("build-ffmpeg")
        os.mkdir(build)
        os.vrunv(path.absolute("configure"), options, {curdir = build, envs = envs})
        parallel.hold(nil, function (width)
            os.vrunv("make", {"-j" .. width}, {curdir = build, envs = envs})
        end)
        os.vrunv("make", {"install"}, {curdir = build, envs = envs})
        import("@addon.toolchain.revenant.apple.install", {anonymous = true}).finish(package, {
            licenses = "LICENSE.md", prune = {"lib/pkgconfig", "share", "bin"}})
    end)
