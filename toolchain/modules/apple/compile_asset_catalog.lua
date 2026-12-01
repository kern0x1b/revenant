-- The compilation of the asset catalogs of an application for iOS 6, which has no compiled catalog.
--
-- `xmake lua compile_asset_catalog.lua --render-png PROGRAM --resvg PROGRAM --compile FOLDER
-- --minimum-deployment-target VERSION --platform NAME --target-device DEVICE... [--app-icon NAME]
-- [--alternate-app-icon NAME]... [--alternate-icons FOLDER.alticon]... [--launch-image NAME]
-- [--output-partial-info-plist FILE] CATALOG.xcassets...`, as the asset catalog action of a build runs it. The options
-- have the names actool gives them. apple.asset_catalog says what is written.

import("core.base.json")
import("apple.asset_catalog", {rootdir = path.join(os.scriptdir(), "..")})

local ONCE = {["--render-png"] = "render_png", ["--resvg"] = "resvg", ["--compile"] = "output",
              ["--minimum-deployment-target"] = "minimum", ["--platform"] = "platform", ["--app-icon"] = "app_icon",
              ["--launch-image"] = "launch_image", ["--output-partial-info-plist"] = "partial_info"}
local REPEATED = {["--target-device"] = "devices", ["--alternate-app-icon"] = "alternate_app_icons",
                  ["--alternate-icons"] = "alternate_icon_folders"}
local NEEDED = {"--render-png", "--resvg", "--compile", "--minimum-deployment-target", "--platform"}

local function parsed(arguments)
    local values = {devices = {}, alternate_app_icons = {}, alternate_icon_folders = {}, catalogs = {}}
    local index = 1
    while index <= #arguments do
        local option, value = arguments[index], arguments[index + 1]
        if not option:startswith("-") then
            table.insert(values.catalogs, option)
            index = index + 1
        elseif REPEATED[option] and value then
            table.insert(values[REPEATED[option]], value)
            index = index + 2
        elseif ONCE[option] and value and not values[ONCE[option]] then
            values[ONCE[option]] = value
            index = index + 2
        else
            raise("%s is not an option with a value that the compilation of a catalog takes", option)
        end
    end
    for _, option in ipairs(NEEDED) do
        if not values[ONCE[option]] then
            raise("the compilation of a catalog needs %s", option)
        end
    end
    if values.platform ~= "iphoneos" and values.platform ~= "iphonesimulator" then
        raise("%s is not a platform of iOS", values.platform)
    end
    return values
end

function main(...)
    local values = parsed({...})
    local info = asset_catalog.compile(values)
    if values.partial_info then
        -- plutil converts the file in place, so the action writes nothing but its outputs.
        io.writefile(values.partial_info, table.empty(info) and "{}" or json.encode(info))
        os.vrunv("plutil", {"-convert", "xml1", values.partial_info})
    end
end
