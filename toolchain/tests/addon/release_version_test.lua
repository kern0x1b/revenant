import("fixtures")

function failures(opt)
    local shared = import("apple.shared_runtime", {rootdir = opt.modules, anonymous = true})
    local found = {}
    local folder = fixtures.scratch()
    local installed = path.join(folder, "VERSION")
    local recipe = path.join(folder, "xmake.lua")
    io.writefile(recipe, 'add_versions("v0.3.3", "aa")\nadd_versions("v0.10.1", "bb")\nadd_versions("v0.9.0", "cc")\n')
    if shared.released_version(installed, recipe) ~= "0.10.1" then
        table.insert(found, "without an installed VERSION, the release is the newest one the recipe names")
    end
    io.writefile(installed, "0.11.0\n")
    if shared.released_version(installed, recipe) ~= "0.11.0" then
        table.insert(found, "an installed VERSION is the release, whatever the recipe names")
    end
    os.tryrm(folder)
    return found
end
