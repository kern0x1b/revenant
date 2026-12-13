-- The llvm requirement key of the iPhoneOS SDK depends on what defines the SDK's content, not on the recipe's text:
-- an edit to an import or a comment of iphoneos-sdk/xmake.lua keeps the key; a changed pin or patch changes it.
import("fixtures")

local SDK = path.join(os.scriptdir(), "..", "..", "..", "packages", "i", "iphoneos-sdk")

local function key(folder)
    return import("key", {rootdir = path.join(folder, "port"), anonymous = true}).compute(folder)
end

function failures(opt)
    local found = {}
    local work = fixtures.scratch()
    local folder = path.join(work, "iphoneos-sdk")
    os.cp(SDK, folder)

    local before = key(folder)
    if not before or before == "" then
        table.insert(found, "the SDK key is empty")
        os.tryrm(work)
        return found
    end

    local recipe = path.join(folder, "xmake.lua")
    local original = io.readfile(recipe)
    io.writefile(recipe, original .. "\n-- a comment, and an import that only renames a module\nlocal unused = import(\"data\", {anonymous = true})\n")
    if key(folder) ~= before then
        table.insert(found, "an edit to iphoneos-sdk/xmake.lua that changes only a comment or an import changed the key")
    end
    io.writefile(recipe, original)

    local pins = path.join(folder, "port", "pins.lua")
    local pinned = io.readfile(pins)
    io.writefile(pins, (pinned:gsub("5e0fd3f01266cce4ce012d4a99b38eb56578fca40d09edc81cd83dee958202fb", "0000000000000000000000000000000000000000000000000000000000000000", 1)))
    if key(folder) == before then
        table.insert(found, "a changed pinned checksum left the SDK key unchanged")
    end
    io.writefile(pins, pinned)

    local patch = path.join(folder, "patches", "16.4-driverkit-22-availability.patch")
    local patched = io.readfile(patch)
    io.writefile(patch, patched .. "\n")
    if key(folder) == before then
        table.insert(found, "a changed patch left the SDK key unchanged")
    end
    io.writefile(patch, patched)

    if key(folder) ~= before then
        table.insert(found, "restoring the inputs did not restore the SDK key")
    end
    os.tryrm(work)
    return found
end
