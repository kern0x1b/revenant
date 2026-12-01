import("byteorder")
import("cache")
import("retention")

local RECENT_MINUTES = 60

local function remove(folder)
    os.tryrm(folder)
    if os.exists(folder) then
        os.vrunv("rm", {"-rf", folder})
    end
end

local function members(folder)
    local found = {}
    local out = try { function () return os.iorunv("find", {folder, "-mindepth", "1", "-maxdepth", "1"}) end }
    for line in (out or ""):gmatch("[^\n]+") do
        table.insert(found, line)
    end
    byteorder.sort(found)
    return found
end

local function nested_in(folder, others)
    local real, found = retention.real_path(folder), {}
    for _, other in ipairs(others) do
        local inside = retention.real_path(other)
        if inside ~= real and inside:startswith(real .. "/") then
            table.insert(found, inside)
        end
    end
    return found
end

-- Removes the build outputs of the checkout and of each worktree, and what is under the cache root: the scratch
-- folders, and with level "all" the rest of it. What work is running in stays, by retention.busy, the test the daily
-- sweep of the scratch folders makes: a worktree is in use when it is, or the scratch folder named after it is, and then
-- its .xmake, build and scratch folder stay. A scratch folder in use stays whole, and so does what the cache root
-- holds that a process has open. options: checkout, root, dry, size (called on a folder before it is removed),
-- minutes (how recent a write counts as use). Returns {removed = {{folder, kib}}, kept = {{folder, why}}} or {error}.
function run(level, options)
    local running = retention.activity()
    if not running then
        return {error = "lsof or pgrep did not list what runs, so nothing was removed"}
    end
    local minutes = options.minutes or RECENT_MINUTES
    local root = options.root
    local roots = cache.worktrees(options.checkout)
    local report = {removed = {}, kept = {}}
    local doomed = {}

    local function keep(folder, why)
        table.insert(report.kept, {folder = folder, why = why})
    end
    local function take(folder)
        table.insert(doomed, folder)
    end

    local scratch, used = {}, {}
    for _, folder in ipairs(os.dirs(path.join(root, "scratch", "*"))) do
        scratch[path.filename(folder)] = folder
        used[path.filename(folder)] = retention.busy(folder, running, {minutes = minutes})
    end
    local outputs = {}
    for _, output in ipairs(cache.build_outputs(options.checkout)) do
        outputs[output.worktree] = outputs[output.worktree] or {}
        table.insert(outputs[output.worktree], output.folder)
    end
    local kept_names = {}
    for _, worktree in ipairs(roots) do
        local name = path.filename(worktree)
        local others = nested_in(worktree, roots)
        if os.isdir(root) and retention.real_path(root):startswith(retention.real_path(worktree) .. "/") then
            table.insert(others, retention.real_path(root))
        end
        local recent = table.clone(outputs[worktree] or {})
        local why = retention.busy(worktree, running, {minutes = minutes, outside = others, recent = recent})
        if not why and used[name] then
            why = "its scratch folder is in use: " .. used[name]
        end
        if why then
            kept_names[name] = why
            for _, folder in ipairs(outputs[worktree] or {}) do
                keep(folder, why)
            end
        else
            for _, folder in ipairs(outputs[worktree] or {}) do
                take(folder)
            end
        end
    end
    local names = byteorder.keys(scratch)
    for _, name in ipairs(names) do
        local why = used[name] or (kept_names[name] and "the worktree " .. name .. " is in use: " .. kept_names[name])
        if why then
            keep(scratch[name], why)
        else
            take(scratch[name])
        end
    end
    if level == "all" then
        for _, member in ipairs(members(root)) do
            local name = path.filename(member)
            if name ~= "scratch" and name ~= "xmake" and name ~= "xmake-global" then
                local why = retention.busy(member, running, {minutes = minutes, recent = {}})
                if why then
                    keep(member, why)
                else
                    take(member)
                end
            end
        end
    end
    for _, folder in ipairs(doomed) do
        local kib = options.size and options.size(folder) or 0
        if not options.dry then
            remove(folder)
        end
        table.insert(report.removed, {folder = folder, kib = kib})
    end
    if level == "all" and not options.dry then
        -- the folders that held what went stay only when something in them was kept
        for _, folder in ipairs({path.join(root, "scratch"), root}) do
            try { function () os.iorunv("rmdir", {folder}) end }
        end
    end
    return report
end
