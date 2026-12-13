-- The requirement key of an iPhoneOS SDK: a digest of what defines its content, not of the recipe's text.
-- Read by llvm's sdk config. It hashes pins.lua, the bytes of each patch, and port/digest.lua (the additions).
-- Changing an import, a comment or any other code of the recipe leaves the key unchanged.
function compute(recipe_dir)
    local pins = import("pins", {rootdir = path.join(recipe_dir, "port"), anonymous = true}).data()
    local parts = {}
    table.insert(parts, "pins=" .. hash.sha256(path.join(recipe_dir, "port", "pins.lua")))
    table.insert(parts, "digest=" .. hash.sha256(path.join(recipe_dir, "port", "digest.lua")))
    local patches = {}
    for _, version in ipairs(table.orderkeys(pins.patches)) do
        for _, file in ipairs(pins.patches[version]) do
            table.insert(patches, hash.sha256(path.join(recipe_dir, "patches", file)))
        end
    end
    table.insert(parts, "patches=" .. table.concat(patches, ","))
    return hash.strhash128(table.concat(parts, ";"))
end
