-- The signature of a bundle's code with ldid, as `xmake build` signs it.
--
-- `xmake lua sign_bundle.lua --ldid LDID [--entitlements FILE] (--target_to_sign BUNDLE | --directory_to_sign FOLDER)`,
-- as the bundling action of a build runs it. A bundle's executable is signed, with the entitlements when they are
-- given. A folder is a bundle's Frameworks/: every library and framework in it is signed, and one which is not there
-- holds nothing.

import("core.base.json")
import("apple.signing", {rootdir = path.join(os.scriptdir(), "..")})

local OPTIONS = {["--ldid"] = true, ["--entitlements"] = true, ["--target_to_sign"] = true, ["--directory_to_sign"] = true}

local function parsed(arguments)
    local values = {}
    for index = 1, #arguments, 2 do
        local option, value = arguments[index], arguments[index + 1]
        if not OPTIONS[option] or not value then
            raise("%s is not an option with a value that the signing of a bundle takes", option)
        end
        values[option] = value
    end
    if not values["--ldid"] or (not values["--target_to_sign"]) == (not values["--directory_to_sign"]) then
        raise("the signing of a bundle needs --ldid and one of --target_to_sign and --directory_to_sign")
    end
    return values
end

local function executable(bundle)
    local info = path.join(bundle, "Info.plist")
    if not os.isfile(info) then
        raise("%s has no Info.plist, which names what of it is signed", bundle)
    end
    local name = json.decode(os.iorunv("plutil", {"-convert", "json", "-o", "-", info})).CFBundleExecutable
    local file = name and path.join(bundle, name)
    if not file or not os.isfile(file) then
        raise("%s: CFBundleExecutable names no file of the bundle", info)
    end
    return file
end

function main(...)
    local values = parsed({...})
    local ldid = values["--ldid"]
    local bundle = values["--target_to_sign"]
    if bundle then
        signing.sign(ldid, executable(bundle), {entitlements = values["--entitlements"]})
        return
    end
    local folder = values["--directory_to_sign"]
    for _, nested in ipairs(os.filedirs(path.join(folder, "*"))) do
        signing.sign(ldid, os.isdir(nested) and executable(nested) or nested)
    end
end
