local lowered = import("revenant.apple.lowered", {anonymous = true})
local data = import("revenant.data", {anonymous = true})

function main()
    local src = path.absolute(path.join(os.scriptdir(), "..", "src"))
    local lowering = data.src("lowering")
    local parsed = lowered.read_members(path.join(lowering, "lowered-members.txt"))
    local device = lowered.read_device_members(path.join(lowering, "device-members.txt"))
    local shadows = lowered.shadowed_classes(src, parsed, device)
    local file = path.join(lowering, "shadowed-classes.txt")
    io.writefile(file, lowered.shadowed_text(shadows))
    print(file)
end
