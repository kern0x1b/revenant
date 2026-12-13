import("fixtures")

-- reserve: a write is let through when the free space of the cache's volume holds it, and refused, naming the
-- write and the cache, when it does not
function failures(arguments)
    local found = {}
    local cache = import("cache", {rootdir = arguments.modules, anonymous = true})
    local folder = fixtures.scratch()
    local asked
    local function one_megabyte(base)
        asked = base
        return 1024
    end
    local room = path.join(folder, "room")
    local fits = fixtures.refusal(function () cache.reserve(1024 * 1024, "a write that fits", {root = room, free_kib = one_megabyte}) end)
    if fits or asked ~= room then
        table.insert(found, "a write that the free space holds is let through, by the free space of the cache's volume: " .. tostring(fits))
    end
    local short = fixtures.refusal(function () cache.reserve(1024 * 1024 + 1, "an oversized write", {root = room, free_kib = one_megabyte}) end)
    if not short or not short:find("an oversized write", 1, true) or not short:find(room, 1, true) then
        table.insert(found, "a write past the free space fails naming the write and the cache: " .. tostring(short))
    end
    os.tryrm(folder)
    return found
end
