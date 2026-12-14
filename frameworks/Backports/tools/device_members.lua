local lowered = import("revenant.apple.lowered", {anonymous = true})
local workspace = import("revenant.workspace", {anonymous = true})

function main()
    local inventory = lowered.inventory_file()
    local set = lowered.device_members_of(workspace.sdk(), inventory)
    io.writefile(lowered.device_members_file(), lowered.device_text(set))
    print(lowered.device_members_file())
end
