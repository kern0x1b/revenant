-- The asset catalogs of an application as the loose image files iOS 6 reads: iOS 6 has no compiled asset catalog.
--
-- An image set becomes `name[@2x][~iphone|~ipad].png`, an app icon set `name<W>x<H>[@2x][~ipad].png` with
-- CFBundleIcons, a launch image set the Default*.png files. PNG files are copied, other bitmaps and PDF pages are
-- drawn by render-png and SVG by resvg. Colour and data sets are left out with a warning; insets and the choices a
-- file name cannot say are refused.

import("core.base.json")
import("byteorder", {rootdir = path.join(os.scriptdir(), "..")})

local SCALES = {["1x"] = 1, ["2x"] = 2}
-- Idioms of other platforms and of the App Store, whose images no device of ours reads.
local FOREIGN_IDIOMS = {car = true, mac = true, ["mac-catalyst"] = true, tv = true, vision = true, watch = true,
                        ["watch-marketing"] = true, ["ios-marketing"] = true, appLauncher = true, companionSettings = true,
                        longLook = true, notificationCenter = true, quickLook = true}
local DEVICES = {iphone = "", ipad = "~ipad"}
local VECTORS = {[".pdf"] = true, [".svg"] = true}
local BITMAPS = {[".png"] = true, [".jpg"] = true, [".jpeg"] = true, [".gif"] = true, [".tif"] = true, [".tiff"] = true,
                 [".bmp"] = true, [".heic"] = true}
-- What an image of an image set may be chosen by and the name of a file cannot say.
local UNSAYABLE = {"subtype", "locale", "language-direction", "width-class", "height-class", "graphics-feature-set",
                   "memory", "screen-width"}
-- Of an image set, and not compiled yet: revenant issue 120.
local INSETS = {{key = "resizing", name = "cap insets"}, {key = "alignment-insets", name = "alignment insets"}}
-- Sets which are not compiled yet: revenant issue 119.
local LEFT_OUT = {[".colorset"] = "colour set", [".dataset"] = "data set"}
-- The sizes in points of the icons of iOS 6, made from a catalog which holds one 1024 pixel icon.
local ICONS_OF_ONE = {iphone = {57, 29}, ipad = {72, 50, 29}}

local function warn(format, ...)
    print("warning: " .. string.format(format, ...))
end

local function sorted(list)
    byteorder.sort(list)
    return list
end

local function contents(folder)
    local file = path.join(folder, "Contents.json")
    if not os.isfile(file) then
        return {}
    end
    return json.decode(io.readfile(file))
end

local function png_size(file)
    local handle = io.open(file, "rb")
    local head = handle:read(24)
    handle:close()
    if not head or #head < 24 or head:sub(1, 8) ~= "\137PNG\r\n\26\n" or head:sub(13, 16) ~= "IHDR" then
        raise("%s is not a PNG file", file)
    end
    local function number(first)
        local a, b, c, d = head:byte(first, first + 3)
        return ((a * 256 + b) * 256 + c) * 256 + d
    end
    return number(17), number(21)
end

-- The name of a file in what is written, which two images of the catalogs cannot both take.
local function claim(state, name, source)
    if state.outputs[name] then
        raise("%s and %s both become %s", state.outputs[name], source, name)
    end
    state.outputs[name] = source
    local file = path.join(state.output, name)
    os.mkdir(path.directory(file))
    return file
end

local function source_file(folder, entry)
    local file = path.join(folder, entry.filename)
    if path.filename(entry.filename) ~= entry.filename or not os.isfile(file) then
        raise("%s: Contents.json names %s, which is not a file of it", folder, entry.filename)
    end
    local extension = path.extension(file):lower()
    if not VECTORS[extension] and not BITMAPS[extension] then
        raise("%s is not a PNG, PDF, SVG or bitmap file", file)
    end
    return file, extension
end

-- resvg exits with 0 when it drops a part of the picture, and says so on stderr alone.
local function render_svg(state, source, destination, arguments)
    local _, errors = os.iorunv(state.resvg, table.join(arguments, {"--skip-system-fonts", source, destination}))
    if errors and errors:trim() ~= "" then
        raise("%s: resvg does not draw all of it:\n%s", source, errors:trim())
    end
end

-- A PNG of the source at a scale of its own size, or of the pixels named.
local function write_image(state, source, extension, destination, opt)
    if opt.copy then
        os.cp(source, destination)
    elseif extension == ".svg" then
        render_svg(state, source, destination,
                   opt.width and {"-w", tostring(opt.width), "-h", tostring(opt.height)} or {"-z", tostring(opt.scale)})
    else
        local how = opt.width and {"--size", string.format("%dx%d", opt.width, opt.height)}
                    or {"--scale", tostring(opt.scale)}
        os.vrunv(state.render_png, table.join(how, {source, destination}))
    end
    local width, height = png_size(destination)
    if opt.width and (width ~= opt.width or height ~= opt.height) then
        raise("%s is %dx%d pixels, where %dx%d are named", source, width, height, opt.width, opt.height)
    end
end

-- Whether an entry is of a device the application is built for. Universal is of every one.
local function for_devices(state, folder, entry)
    local idiom = entry.idiom
    if idiom == "universal" then
        return true
    elseif DEVICES[idiom] then
        return state.devices[idiom] == true
    elseif FOREIGN_IDIOMS[idiom] then
        return false
    end
    raise("%s: the idiom %s is not one the compilation of a catalog knows", folder, tostring(idiom))
end

-- A variant for another appearance or a wider gamut is not what iOS 6 shows; the one without them is.
local function variant(entry)
    return entry.appearances ~= nil or (entry["display-gamut"] or "sRGB") ~= "sRGB"
end

local function scale_of(folder, entry)
    if entry.scale == nil or entry.scale == "3x" then
        return nil
    end
    local scale = SCALES[entry.scale]
    if not scale then
        raise("%s: the scale %s is not one the compilation of a catalog knows", folder, entry.scale)
    end
    return scale
end

local function image_set(state, folder, name)
    local images = {}
    for _, entry in ipairs(contents(folder).images or {}) do
        if entry.filename and not variant(entry) and entry.scale ~= "3x" and for_devices(state, folder, entry) then
            for _, inset in ipairs(INSETS) do
                if entry[inset.key] ~= nil then
                    raise("%s: the image %s has %s in %s, which are not compiled yet (#120)", folder, name, inset.name,
                          entry.filename)
                end
            end
            for _, key in ipairs(UNSAYABLE) do
                if entry[key] ~= nil then
                    raise("%s: %s has %s, which loose image files cannot say", folder, entry.filename, key)
                end
            end
            table.insert(images, entry)
        end
    end
    local function suffix(scale, idiom)
        return (scale == 2 and "@2x" or "") .. (idiom == "universal" and "" or "~" .. idiom) .. ".png"
    end
    for _, entry in ipairs(images) do
        local scale = scale_of(folder, entry)
        if scale then
            local source, extension = source_file(folder, entry)
            local destination = claim(state, name .. suffix(scale, entry.idiom), source)
            write_image(state, source, extension, destination, {scale = VECTORS[extension] and scale or 1,
                                                                copy = extension == ".png"})
        end
    end
    -- An image of no scale is one for every scale: a vector is drawn at those no other image claims.
    for _, entry in ipairs(images) do
        if entry.scale == nil then
            local source, extension = source_file(folder, entry)
            for _, scale in ipairs(VECTORS[extension] and {1, 2} or {1}) do
                local output = name .. suffix(scale, entry.idiom)
                if not (VECTORS[extension] and state.outputs[output]) then
                    write_image(state, source, extension, claim(state, output, source),
                                {scale = scale, copy = extension == ".png"})
                end
            end
        end
    end
end

local function points(folder, size)
    local width, height = tostring(size):match("^([%d%.]+)x([%d%.]+)$")
    if not width then
        raise("%s: the size %s is not WIDTHxHEIGHT", folder, tostring(size))
    end
    return tonumber(width), tonumber(height), width .. "x" .. height
end

local function icon_file(state, folder, entry, name, icon)
    local source, extension = source_file(folder, entry)
    local output = name .. icon.label .. (icon.scale == 2 and "@2x" or "") .. DEVICES[icon.device] .. ".png"
    local pixels = {width = math.floor(icon.width * icon.scale + 0.5), height = math.floor(icon.height * icon.scale + 0.5)}
    local destination = claim(state, output, source)
    if VECTORS[extension] or icon.drawn then
        write_image(state, source, extension, destination, {width = pixels.width, height = pixels.height, scale = 1})
    else
        write_image(state, source, extension, destination, {scale = 1, copy = extension == ".png"})
        local width, height = png_size(destination)
        if width ~= pixels.width or height ~= pixels.height then
            raise("%s is %dx%d pixels, where the icon of %s at %dx needs %dx%d", source, width, height, icon.label,
                  icon.scale, pixels.width, pixels.height)
        end
    end
end

-- The icons of one app icon set: the files, and what CFBundleIcons of each device says about them.
local function app_icon_set(state, folder, name)
    local set = contents(folder)
    local entries, single = {}, nil
    for _, entry in ipairs(set.images or {}) do
        if entry.filename and not variant(entry) and entry.scale ~= "3x" and for_devices(state, folder, entry) then
            if entry.scale == nil then
                single = entry
            else
                table.insert(entries, entry)
            end
        end
    end
    local names = {}
    local function add(device, entry, icon)
        icon.device = device
        icon_file(state, folder, entry, name, icon)
        names[device] = names[device] or {}
        names[device][name .. icon.label] = true
    end
    for _, entry in ipairs(entries) do
        local width, height, label = points(folder, entry.size)
        for _, device in ipairs(sorted(table.keys(state.devices))) do
            if entry.idiom == device or entry.idiom == "universal" then
                add(device, entry, {width = width, height = height, label = label, scale = scale_of(folder, entry)})
            end
        end
    end
    if #entries == 0 and single then
        local width = points(folder, single.size)
        if width ~= 1024 then
            raise("%s: an icon of no scale is taken for the one 1024x1024 icon, and this one is %s", folder, single.size)
        end
        for _, device in ipairs(sorted(table.keys(state.devices))) do
            if single.idiom == device or single.idiom == "universal" then
                for _, size in ipairs(ICONS_OF_ONE[device]) do
                    for _, scale in ipairs({1, 2}) do
                        add(device, single, {width = size, height = size, label = size .. "x" .. size, scale = scale,
                                             drawn = true})
                    end
                end
            end
        end
    end
    if table.empty(names) then
        raise("%s holds no icon for %s", folder, table.concat(sorted(table.keys(state.devices)), " or "))
    end
    local icons = {}
    for device, files in pairs(names) do
        icons[device] = {CFBundleIconFiles = sorted(table.keys(files))}
        if (set.properties or {})["pre-rendered"] then
            icons[device].UIPrerenderedIcon = true
        end
    end
    return icons
end

local function newer_than_ios_6(entry)
    local version = entry["minimum-system-version"]
    return (version and tonumber(version:match("^%d+")) >= 7) or entry.subtype == "667h" or entry.subtype == "736h"
end

local function launch_name(folder, entry)
    local retina4 = entry.subtype == "retina4"
    if entry.subtype and not retina4 then
        raise("%s: the subtype %s is not one the compilation of a launch image knows", folder, entry.subtype)
    end
    local scale = scale_of(folder, entry)
    if not scale then
        return nil
    end
    local orientation = entry.orientation or "portrait"
    if entry.idiom == "ipad" then
        local turned = orientation == "landscape" and "Landscape" or "Portrait"
        return "Default-" .. turned .. (scale == 2 and "@2x" or "") .. "~ipad.png"
    elseif entry.idiom == "iphone" and orientation == "portrait" then
        return "Default" .. (retina4 and "-568h" or "") .. (scale == 2 and "@2x" or "") .. ".png"
    end
end

local function launch_image_set(state, folder)
    local chosen = {}
    for _, entry in ipairs(contents(folder).images or {}) do
        if entry.filename and not variant(entry) and for_devices(state, folder, entry) then
            local name = not newer_than_ios_6(entry) and entry.scale ~= "3x" and launch_name(folder, entry)
            if not name then
                warn("%s: %s is a launch image iOS 6 does not read", folder, entry.filename)
            else
                -- One made for every system comes before one which names its oldest, and a full screen before one
                -- cut for the status bar, which an application hiding the bar could not use.
                local rank = (entry["minimum-system-version"] and 0 or 2) + (entry.extent == "to-status-bar" and 0 or 1)
                if not chosen[name] or rank > chosen[name].rank then
                    chosen[name] = {entry = entry, rank = rank}
                end
            end
        end
    end
    if table.empty(chosen) then
        raise("%s holds no launch image iOS 6 reads", folder)
    end
    for _, name in ipairs(sorted(table.keys(chosen))) do
        local source, extension = source_file(folder, chosen[name].entry)
        if VECTORS[extension] then
            raise("%s: a launch image is a bitmap of the screen's size", source)
        end
        write_image(state, source, extension, claim(state, name, source), {scale = 1, copy = extension == ".png"})
    end
end

-- The sets of a folder of a catalog, and of the groups in it.
local function walk(state, folder, namespace)
    for _, child in ipairs(sorted(os.dirs(path.join(folder, "*")))) do
        local extension = path.extension(child)
        local name = path.basename(child)
        if extension == ".imageset" then
            image_set(state, child, namespace .. name)
        elseif extension == ".appiconset" then
            if state.icons[name] ~= nil then
                if state.icons[name] then
                    raise("%s and %s are both the app icon %s", state.icons[name], child, name)
                end
                state.icons[name] = child
            else
                warn("%s is not an app icon of the application, and is left out", child)
            end
        elseif extension == ".launchimage" then
            if name == state.launch_image then
                if state.launch_folder then
                    raise("%s and %s are both the launch image %s", state.launch_folder, child, name)
                end
                state.launch_folder = child
            else
                warn("%s is not the launch image of the application, and is left out", child)
            end
        elseif LEFT_OUT[extension] then
            warn("%s: the %s %s is not compiled yet (#119), and is left out", child, LEFT_OUT[extension], namespace .. name)
        elseif extension:endswith("set") or extension:endswith("atlas") or extension:endswith("stack")
               or extension == ".stickerpack" or extension == ".brandassets" then
            raise("%s: the compilation of a catalog for iOS 6 does not know a %s", child, extension:sub(2))
        else
            local properties = contents(child).properties or {}
            walk(state, child, properties["provides-namespace"] and namespace .. path.filename(child) .. "/" or namespace)
        end
    end
end

-- Icons given as the files themselves, one folder `name.alticon` each.
local function icon_folder(state, folder)
    local names = {}
    for _, file in ipairs(sorted(os.files(path.join(folder, "*")))) do
        if path.extension(file) ~= ".png" then
            raise("%s: an alternate icon is a .png file", file)
        end
        png_size(file)
        os.cp(file, claim(state, path.filename(file), file))
        names[(path.basename(file):gsub("~%a+$", ""):gsub("@%dx$", ""))] = true
    end
    if table.empty(names) then
        raise("%s holds no icon", folder)
    end
    local icons = {}
    for device in pairs(state.devices) do
        icons[device] = {CFBundleIconFiles = sorted(table.keys(names))}
    end
    return icons
end

-- Compiles the catalogs into opt.output, and returns what the application's Info.plist takes from them.
--
-- opt: output, catalogs, devices (of "iphone" and "ipad"), app_icon, alternate_app_icons, alternate_icon_folders,
-- launch_image, render_png and resvg.
function compile(opt)
    local state = {output = opt.output, render_png = opt.render_png, resvg = opt.resvg, devices = {}, outputs = {},
                   icons = {}, launch_image = opt.launch_image}
    for _, device in ipairs(opt.devices) do
        if not DEVICES[device] then
            raise("%s is not a device of iOS 6: iphone or ipad", device)
        end
        state.devices[device] = true
    end
    if table.empty(state.devices) then
        raise("the compilation of a catalog needs a device it is for")
    end
    local named = table.join(opt.app_icon and {opt.app_icon} or {}, opt.alternate_app_icons or {})
    for _, name in ipairs(named) do
        state.icons[name] = false
    end
    os.mkdir(opt.output)
    for _, catalog in ipairs(opt.catalogs) do
        if path.extension(catalog) ~= ".xcassets" then
            raise("%s is not an .xcassets catalog, which is all the compilation for iOS 6 takes", catalog)
        end
        if not os.isdir(catalog) then
            raise("%s is not a folder", catalog)
        end
        walk(state, catalog, "")
    end
    local info, alternates = {}, {}
    local function bundle_icons(device)
        local key = device == "ipad" and "CFBundleIcons~ipad" or "CFBundleIcons"
        info[key] = info[key] or {}
        return info[key]
    end
    for _, name in ipairs(named) do
        local folder = state.icons[name]
        if not folder then
            raise("no catalog holds the app icon set %s", name)
        end
        local icons = app_icon_set(state, folder, name)
        for device, icon in pairs(icons) do
            if name == opt.app_icon then
                bundle_icons(device).CFBundlePrimaryIcon = icon
            else
                alternates[name] = true
                bundle_icons(device).CFBundleAlternateIcons = bundle_icons(device).CFBundleAlternateIcons or {}
                bundle_icons(device).CFBundleAlternateIcons[name] = icon
            end
        end
    end
    for _, folder in ipairs(opt.alternate_icon_folders or {}) do
        local name = path.basename(folder)
        if alternates[name] or name == opt.app_icon then
            raise("%s and an app icon set are both the icon %s", folder, name)
        end
        alternates[name] = true
        for device, icon in pairs(icon_folder(state, folder)) do
            bundle_icons(device).CFBundleAlternateIcons = bundle_icons(device).CFBundleAlternateIcons or {}
            bundle_icons(device).CFBundleAlternateIcons[name] = icon
        end
    end
    if opt.launch_image then
        if not state.launch_folder then
            raise("no catalog holds the launch image set %s", opt.launch_image)
        end
        launch_image_set(state, state.launch_folder)
    end
    return info
end
