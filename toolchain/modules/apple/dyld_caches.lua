import("byteorder", {rootdir = path.join(os.scriptdir(), "..")})
import("workspace", {rootdir = path.join(os.scriptdir(), "..")})
import("heavy", {rootdir = path.join(os.scriptdir(), "..")})

-- The release the configure of a device build reads: the Backports skeleton is generated at configure from its
-- classes_armv7.json and its dyld_shared_cache_armv7 (frameworks/Backports/tools/generate.lua, DEVICE_GLOBALS_RELEASE).
local CONFIGURE_RELEASE = "6.1.3"

local SHARED_CACHE = "^dyld_shared_cache_[%w_]+$"
local HASHED_BELOW = 32 * 1024 * 1024

function root()
    return path.join(workspace.home(), "dyld")
end

-- A release folder is whole when it has a shared cache with its note, or its libraries folder.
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

local DYLD = heavy.item("dyld", "*", complete)

function worktrees(porcelain)
    return heavy.worktrees(porcelain)
end

function sources(here, listing)
    return heavy.sources(DYLD, here, listing)
end

function remove_staging(folder)
    return heavy.remove_staging(folder)
end

function clone(folder, target, here, opt)
    return heavy.clone(folder, target, here, opt)
end

-- Clones into this checkout's dyld folder the releases that another checkout holds and this one lacks.
function provision(opt)
    opt = opt or {}
    return heavy.provision(DYLD, {here = opt.here or root(), sources = opt.sources, only = opt.only, volume_of = opt.volume_of})
end

-- The configure step of a device build: clones the releases the others hold, then checks that the configure
-- release's inventory is in place. When no checkout holds it, it stops and names the command that downloads it.
function configure(opt)
    opt = opt or {}
    local here = opt.here or root()
    local release = CONFIGURE_RELEASE
    provision({here = here, sources = opt.sources, volume_of = opt.volume_of})
    local inventory = path.join(here, release, "classes_armv7.json")
    if not os.isfile(inventory) then
        raise("the iOS %s device caches are not in %s, and no checkout of this repository holds them to clone: "
              .. "download them with ./xmakew firmware -P . --arch=armv7 fetch %s, then configure again", release, path.join(here, release), release)
    end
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

-- The lines the clone prints: what was cloned from where, what was skipped and why, or that there was nothing to do.
function report_lines(cloned, skipped)
    local lines = {}
    for _, entry in ipairs(cloned) do
        table.insert(lines, string.format("dyld caches: cloned iOS %s from %s (copy on write, no disk)", entry.release, entry.from))
    end
    for _, release in ipairs(table.orderkeys(skipped)) do
        table.insert(lines, string.format("dyld caches: %s holds no cache, so iOS %s was not cloned over it; remove the folder to clone it", skipped[release], release))
    end
    if #lines == 0 then
        table.insert(lines, "dyld caches: nothing to clone, this checkout holds every cache the others hold")
    end
    return lines
end
