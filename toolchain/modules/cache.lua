import("retention")

local ROOT_VARIABLE = "REVENANT_CACHE"
local STORE_VARIABLE = "REVENANT_STORE"
local ARCHITECTURE = "armv7"
local RELEASES = {"6.1.3", "6.0"}
local BUILD_OUTPUTS = {".xmake", "build"}
local resolved = {}

local function checkout_of(from)
    local common = try { function () return os.iorunv("git", {"-C", from, "rev-parse", "--path-format=absolute", "--git-common-dir"}):trim() end }
    if common and common ~= "" then
        return path.directory(common)
    end
    return path.directory(path.directory(path.normalize(path.absolute(os.scriptdir()))))
end

function checkout(from)
    if from then
        return checkout_of(from)
    end
    resolved.checkout = resolved.checkout or checkout_of(os.scriptdir())
    return resolved.checkout
end

-- The cache every checkout and worktree shares: one folder outside all of them, next to the store.
function root()
    local named = os.getenv(ROOT_VARIABLE)
    if named and named ~= "" then
        return path.absolute(named)
    end
    local home = os.getenv("HOME")
    if not home or home == "" then
        raise("HOME is unset, so the shared cache has no default place: set %s", ROOT_VARIABLE)
    end
    return path.join(home, ".revenant", "cache")
end

-- The scratch of a task's temporary files stays in the checkout or worktree that runs it; a build result never goes there.
function scratch_root()
    local top = try { function () return os.iorunv("git", {"-C", path.directory(os.scriptdir()), "rev-parse", "--show-toplevel"}):trim() end }
    if not top or top == "" then
        top = path.directory(path.directory(path.normalize(path.absolute(os.scriptdir()))))
    end
    return path.join(top, ".cache", "scratch")
end

function store()
    local named = os.getenv(STORE_VARIABLE)
    if named and named ~= "" then
        if not path.is_absolute(named) then
            raise("%s is %q, which is not an absolute path", STORE_VARIABLE, named)
        end
        return path.normalize(named)
    end
    local home = os.getenv("HOME")
    if not home or home == "" then
        raise("HOME is unset, so the shared store has no default place: set %s", STORE_VARIABLE)
    end
    return path.join(home, ".revenant", "store")
end

local function kept_release(release)
    return table.contains(RELEASES, release)
end

local function remove(members)
    for _, member in ipairs(members) do
        if os.islink(member) then
            os.execv("rm", {"-f", member})
        else
            os.execv("chmod", {"-R", "u+rwX", member}, {try = true})
            os.vrunv("rm", {"-rf", member})
        end
    end
end

local function unlock_members(held)
    for _, lock in ipairs(held) do
        lock:unlock()
        lock:close()
    end
end

local function lock_members(members)
    local held = {}
    for _, member in ipairs(members) do
        if member:endswith(".lock") and os.isfile(member) then
            local lock = io.openlock(member)
            if lock and lock:trylock() then
                table.insert(held, lock)
            else
                if lock then
                    lock:close()
                end
                unlock_members(held)
                return nil
            end
        end
    end
    return held
end

local function with_locks(members)
    local found = {}
    for _, member in ipairs(members) do
        table.insert(found, member)
        if os.isfile(member .. ".lock") then
            table.insert(found, member .. ".lock")
        end
    end
    return found
end

local function children(folder)
    return os.filedirs(path.join(folder, "*"))
end

local function worktrees_of(from)
    local roots = {}
    local out = try { function () return os.iorunv("git", {"-C", from, "worktree", "list", "--porcelain"}) end }
    for line in (out or ""):gmatch("[^\n]+") do
        local listed = line:match("^worktree (.+)$")
        if listed and os.isdir(listed) then
            table.insert(roots, listed)
        end
    end
    if #roots == 0 then
        table.insert(roots, from)
    end
    return roots
end

function worktrees(from)
    return worktrees_of(checkout(from))
end

local function ignored(root, folder)
    local relative = path.relative(folder, root)
    local tracked = try { function () return os.iorunv("git", {"-C", root, "ls-files", "--", relative}) end }
    if tracked == nil or tracked:trim() ~= "" then
        return false
    end
    return os.execv("git", {"-C", root, "check-ignore", "-q", relative}, {try = true}) == 0
end

function build_outputs(from)
    local found = {}
    for _, root in ipairs(worktrees_of(checkout(from))) do
        local parents = {root}
        for _, member in ipairs(os.dirs(path.join(root, "*"))) do
            table.insert(parents, member)
        end
        for _, framework in ipairs(os.dirs(path.join(root, "frameworks", "*"))) do
            table.insert(parents, framework)
        end
        for _, parent in ipairs(parents) do
            for _, name in ipairs(BUILD_OUTPUTS) do
                local folder = path.join(parent, name)
                if os.isdir(folder) and ignored(root, folder) then
                    table.insert(found, {folder = folder, worktree = root})
                end
            end
        end
    end
    return found
end

function reserve(bytes, what, opt)
    opt = opt or {}
    local base = opt.root or root()
    os.mkdir(base)
    local free = (opt.free_kib or retention.free_kib)(base) * 1024
    if bytes > free then
        raise("cache: %s needs %.2f GB, and the volume of %s has %.2f GB free", what, bytes / 1e9, base, free / 1e9)
    end
end

local function real_member(member)
    if os.isdir(member) then
        return retention.real_path(member)
    end
    return path.join(retention.real_path(path.directory(member)), path.filename(member))
end

local function drop(folder, removed, dry, paths)
    if not paths then
        return
    end
    local members = with_locks({folder})
    for _, member in ipairs(members) do
        local real = real_member(member)
        for _, name in ipairs(paths) do
            if name == real or name:startswith(real .. "/") then
                return
            end
        end
    end
    if not dry then
        local held = lock_members(members)
        if not held then
            return
        end
        remove(members)
        unlock_members(held)
    end
    table.insert(removed, folder)
end

function prune_firmware(base, opt)
    opt = opt or {}
    local removed = {}
    local paths = (opt.open_paths or retention.open_paths)()
    for _, folder in ipairs(os.dirs(path.join(base, "dyld", "*"))) do
        if kept_release(path.filename(folder)) then
            for _, file in ipairs(children(folder)) do
                local architecture = path.filename(file):match("_(armv%w*)$") or path.filename(file):match("_(arm64e?)$")
                if architecture and architecture ~= ARCHITECTURE then
                    drop(file, removed, opt.dry, paths)
                end
            end
        else
            drop(folder, removed, opt.dry, paths)
        end
    end
    for _, folder in ipairs(os.dirs(path.join(base, "firmware", "rootfs", "*", "*"))) do
        local release = path.filename(folder):match("^(.-)_")
        if not release or not kept_release(release) then
            drop(folder, removed, opt.dry, paths)
        end
    end
    for _, folder in ipairs(children(path.join(base, "firmware", "work"))) do
        local guarded = folder:match("^(.*)%.lock$")
        if os.exists(folder) and not (guarded and os.exists(guarded)) then
            drop(folder, removed, opt.dry, paths)
        end
    end
    return removed
end
