local lowered = import("revenant.apple.lowered", {anonymous = true})
local workspace = import("revenant.workspace", {anonymous = true})
local data = import("revenant.data", {anonymous = true})

function main()
    local inventory = lowered.inventory_file()
    local set = lowered.device_members_of(workspace.sdk(), inventory)
    local file = path.join(data.src("lowering"), "device-members.txt")
    io.writefile(file, lowered.device_text(set))
    print(file)
end
