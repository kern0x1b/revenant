import("fixtures")

local EXPECT = {
    same_result = "true",
    same_content = "keep",
    link_before = "yes:target.txt",
    link_result = "true",
    link_after = "yes:target.txt",
    link_target = "payload",
    walk_result = "false",
}

function failures(opt)
    local found = {}
    local folder = fixtures.scratch()
    local probe = path.join(opt.modules, "..", "tests", "addon", "clone_copy_probe.lua")
    local log = path.join(folder, "probe.out")
    local code = os.execv(os.programfile(), {"l", probe, folder}, {curdir = folder, try = true, stdout = log, stderr = log})
    local text = io.readfile(log) or ""
    if code ~= 0 then
        table.insert(found, "the clone probe exited " .. tostring(code) .. ": " .. text:sub(1, 400))
    end
    local seen = {}
    for line in text:gmatch("[^\n]+") do
        local name, value = line:match("^([%w_]+)\t(.*)$")
        if name then
            seen[name] = value
            if EXPECT[name] and value ~= EXPECT[name] then
                table.insert(found, string.format("%s is %q, expected %q", name, value, EXPECT[name]))
            end
        end
    end
    for name in pairs(EXPECT) do
        if not seen[name] then
            table.insert(found, name .. " printed nothing")
        end
    end
    os.tryrm(folder)
    return found
end
