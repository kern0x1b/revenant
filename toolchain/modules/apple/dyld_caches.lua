import("byteorder", {rootdir = path.join(os.scriptdir(), "..")})
import("workspace", {rootdir = path.join(os.scriptdir(), "..")})
import("exclusive", {rootdir = path.join(os.scriptdir(), "..")})

local SHARED_CACHE = "^dyld_shared_cache_[%w_]+$"
local HASHED_BELOW = 32 * 1024 * 1024
local STALE_AFTER = 3600
local CLONE_SPACE_MINIMUM = 8 * 1024 * 1024
local CLONE_SPACE_FRACTION = 2

function root()
    return path.join(workspace.home(), "dyld")
end

function complete(folder)
    if not os.isdir(folder) then
        return false
    end
    for _, file in ipairs(os.files(path.join(folder, "dyld_shared_cache_*"))) do
        if path.filename(file):match(SHARED_CACHE) and os.isfile(file .. ".source") then
            return true
        end
    end
    return #os.dirs(path.join(folder, "libraries_*")) > 0
end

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

local function roots_of(checkout)
    local found = {}
    local plain = path.join(checkout, ".cache", "dyld")
    if os.isdir(plain) then
        table.insert(found, plain)
    end
    local others = os.dirs(path.join(checkout, ".cache-*", "dyld"))
    byteorder.sort(others)
    return table.join(found, others)
end

function sources(here, listing)
    listing = listing or os.iorunv("git", {"-C", workspace.root(), "worktree", "list", "--porcelain"})
    local found = {}
    for _, checkout in ipairs(worktrees(listing)) do
        for _, folder in ipairs(roots_of(checkout)) do
            if path.normalize(folder) ~= path.normalize(here) then
                table.insert(found, folder)
            end
        end
    end
    return found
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

local function free_kib(folder)
    for line in os.iorunv("df", {"-k", folder}):gmatch("[^\n]+") do
        local available = line:match("^%S+%s+%d+%s+(%d+)")
        if available then
            return tonumber(available)
        end
    end
    raise("cannot read the free space of %s", folder)
end

function check_clone_space(folder, parent, before, after)
    local bytes = 0
    for _, file in ipairs(os.files(path.join(folder, "**"))) do
        bytes = bytes + os.filesize(file)
    end
    if bytes < CLONE_SPACE_MINIMUM then
        return
    end
    local taken = (before - after) * 1024
    if taken > bytes / CLONE_SPACE_FRACTION then
        raise("cp -c did not clone %s into %s: %d KiB of free space disappeared for %d KiB of caches", folder, parent, before - after, bytes // 1024)
    end
end

local function fail_clone(folder, staging, log, reason)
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
        raise("cannot clone the device cache %s into %s: %s; staging %s; log %s", folder, staging, reason, removed and "removed" or removal_reason, log_gone and "removed" or "still there")
    end
    raise("cannot clone the device cache %s into %s: %s", folder, staging, reason)
end

function clone(folder, target, here)
    local parent = path.directory(here)
    if not os.isdir(folder) then
        raise("cannot clone the device cache %s: it is not a folder", folder)
    end
    if not os.isdir(parent) then
        raise("cannot clone into %s: %s does not exist", here, parent)
    end
    local staging = path.join(parent, ".dyld-clone-" .. hash.uuid():sub(1, 8))
    local log = staging .. ".log"
    local source_volume = os.iorunv("stat", {"-f", "%d", folder}):trim()
    local target_volume = os.iorunv("stat", {"-f", "%d", parent}):trim()
    if source_volume == "" or target_volume == "" then
        raise("cannot clone the device cache %s: stat gave no volume id", folder)
    end
    if source_volume ~= target_volume then
        raise("cannot clone the device cache %s into %s: different volumes, and a real copy is too large", folder, here)
    end
    local before = free_kib(parent)
    local status = os.execv("cp", {"-c", "-R", folder, staging}, {try = true, stdout = log, stderr = log})
    if status ~= 0 then
        local reason = (io.readfile(log) or ""):trim()
        fail_clone(folder, staging, log, "cp -c -R failed: " .. (reason == "" and "no reason given" or reason))
    end
    local space_reason
    local space_ok = try {
        function ()
            check_clone_space(folder, parent, before, free_kib(parent))
            return true
        end,
        catch {
            function (errors)
                space_reason = tostring(errors)
            end
        }
    }
    if not space_ok then
        fail_clone(folder, staging, log, space_reason)
    end
    if not remove_log(log) then
        remove_staging(staging)
        raise("cannot remove the clone log %s", log)
    end
    return exclusive.run(path.join(path.directory(here), ".dyld-clone.lock"), "the device caches", function ()
        if os.exists(target) then
            remove_staging(staging)
            return false
        end
        os.mv(staging, target)
        return true
    end)
end

local function sweep(here)
    for _, folder in ipairs(os.dirs(path.join(path.directory(here), ".dyld-clone-*"))) do
        if os.time() - os.mtime(folder) > STALE_AFTER then
            remove_staging(folder)
        end
    end
end

function provision(opt)
    opt = opt or {}
    local here = opt.here or root()
    local cloned, skipped = {}, {}
    os.mkdir(here)
    sweep(here)
    for _, source in ipairs(opt.sources or sources(here)) do
        local releases = os.dirs(path.join(source, "*"))
        byteorder.sort(releases)
        for _, folder in ipairs(releases) do
            local release = path.filename(folder)
            local target = path.join(here, release)
            if not release:startswith(".") and complete(folder) then
                if not os.exists(target) then
                    if clone(folder, target, here) then
                        table.insert(cloned, {release = release, from = folder})
                    end
                elseif not complete(target) then
                    skipped[release] = target
                end
            end
        end
    end
    return cloned, skipped
end

function identity(here)
    local lines = {}
    for _, folder in ipairs(os.dirs(path.join(here or root(), "*"))) do
        if complete(folder) then
            for _, file in ipairs(os.files(path.join(folder, "**"))) do
                local size = os.filesize(file)
                table.insert(lines, string.format("%s %s %d %s", path.filename(folder), path.relative(file, folder), size, size < HASHED_BELOW and hash.sha256(file) or "-"))
            end
        end
    end
    byteorder.sort(lines)
    return table.concat(lines, "\n")
end
