function main()
    local digest = import("digest", {rootdir = path.join(os.scriptdir(), "..", "modules"), anonymous = true})
    local root = path.join(os.scriptdir(), "..", "..")
    for _, recipe in ipairs(digest.recipes(root)) do
        os.mkdir(path.join(root, recipe.folder, "port"))
        io.writefile(path.join(root, recipe.folder, "port", "digest.lua"), digest.digest_file(recipe, digest.recipe_digest(root, recipe)))
        print("wrote %s", path.join(recipe.folder, "port", "digest.lua"))
    end
end
