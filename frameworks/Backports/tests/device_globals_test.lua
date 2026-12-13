local dyld = import("@addon.revenant.apple.dyld", {anonymous = true})

local TOOLS = path.absolute(path.join(os.scriptdir(), "..", "tools"))
local RELEASE = "6.1.3"

local function trim(text)
    return (string.gsub(string.gsub(text, "^%s+", ""), "%s+$", ""))
end

local function table_of(file)
    local full = path.join(TOOLS, file)
    assert(os.isfile(full), file .. " is missing from tools: run ./xmakew l -P . frameworks/Backports/tools/generate.lua device-globals")
    local set, count = {}, 0
    for line in io.lines(full) do
        if string.sub(line, 1, 1) ~= "#" and line ~= "" then
            local name, install = string.match(line, "^([^\t]+)\t([^\t]+)$")
            assert(name, "a malformed row in tools/" .. file .. ": " .. line)
            assert(set[name] == nil, "a global listed twice in tools/" .. file .. ": " .. name)
            set[name] = install
            count = count + 1
        end
    end
    return set, count
end

local function cache_file()
    return path.join(dyld.root(), RELEASE, "dyld_shared_cache_armv7")
end

local function check_exported(rows, cache, file)
    local missing, count = {}, 0
    for name, install in pairs(rows) do
        count = count + 1
        local library = cache.libraries[install]
        if library == nil or library.exports["_" .. name] == nil then
            table.insert(missing, name .. " in " .. install)
        end
    end
    table.sort(missing)
    assert(#missing == 0, "the iOS " .. RELEASE .. " cache does not export these globals at their image, so " .. file .. " is stale: " .. table.concat(missing, "; "))
    return count
end

local device, device_count = table_of("device-globals.txt")
local unlisted, unlisted_count = table_of("device-unlisted.txt")
for name in pairs(unlisted) do
    assert(device[name] == nil, name .. " is in both device-globals.txt and device-unlisted.txt")
end
local cachefile = cache_file()
assert(os.isfile(cachefile), "no iOS " .. RELEASE .. " dyld cache at " .. cachefile .. ": the device globals are checked against it")
local cache = dyld.load(cachefile)
local listed = check_exported(device, cache, "device-globals.txt")
local unlisted_listed = check_exported(unlisted, cache, "device-unlisted.txt")
print(string.format("device_globals: the iOS %s cache exports all %d device-globals.txt rows at their listed images and all %d device-unlisted.txt rows at theirs",
    RELEASE, listed, unlisted_listed))
