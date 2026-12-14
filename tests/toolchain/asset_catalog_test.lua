import("core.base.json")
local shared = import("shared", {rootdir = path.join(os.projectdir(), "tests", "toolchain"), anonymous = true})
local fixtures = import("fixtures", {rootdir = shared.folder("tests", "addon"), anonymous = true})

local RED, GREEN, BLUE, CLEAR = {255, 0, 0, 255}, {0, 255, 0, 255}, {0, 0, 255, 255}, {0, 0, 0, 0}
local IPHONE = {"--target-device", "iphone"}
local BOTH = {"--target-device", "iphone", "--target-device", "ipad"}

-- The points at which the fixture's pictures are read, and what a picture holds there. A PDF or SVG drawing of another
-- scale than the file's misses them.
local SQUARE = {["0.5,0.5"] = true, ["0.3,0.3"] = true, ["0.7,0.7"] = true, ["0.1,0.1"] = false, ["0.9,0.5"] = false}
local WIDE = {["0.5,0.5"] = true, ["0.7,0.5"] = true, ["0.1,0.1"] = false, ["0.9,0.5"] = false}
local ROUND = {["0.5,0.5"] = true, ["0.65,0.5"] = true, ["0.1,0.1"] = false, ["0.9,0.5"] = false}

function failures(opt)
    local found = {}
    local function check(condition, name)
        if not condition then
            table.insert(found, name)
        end
    end
    local folder = fixtures.scratch()
    local data = shared.folder("tests", "data", "asset_catalog")
    local catalog = path.join(data, "Fixture.xcassets")
    local reader = path.join(folder, "pixels")
    os.vrunv("cc", {"-fobjc-arc", "-Wall", "-Werror", "-framework", "Foundation", "-framework", "CoreGraphics",
                    "-framework", "ImageIO", "-o", reader, path.join(data, "pixels.m")})

    -- Whether the compilation of the catalogs succeeded, what it printed, its folder and its partial Info.plist.
    local count = 0
    local function compile(catalogs, arguments)
        count = count + 1
        local output = path.join(folder, "output-" .. count)
        local partial = path.join(folder, "info-" .. count .. ".plist")
        local log = path.join(folder, "log-" .. count .. ".txt")
        local handle = io.open(log, "wb")
        local command = table.join({"lua", path.join(opt.modules, "apple", "compile_asset_catalog.lua"),
                                    "--render-png", opt.render_png, "--resvg", opt.resvg, "--compile", output,
                                    "--platform", "iphoneos", "--minimum-deployment-target", "6.0",
                                    "--output-partial-info-plist", partial}, arguments, catalogs)
        local status = os.execv(os.programfile(), command, {try = true, stdout = handle, stderr = handle})
        handle:close()
        local info
        if status == 0 then
            info = json.decode(os.iorunv("plutil", {"-convert", "json", "-o", "-", partial}))
        end
        return status == 0, io.readfile(log), output, info
    end

    -- A file of the output has these pixels, an alpha channel and the picture's colour where the picture is.
    local function picture(output, name, width, height, colour, points)
        local file = path.join(output, name)
        if not os.isfile(file) then
            table.insert(found, name .. " is not written")
            return
        end
        local at = table.orderkeys(points)
        local lines = os.iorunv(reader, table.join({file}, at)):trim():split("\n")
        check(lines[1] == string.format("%d %d 1", width, height),
              string.format("%s must be %dx%d pixels with an alpha channel, and is read as %s", name, width, height, lines[1]))
        for index, point in ipairs(at) do
            local expected = table.concat(points[point] and colour or CLEAR, " ")
            check(lines[index + 1] == expected,
                  string.format("%s must hold %s at %s, and holds %s", name, expected, point, tostring(lines[index + 1])))
        end
    end

    local function listed(output)
        local names = {}
        for _, file in ipairs(os.files(path.join(output, "**"))) do
            table.insert(names, path.relative(file, output))
        end
        table.sort(names)
        return table.concat(names, " ")
    end

    local function icons(info, ...)
        for _, key in ipairs({...}) do
            info = info and info[key]
        end
        return info and table.concat(info, " ")
    end

    local done, log, output, info = compile({catalog}, table.join(BOTH, {
        "--app-icon", "AppIcon", "--alternate-app-icon", "Small", "--launch-image", "LaunchImage",
        "--alternate-icons", path.join(data, "Plain.alticon")}))
    check(done, "the fixture catalog compiles: " .. log)
    if done then
        local expected = {
            "AppIcon29x29.png", "AppIcon29x29@2x.png", "AppIcon29x29@2x~ipad.png", "AppIcon29x29~ipad.png",
            "AppIcon50x50@2x~ipad.png", "AppIcon50x50~ipad.png", "AppIcon57x57.png", "AppIcon57x57@2x.png",
            "AppIcon72x72@2x~ipad.png", "AppIcon72x72~ipad.png", "Art.png", "Art@2x.png", "Default-568h@2x.png",
            "Default.png", "Default@2x.png", "Group/Circle.png", "Group/Circle@2x.png", "Photo.png", "Photo@2x.png",
            "Plain.png", "Plain@2x.png", "Small29x29.png", "Small29x29@2x.png", "Small29x29@2x~ipad.png",
            "Small29x29~ipad.png"}
        table.sort(expected)
        check(listed(output) == table.concat(expected, " "),
              string.format("the compilation must write %s, and writes %s", table.concat(expected, " "), listed(output)))
        picture(output, "Art.png", 20, 10, RED, WIDE)
        picture(output, "Art@2x.png", 40, 20, RED, WIDE)
        picture(output, "Group/Circle.png", 16, 16, BLUE, ROUND)
        picture(output, "Group/Circle@2x.png", 32, 32, BLUE, ROUND)
        picture(output, "Photo.png", 12, 8, GREEN, SQUARE)
        picture(output, "Photo@2x.png", 24, 16, GREEN, SQUARE)
        for size, devices in pairs({[29] = {"", "~ipad"}, [50] = {"~ipad"}, [57] = {""}, [72] = {"~ipad"}}) do
            for _, device in ipairs(devices) do
                for scale, suffix in ipairs({"", "@2x"}) do
                    picture(output, string.format("AppIcon%dx%d%s%s.png", size, size, suffix, device), size * scale,
                            size * scale, RED, SQUARE)
                end
            end
        end
        for _, device in ipairs({"", "~ipad"}) do
            picture(output, "Small29x29" .. device .. ".png", 29, 29, RED, SQUARE)
            picture(output, "Small29x29@2x" .. device .. ".png", 58, 58, RED, SQUARE)
        end
        picture(output, "Default.png", 320, 480, GREEN, SQUARE)
        picture(output, "Default@2x.png", 640, 960, GREEN, SQUARE)
        picture(output, "Default-568h@2x.png", 640, 1136, GREEN, SQUARE)
        picture(output, "Plain.png", 57, 57, GREEN, SQUARE)
        picture(output, "Plain@2x.png", 114, 114, GREEN, SQUARE)
        for key, primary in pairs({CFBundleIcons = "AppIcon29x29 AppIcon57x57",
                                   ["CFBundleIcons~ipad"] = "AppIcon29x29 AppIcon50x50 AppIcon72x72"}) do
            local files = icons(info, key, "CFBundlePrimaryIcon", "CFBundleIconFiles")
            check(files == primary, string.format("%s must name the primary icon %s, and names %s", key, primary, tostring(files)))
            for name, expected_files in pairs({Small = "Small29x29", Plain = "Plain"}) do
                local named = icons(info, key, "CFBundleAlternateIcons", name, "CFBundleIconFiles")
                check(named == expected_files,
                      string.format("%s must name the alternate icon %s %s, and names %s", key, name, expected_files,
                                    tostring(named)))
            end
        end
    end

    done, log, output, info = compile({catalog}, IPHONE)
    check(done and table.empty(info) and listed(output) == "Art.png Art@2x.png Group/Circle.png Group/Circle@2x.png Photo.png Photo@2x.png",
          "without a named icon or launch image the image sets alone are written: " .. log)
    check(log:find("AppIcon.appiconset is not an app icon of the application", 1, true) ~= nil,
          "an app icon set which is left out is named: " .. log)

    local function changed_catalog(change)
        local changed = path.join(folder, "changed-" .. count, "Fixture.xcassets")
        os.mkdir(path.directory(changed))
        os.cp(catalog, changed)
        change(changed)
        return changed
    end
    local function refused(what, change, arguments, ...)
        local done, log = compile({changed_catalog(change)}, table.join(IPHONE, arguments))
        for _, message in ipairs({...}) do
            check(not done and log:find(message, 1, true) ~= nil,
                  string.format("%s must be refused with \"%s\", and the compilation said: %s", what, message, log))
        end
    end
    local function rewrite(file, from, to)
        io.writefile(file, (io.readfile(file):gsub(from, to, 1)))
    end

    done, log, output = compile({changed_catalog(function (changed)
        os.mkdir(path.join(changed, "Shade.colorset"))
        os.mkdir(path.join(changed, "Group", "Blob.dataset"))
    end)}, IPHONE)
    check(done and listed(output) == "Art.png Art@2x.png Group/Circle.png Group/Circle@2x.png Photo.png Photo@2x.png",
          "colour and data sets are left out, and the image sets are written: " .. log)
    for _, warning in ipairs({"the colour set Shade is not compiled yet (#119)",
                              "the data set Group/Blob is not compiled yet (#119)"}) do
        check(log:find(warning, 1, true) ~= nil, string.format("\"%s\" must be printed, and the compilation said: %s",
                                                               warning, log))
    end

    refused("a set of a kind the compilation does not know", function (changed)
        os.mkdir(path.join(changed, "Shade.symbolset"))
    end, {}, "does not know a symbolset")
    for key, name in pairs({resizing = "cap insets", ["alignment-insets"] = "alignment insets"}) do
        refused("an image with " .. name, function (changed)
            rewrite(path.join(changed, "Art.imageset", "Contents.json"), "\"idiom\"", "\"" .. key .. "\": {}, \"idiom\"")
        end, {}, "the image Art has " .. name .. " in art.pdf, which are not compiled yet (#120)")
    end
    refused("an SVG with text, which no font of the machine draws", function (changed)
        rewrite(path.join(changed, "Group", "Circle.imageset", "circle.svg"), "</svg>",
                "<text x=\"1\" y=\"10\">A</text></svg>")
    end, {}, "circle.svg: resvg does not draw all of it", "font-family")
    refused("an SVG which resvg does not draw whole", function (changed)
        rewrite(path.join(changed, "Group", "Circle.imageset", "circle.svg"), "</svg>",
                "<image href=\"missing.png\" width=\"4\" height=\"4\"/></svg>")
    end, {}, "resvg does not draw all of it")
    refused("an icon of the wrong pixel size", function (changed)
        local set = path.join(changed, "Small.appiconset")
        os.cp(path.join(changed, "Photo.imageset", "photo.png"), path.join(set, "small.png"))
        io.gsub(path.join(set, "Contents.json"), "small%.pdf", "small.png")
    end, {"--app-icon", "Small"}, "is 12x8 pixels, where the icon of 29x29 at 1x needs 29x29")
    refused("a picture of another shape than its icon", function (changed)
        os.cp(path.join(changed, "Art.imageset", "art.pdf"), path.join(changed, "Small.appiconset", "small.pdf"))
    end, {"--app-icon", "Small"}, "does not have the shape of 29x29 pixels")
    refused("an app icon no catalog holds", function () end, {"--app-icon", "Missing"},
            "no catalog holds the app icon set Missing")

    os.tryrm(folder)
    return found
end
