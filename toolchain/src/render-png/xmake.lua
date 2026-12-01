if get_config("component") ~= "" or is_plat("iphoneos") then
    return
end

target("render-png")
    set_kind("binary")
    set_plat("macosx")
    set_default(false)
    on_build(function (target)
        os.mkdir(path.directory(target:targetfile()))
        os.vrunv("cc", {"-O2", "-fobjc-arc", "-Wall", "-Wextra", "-Werror", path.join(target:scriptdir(), "src", "render-png.m"),
                        "-o", target:targetfile(), "-framework", "Foundation", "-framework", "CoreGraphics", "-framework", "ImageIO"})
    end)
