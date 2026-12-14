import("fixtures")

function failures(opt)
    local cache = import("cache", {rootdir = opt.modules, anonymous = true})
    local found = {}
    local folder = fixtures.scratch()
    local checkout = path.join(folder, "checkout")
    local wanted = {path.join(checkout, "build"), path.join(checkout, "tools", "demo", "build")}
    for _, dir in ipairs(wanted) do
        os.mkdir(dir)
    end
    io.writefile(path.join(checkout, ".gitignore"), "build/\n")
    os.iorunv("git", {"-C", checkout, "init", "-q"})
    local listed = {}
    for _, output in ipairs(cache.build_outputs(checkout)) do
        listed[output.folder] = true
    end
    for _, dir in ipairs(wanted) do
        if not listed[dir] then
            table.insert(found, "an ignored build folder of the checkout, or of a folder of its first two levels, is a build output: " .. dir)
        end
    end
    os.tryrm(folder)
    return found
end
