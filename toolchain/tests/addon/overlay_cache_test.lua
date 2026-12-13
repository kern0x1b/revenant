local workspace = import("workspace", {rootdir = path.join(os.scriptdir(), "..", "..", "modules"), anonymous = true})
local lowered = import("lowered", {rootdir = path.join(os.scriptdir(), "..", "..", "modules", "apple"), anonymous = true})
local cache = import("cache", {rootdir = path.join(os.scriptdir(), "..", "..", "modules"), anonymous = true})
local json = import("core.base.json")

local function next_build()
    return import("lowered", {rootdir = path.join(os.scriptdir(), "..", "..", "modules", "apple"), anonymous = true, nocache = true})
end

local function members(class)
    local set = lowered.parse("class " .. class .. "\n")
    set.weak_classes = {}
    return set
end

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
    local output = workspace.fresh("overlay-cache")
    os.rm(output)
    local armv7, arm64 = "armv7-apple-ios6.0", "arm64-apple-ios7.0"
    local out = lowered.build_folder(output, armv7)
    local other = lowered.build_folder(output, arm64)
    if out == other then
        table.insert(found, "two targets of one project share the overlay folder " .. out)
        return found
    end
    local elsewhere = path.join(output, "elsewhere")
    local kept = path.join(elsewhere, "kept.h")
    io.writefile(kept, "kept\n")
    os.mkdir(path.directory(out))
    os.ln(elsewhere, out)

    local first, second = members("NSDateInterval"), members("NSURLComponents")
    local function build(module, folder, set, target)
        return module.overlay(arguments.sdk, folder, set, nil, nil, target)
    end
    local vfs = build(lowered, out, first, armv7)
    local other_vfs = build(lowered, other, first, arm64)
    if os.islink(out) then
        table.insert(found, "the overlay folder is still a link, so the overlay is not built in it")
    end
    if not os.isfile(kept) or #os.filedirs(path.join(elsewhere, "*")) ~= 1 then
        table.insert(found, "building where a link was left wrote through the link into " .. elsewhere)
    end
    if vfs ~= path.join(out, "vfs.yaml") or other_vfs ~= path.join(other, "vfs.yaml") or not os.isfile(vfs) or not os.isfile(other_vfs) then
        table.insert(found, "an overlay call did not return the vfs.yaml of its folder: " .. tostring(vfs) .. ", " .. tostring(other_vfs))
        return found
    end
    table.join2(found, unresolved(vfs))
    table.join2(found, unresolved(other_vfs))

    local stamp, other_stamp = path.join(out, "input.digest"), path.join(other, "input.digest")
    local marked = io.readfile(stamp)
    local built_at, other_built_at = os.mtime(stamp), os.mtime(other_stamp)
    os.sleep(1100)
    build(next_build(), out, first, armv7)
    build(next_build(), other, first, arm64)
    build(next_build(), out, first, armv7)
    if os.mtime(stamp) ~= built_at or os.mtime(other_stamp) ~= other_built_at then
        table.insert(found, "building two targets in turn rebuilt an overlay that was current")
    end

    local stale = path.join(out, "include", "stale.h")
    io.writefile(stale, "stale\n")
    local function folders()
        return table.concat(table.join(os.dirs(path.join(output, "*")), os.dirs(path.join(path.directory(out), "*"))), "\n")
    end
    local before = folders()
    build(lowered, out, second, armv7)
    local changed = io.readfile(stamp)
    if changed == marked then
        table.insert(found, "a changed member list did not rebuild the overlay in its folder")
    end
    if os.isfile(stale) then
        table.insert(found, "the rebuild left a file the new input does not make: " .. stale)
    end
    if folders() ~= before then
        table.insert(found, "a changed member list made a new folder: " .. folders())
    end
    local shared = path.join(cache.store(), "lowered", changed:split("\n")[1])
    if os.isdir(shared) then
        table.insert(found, "a changed member list added a folder to the store: " .. shared)
    end
    if os.mtime(other_stamp) ~= other_built_at then
        table.insert(found, "rebuilding one target's overlay rebuilt the other's")
    end
    table.join2(found, unresolved(vfs))

    build(lowered, out, first, armv7)
    if io.readfile(stamp) ~= marked then
        table.insert(found, "a call that returned to an earlier input was answered from memory, and the folder kept the later one")
    end
    return found
end
