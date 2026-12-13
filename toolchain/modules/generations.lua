local REPLACED = ".replaced"
local DEFAULT_GRACE = 3600

function grace()
    return tonumber(os.getenv("REVENANT_GENERATION_GRACE")) or DEFAULT_GRACE
end

function resolve(published)
    if os.islink(published) then
        local folder = path.join(path.directory(published), os.readlink(published))
        return os.isdir(folder) and folder or nil
    end
    return os.isdir(published) and published or nil
end

function release(lock)
    lock:unlock()
    lock:close()
end

-- A lock file never moves or goes, so the lock taken here is the lock of this path
-- for as long as anyone waits on it: no identity check is needed.
local function take_lock(path, try, shared)
    local lock = io.openlock(path)
    if not lock then
        raise("cannot open the lock %s", path)
    end
    local taken
    if try then
        taken = lock:trylock({shared = shared})
    else
        taken = lock:lock({shared = shared}) ~= false
    end
    if taken then
        return lock
    end
    lock:close()
    if try then
        return nil
    end
    raise("cannot lock %s", path)
end

function take(path, shared)
    return take_lock(path, false, shared)
end

function try_take(path)
    return take_lock(path, true, false)
end

-- One lock per name, at <name>.lock, shared by every generation of that name: readers hold it
-- shared, a sweep takes it exclusively. The lock file is never removed or moved (a session
-- waiting on it holds its path), so the names' lock files are the only ones there are.
local function name_of(generation)
    return (generation:gsub("%.g[^%./]+$", ""))
end

-- Releases a lock taken by take or try_take. The file stays at its path.
function drop(path, lock)
    release(lock)
end

function hold(generation)
    return take_lock(name_of(generation) .. ".lock", false, true)
end

local function rename(source, destination)
    return try {function () os.execv("mv", {"-f", "-h", source, destination}) return true end,
                catch {function () return false end}}
end

function discard(folder)
    if os.isdir(folder) or os.isfile(folder) or os.islink(folder) then
        os.execv("chmod", {"-R", "u+rwX", folder}, {try = true})
        os.tryrm(folder)
        if os.isdir(folder) or os.isfile(folder) or os.islink(folder) then
            raise("cannot remove %s", folder)
        end
    end
end

local function generations_of(published)
    return os.dirs(published .. ".g*")
end

local function replaced_at(folder)
    local marker = path.join(folder, REPLACED)
    return os.isfile(marker) and tonumber(io.readfile(marker):match("^(%d+)")) or nil
end

local function mark_replaced(folder)
    io.writefile(path.join(folder, REPLACED), tostring(os.time()))
end

local function displace(published)
    if os.islink(published) then
        local previous = resolve(published)
        if previous then
            mark_replaced(previous)
        end
        return previous
    end
    if os.isdir(published) then
        local legacy = published .. ".g" .. hash.rand32()
        if not rename(published, legacy) then
            raise("cannot move %s aside", published)
        end
        mark_replaced(legacy)
        return legacy
    end
end

-- Discards the generations of a name that nothing holds. The name's lock is taken once for the
-- whole sweep: a reader holding any generation of the name makes the sweep skip, and a later
-- sweep does the work.
function sweep(published, opt)
    opt = opt or {}
    local limit = opt.grace or grace()
    local lock = try_take(published .. ".lock")
    if not lock then
        return
    end
    local current = resolve(published)
    local now = os.time()
    for _, folder in ipairs(generations_of(published)) do
        local replaced = replaced_at(folder)
        if folder ~= current and folder ~= opt.keep and (not replaced or now - replaced >= limit) then
            discard(folder)
        end
    end
    drop(published .. ".lock", lock)
end

-- A generation being built is not visible to readers, and the caller holds the build lock of the
-- name, which every sweep and retire of the name also takes first: so it needs no lock of its own.
function begin(published)
    sweep(published)
    local generation = published .. ".g" .. hash.rand32()
    os.mkdir(generation)
    return generation, nil
end

function abort(published, generation)
    if resolve(published) ~= generation then
        discard(generation)
    end
end

function publish(published, generation)
    local previous = displace(published)
    local link = published .. ".t" .. hash.rand32()
    os.ln(path.filename(generation), link)
    if not rename(link, published) then
        os.tryrm(link)
        raise("cannot publish %s", published)
    end
    sweep(published, {keep = previous})
end

function unpublish(published)
    displace(published)
    if os.islink(published) then
        os.tryrm(published)
    end
end

function empty(published)
    return not os.islink(published) and not os.isdir(published) and #generations_of(published) == 0
end
