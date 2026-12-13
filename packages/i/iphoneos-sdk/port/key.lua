-- The requirement key of an iPhoneOS SDK: a digest of what defines its content, not of the recipe's text.
-- Read by llvm's sdk config through includes(), so it reads files only: the pins (port/pins.lua), the
-- additions (port/digest.lua) and the bytes of each patch. Changing an import, a comment or any other
-- code of the recipe leaves the key unchanged; changing a pin or a patch changes it.
function compute(recipe_dir)
    local parts = {}
    table.insert(parts, "pins=" .. hash.sha256(path.join(recipe_dir, "port", "pins.lua")))
    table.insert(parts, "digest=" .. hash.sha256(path.join(recipe_dir, "port", "digest.lua")))
    local patches = {}
    local files = os.files(path.join(recipe_dir, "patches", "*.patch"))
    table.sort(files)
    for _, file in ipairs(files) do
        table.insert(patches, hash.sha256(file))
    end
    table.insert(parts, "patches=" .. table.concat(patches, ","))
    return hash.strhash128(table.concat(parts, ";"))
end
