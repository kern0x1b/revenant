import("fixtures")

local function populate(root, text)
    os.mkdir(path.join(root, "System", "Library"))
    io.writefile(path.join(root, "System", "Library", "libsystem.txt"), text)
end

function failures(opt)
    local found = {}
    local sdk = import("apple.sdk", {rootdir = opt.modules, anonymous = true})
    local folder = fixtures.scratch()
    local first = path.join(folder, "first")
    local second = path.join(folder, "second")
    populate(first, "one")
    populate(second, "one")
    if sdk.sdk_identity(first) ~= sdk.sdk_identity(second) then
        table.insert(found, "SDK folders with the same files must have the same identity")
    end
    local changed = path.join(folder, "changed")
    populate(changed, "two")
    if sdk.sdk_identity(first) == sdk.sdk_identity(changed) then
        table.insert(found, "an SDK whose file changed must have another identity")
    end
    os.tryrm(folder)
    return found
end
