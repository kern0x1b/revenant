-- Heavy cache items that never change once complete: the device dyld releases, the firmware root filesystems,
-- the kernelcaches and the firmware catalog. A checkout that needs one, and lacks it, takes it from another
-- checkout of this repository that holds it: a copy on write (cp -cR, APFS clones, no disk space), never a copy of
-- the bytes. Each consumer asks for its own item when it needs it (configure for the dyld releases, the firmware
-- commands for the rest), so nothing is cloned that nobody reads.
import("byteorder")
import("exclusive")
import("cache")

local LOCK = ".clone.lock"
local STAGING = ".clone-"
local STALE_AFTER = 3600

-- An item: folder is its place under the cache (for example "dyld" or "firmware/rootfs"), pattern the entries
-- inside it (a glob relative to the folder, such as "*" or "*/*"), and complete(entry) tells an entry is whole.
function item(folder, pattern, complete)
    return {folder = folder, pattern = pattern, complete = complete}
end

-- The worktrees of the repository, from git's listing of the main checkout.
function worktrees(porcelain)
    local found = {}
    for line in porcelain:gmatch("[^\n]+") do
        local folder = line:match("^worktree (.+)$")
        if folder then
            table.insert(found, folder)
        end
    end
    return found
end

-- Names the checkouts to clone from, instead of the worktrees of the repository: a colon-separated list, and an
-- empty value names none. Tests set it so that they see only the checkouts they make.
local CHECKOUTS_VARIABLE = "REVENANT_CLONE_CHECKOUTS"

-- The folders of other checkouts that hold this item: their own cache (.cache) and the private ones (.cache-*).
function sources(what, here, listing)
    local named = os.getenv(CHECKOUTS_VARIABLE)
    local checkouts
    if named then
        checkouts = {}
        for checkout in named:gmatch("[^:]+") do
            table.insert(checkouts, checkout)
        end
    else
        listing = listing or os.iorunv("git", {"-C", cache.checkout(), "worktree", "list", "--porcelain"})
        checkouts = worktrees(listing)
    end
    local found = {}
    for _, checkout in ipairs(checkouts) do
        local folders = {path.join(checkout, ".cache", what.folder)}
        local others = os.dirs(path.join(checkout, ".cache-*", what.folder))
        byteorder.sort(others)
        for _, folder in ipairs(table.join(folders, others)) do
            if path.normalize(folder) ~= path.normalize(here or "") and os.isdir(folder) then
                table.insert(found, folder)
            end
        end
    end
    return found
end

-- The volume of a folder: its mount point (from df -P) and whether that volume is APFS. Two folders are on one
-- volume when their mount points are equal; the device number is not a test, because "/" and the Data volume
-- share it while they are two volumes. cp -c copies the bytes on a volume that is not APFS, so a clone is refused.
function volume_of(folder)
    local line = os.iorunv("df", {"-P", folder}):split("\n", {plain = true})[2] or ""
    local mount = line:match("^%S+%s+%d+%s+%d+%s+%d+%s+%d+%%%s+(.+)$")
    if not mount then
        raise("cannot tell the volume of %s: df -P gave %q", folder, line)
    end
    mount = mount:trim()
    local info = os.iorunv("diskutil", {"info", mount})
    return {mount = mount, apfs = info:match("File System Personality:%s*(%S+)") == "APFS"}
end

-- Whether a source is the cache of a checkout of this repository: the top of a git worktree that holds xmakew,
-- with its cache folder (.cache or .cache-*) at the top, and no cache folder inside another one (a scratch
-- folder that happens to hold a cache is not a checkout). Anything else is refused before a copy.
function checkout_source(source)
    local top = try { function () return os.iorunv("git", {"-C", source, "rev-parse", "--show-toplevel"}):trim() end }
    if not top or top == "" or not os.isfile(path.join(top, "xmakew")) then
        return false
    end
    local inside = path.relative(path.normalize(source), path.normalize(top))
    return inside:match("^%.cache[^/]*/") ~= nil and not inside:find("/.cache", 1, true)
end

function remove_staging(folder)
    if not (os.exists(folder) or os.islink(folder)) then
        return
    end
    if os.execv("find", {"-P", folder, "-type", "d", "!", "-perm", "-u+w", "-exec", "chmod", "u+w", "{}", "+"}, {try = true}) ~= 0 then
        raise("cannot make the staging folder %s writable", folder)
    end
    if os.execv("rm", {"-rf", "--", folder}, {try = true}) ~= 0 then
        raise("cannot remove the staging folder %s", folder)
    end
    if os.exists(folder) or os.islink(folder) then
        raise("cannot remove the staging folder %s: it is still there", folder)
    end
end

local function remove_log(log)
    if not os.exists(log) then
        return true
    end
    if os.execv("rm", {"-f", "--", log}, {try = true}) ~= 0 then
        return false
    end
    return not os.exists(log)
end

local function fail_clone(source, staging, log, reason)
    local log_gone = remove_log(log)
    local removal_reason
    local removed = try {
        function ()
            remove_staging(staging)
            return true
        end,
        catch {
            function (errors)
                removal_reason = tostring(errors)
            end
        }
    }
    if not removed or not log_gone then
        raise("cannot clone %s into %s: %s; staging %s; log %s", source, staging, reason, removed and "removed" or removal_reason, log_gone and "removed" or "still there")
    end
    raise("cannot clone %s into %s: %s", source, staging, reason)
end

-- Copies source to target as copy-on-write clones. The source must be the cache of a checkout of this repository
-- (checkout_source), and the clone needs APFS on the volume of the source and of the target, both on one volume,
-- so the target is moved into place without a copy. Every refusal comes before cp runs. opt.volume_of replaces
-- volume_of (tests inject the volumes). Returns whether this call placed the clone (false when target was made
-- meanwhile by another run).
function clone(source, target, here, opt)
    local volume = opt and opt.volume_of or volume_of
    if not os.exists(source) then
        raise("cannot clone %s: it does not exist", source)
    end
    if not checkout_source(source) then
        raise("cannot clone %s: it is not the cache of a checkout of this repository (a .cache folder at the top of a checkout that holds xmakew)", source)
    end
    local parent = path.directory(target)
    os.mkdir(parent)
    local from, into = volume(source), volume(parent)
    if not from.apfs then
        raise("cannot clone %s: its volume %s is not APFS, and cp -c would copy the bytes; clones need APFS for the cache of every checkout", source, from.mount)
    end
    if not into.apfs then
        raise("cannot clone %s into %s: its volume %s is not APFS, and cp -c would copy the bytes; the cache of this checkout must be on APFS", source, target, into.mount)
    end
    if from.mount ~= into.mount then
        raise("cannot clone %s into %s: different volumes (%s and %s), and a real copy is too large", source, target, from.mount, into.mount)
    end
    local staging = path.join(parent, STAGING .. hash.uuid():sub(1, 8))
    local log = staging .. ".log"
    local status = os.execv("cp", {"-cR", source, staging}, {try = true, stdout = log, stderr = log})
    if status ~= 0 then
        local reason = (io.readfile(log) or ""):trim()
        fail_clone(source, staging, log, "cp -cR failed: " .. (reason == "" and "no reason given" or reason))
    end
    if not remove_log(log) then
        remove_staging(staging)
        raise("cannot remove the clone log %s", log)
    end
    return exclusive.run(path.join(here, LOCK), "the caches of " .. path.filename(here), function ()
        if os.exists(target) then
            remove_staging(staging)
            return false
        end
        os.mv(staging, target)
        return true
    end)
end

-- Removes the staging folders of clones that were left by a run that did not finish.
local function sweep(here)
    for _, folder in ipairs(table.join(os.dirs(path.join(here, STAGING .. "*")), os.dirs(path.join(here, "*", STAGING .. "*")))) do
        if os.time() - os.mtime(folder) > STALE_AFTER then
            remove_staging(folder)
        end
    end
end

-- Clones into here the entries of an item that another checkout holds and this one lacks. opt.here is the folder
-- of the item in this checkout, opt.sources the folders of the others, opt.only the entries wanted (a set of
-- names relative to the item), and an entry that is partial here is reported in skipped, not replaced.
-- @return cloned: {release, from} per clone; skipped: name -> the target that is partial
function provision(what, opt)
    opt = opt or {}
    local here = opt.here or path.join(cache.root(), what.folder)
    local cloned, skipped = {}, {}
    os.mkdir(here)
    sweep(here)
    for _, source in ipairs(opt.sources or sources(what, here)) do
        local entries = os.filedirs(path.join(source, what.pattern))
        byteorder.sort(entries)
        for _, entry in ipairs(entries) do
            local name = path.relative(entry, source)
            local hidden = name:find("^%.") or name:find("/%.")
            if not hidden and (not opt.only or opt.only[name]) and what.complete(entry) then
                local target = path.join(here, name)
                if not os.exists(target) then
                    if clone(entry, target, here, {volume_of = opt.volume_of}) then
                        table.insert(cloned, {release = name, from = entry})
                    end
                elseif not what.complete(target) then
                    skipped[name] = target
                end
            end
        end
    end
    return cloned, skipped
end
