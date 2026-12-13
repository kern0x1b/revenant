-- Tells whether a configure must be clean because a recipe's digest changed.
--
-- xmake keeps a package's install under the hash of its configs. A readonly digest config is a
-- default that comes from a recipe's port/digest.lua, and a configure without -c does not reinstall
-- the package when that default changes: the project's package cache keeps the old install. So
-- xmakew runs `f -c` whenever the digests of the recipes differ from the ones the last successful
-- configure recorded.
--
--   xmake lua toolchain/tools/recipe_stamp.lua check  <root> <stamp>   exit 0: unchanged, exit 1: clean configure needed
--   xmake lua toolchain/tools/recipe_stamp.lua record <root> <stamp>   record the digests after a successful configure

local byteorder = import("byteorder", {rootdir = path.join(os.scriptdir(), "..", "modules"), anonymous = true})

local function digests(root)
    local files = os.files(path.join(root, "packages", "*", "*", "port", "digest.lua"))
    byteorder.sort(files)
    local parts = {}
    for _, file in ipairs(files) do
        table.insert(parts, file:sub(#root + 2))
        table.insert(parts, io.readfile(file))
    end
    return hash.strhash128(table.concat(parts, "\n"))
end

function main(action, root, stamp)
    if action == "check" then
        local same = os.isfile(stamp) and io.readfile(stamp) == digests(root)
        os.exit(same and 0 or 1)
    elseif action == "record" then
        os.mkdir(path.directory(stamp))
        io.writefile(stamp, digests(root))
    else
        raise("usage: recipe_stamp.lua check|record <root> <stamp>")
    end
end
