local workspace = import("workspace", {rootdir = path.join(os.scriptdir(), "..", "..", "modules"), anonymous = true})
local lowered = import("lowered", {rootdir = path.join(os.scriptdir(), "..", "..", "modules", "apple"), anonymous = true})
local json = import("core.base.json")

local function unresolved(vfs)
    local missing, total = {}, 0
    local function visit(node)
        if node["external-contents"] then
            total = total + 1
            if not os.isfile(node["external-contents"]) and #missing < 5 then
                table.insert(missing, node["external-contents"])
            end
        end
        for _, child in ipairs(node.contents or {}) do
            visit(child)
        end
    end
    for _, root in ipairs(json.decode(io.readfile(vfs)).roots) do
        visit(root)
    end
    if total == 0 or #missing > 0 then
        return "every file the built vfs.yaml names resolves (" .. total .. " named), and some do not: " .. table.concat(missing, ", ")
    end
end

function failures(arguments)
    local found = {}
    local output = workspace.run("overlay-cache")
    os.rm(output)
    local out = path.join(output, "overlay")
    local elsewhere = path.join(output, "elsewhere")
    local kept = path.join(elsewhere, "kept.h")
    io.writefile(kept, "kept\n")
    os.ln(elsewhere, out)

    local vfs = lowered.overlay(arguments.sdk, out, nil, nil, nil, "armv7-apple-ios6.0")
    if os.islink(out) then
        table.insert(found, "the overlay folder is still a link, so the overlay is not built in it")
    end
    if not os.isfile(kept) or #os.filedirs(path.join(elsewhere, "*")) ~= 1 then
        table.insert(found, "building where a link was left wrote through the link into " .. elsewhere)
    end
    if vfs ~= path.join(out, "vfs.yaml") or not os.isfile(vfs) then
        table.insert(found, "the overlay call did not return the vfs.yaml of its folder: " .. tostring(vfs))
        return found
    end
    table.join2(found, unresolved(vfs))
    local armv7 = os.files(path.join(out, "**", "armv7-apple-ios.swiftinterface"))
    if #armv7 == 0 then
        table.insert(found, "the armv7 overlay holds no armv7 interface, so the rebuild below measures nothing")
    end

    local stamp = path.join(out, "input.digest")
    local marked = io.readfile(stamp)
    local built_at = os.mtime(stamp)
    os.sleep(1100)
    lowered.overlay(arguments.sdk, out, nil, nil, nil, "armv7-apple-ios6.0")
    if os.mtime(stamp) ~= built_at then
        table.insert(found, "a second call of the same input rebuilt the current overlay")
    end

    lowered.overlay(arguments.sdk, out)
    if io.readfile(stamp) == marked then
        table.insert(found, "a changed input did not rebuild the overlay in its folder")
    end
    for _, file in ipairs(armv7) do
        if os.isfile(file) then
            table.insert(found, "the rebuild left a file the new input does not make: " .. file)
        end
    end
    table.join2(found, unresolved(vfs))
    return found
end
