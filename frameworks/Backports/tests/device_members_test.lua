local lowered = import("@addon.revenant.apple.lowered", {anonymous = true})
local workspace = import("@addon.revenant.workspace", {anonymous = true})

function main()
    local inventory = lowered.inventory_file()
    assert(os.isfile(inventory), "device_members_test: no iOS 6.0 inventory at " .. inventory
           .. "; run `xmake firmware --arch=armv7 fetch 6.0`, without which the committed device-members.txt cannot be checked against it")
    local committed = io.readfile(lowered.device_members_file())
    local expected = lowered.device_text(lowered.device_members_of(workspace.sdk(), inventory))
    assert(committed == expected, "frameworks/Backports/tools/device-members.txt no longer matches the iOS 6.0 inventory: run "
           .. "./xmakew l -P . frameworks/Backports/tools/device_members.lua and commit the result")
end
