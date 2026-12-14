import("byteorder", {rootdir = path.join(os.scriptdir(), "..", "modules", "revenant")})

function main()
    local dyld = import("apple.dyld", {rootdir = path.join(os.scriptdir(), "..", "modules", "revenant"), anonymous = true})
    local firmware = import("apple.firmware", {rootdir = path.join(os.scriptdir(), "..", "modules", "revenant"), anonymous = true})
    local held
    for _, release in ipairs({"6.0", "6.1.3"}) do
        local cachefile = firmware.cache_of("armv7", release)
        local names = {}
        for install in pairs(dyld.load(cachefile).images) do
            if not held or held[install] then
                names[install] = true
            end
        end
        held = names
    end
    local lines = table.keys(held)
    byteorder.sort(lines)
    local output = path.join(os.scriptdir(), "..", "src", "iphoneos-sdk", "inventory", "ios6.txt")
    os.mkdir(path.directory(output))
    io.writefile(output, table.concat({
        "# The install names the iOS 6.0 and iOS 6.1.3 releases both hold, from their dyld shared caches (armv7).",
        "# Written by toolchain/tools/sdk_inventory.lua; a library not listed here is one iOS 6 lacks.",
    }, "\n") .. "\n" .. table.concat(lines, "\n") .. "\n")
    print("%s: %d install names", output, #lines)
end
