local RETENTION_DAYS = 7

-- The days a store item is kept when nothing names another number: the one value both retention modules use.
function default_days()
    return RETENTION_DAYS
end
local STAMP = ".scratch-swept"

function free_kib(folder)
    local row = nil
    for line in os.iorunv("df", {"-k", folder}):gmatch("[^\n]+") do
        row = line
    end
    local fields = {}
    for word in row:gmatch("%S+") do
        table.insert(fields, word)
    end
    return tonumber(fields[4])
end

function worktree_names(checkout)
    local names = {[path.filename(checkout)] = true}
    local out = try { function () return os.iorunv("git", {"-C", checkout, "worktree", "list", "--porcelain"}) end }
    for line in (out or ""):gmatch("[^\n]+") do
        local root = line:match("^worktree (.+)$")
        if root then
            names[path.filename(root)] = true
        end
    end
    return names
end

function candidates(root)
    local folders = {}
    for _, entry in ipairs(os.dirs(path.join(root, "scratch", "*"))) do
        if not os.islink(entry) then
            table.insert(folders, entry)
        end
    end
    return folders
end

function touched_within(folder, minutes)
    local recent = true
    try
    {
        function ()
            recent = os.iorunv("find", {folder, "-mmin", "-" .. minutes, "-print", "-quit"}):trim() ~= ""
        end
    }
    return recent
end

-- what a failed listing says of itself: the error of the program, when it gave one
local function detail(text)
    if not text or text:trim() == "" then
        return ""
    end
    return ": " .. text:trim()
end

-- the files open by the processes, and their parents; or nil, nil and why lsof did not list them
local function listing()
    local failure = nil
    local out = try
    {
        function ()
            return os.iorunv("lsof", {"-n", "-P", "-F", "pRn"})
        end,
        catch
        {
            function (errors)
                failure = tostring(errors)
            end
        }
    }
    if not out then
        return nil, nil, "lsof did not list the open files" .. detail(failure)
    end
    local files, parents, pid = {}, {}, nil
    for line in out:gmatch("[^\n]+") do
        local number = line:match("^p(%d+)$")
        if number then
            pid = tonumber(number)
        end
        local parent = line:match("^R(%d+)$")
        if parent then
            parents[pid] = tonumber(parent)
        end
        local name = line:match("^n(/.*)$")
        if name then
            table.insert(files, {pid = pid, name = name})
        end
    end
    return files, parents
end

function open_paths()
    local files, _, why = listing()
    if not files then
        return nil, why
    end
    local paths = {}
    for _, file in ipairs(files) do
        table.insert(paths, file.name)
    end
    return paths
end

-- this process and its parents: what started a run is not the work it must not disturb
local function lineage(parents)
    local pids, pid = {}, os.getpid()
    while pid and pid > 0 and not pids[pid] do
        pids[pid] = true
        pid = parents[pid]
    end
    return pids
end

-- what the running processes use: the files they have open (a working directory and a held lock are among them) and
-- their command lines (pgrep, which runs where ps does not); nil and the reasons when either cannot be listed, and then
-- nothing may be judged unused
function activity()
    local files, parents, why = listing()
    local failure = nil
    local out = try
    {
        function ()
            return os.iorunv("pgrep", {"-afl", "."})
        end,
        catch
        {
            function (errors)
                failure = tostring(errors)
            end
        }
    }
    if not files or not out then
        local reasons = {}
        if not files then
            table.insert(reasons, why)
        end
        if not out then
            table.insert(reasons, "pgrep did not list the running commands" .. detail(failure))
        end
        return nil, table.concat(reasons, "; ")
    end
    local skip = lineage(parents)
    local found = {files = {}, commands = {}}
    for _, file in ipairs(files) do
        if not skip[file.pid] then
            table.insert(found.files, file.name)
        end
    end
    for line in out:gmatch("[^\n]+") do
        local pid, text = line:match("^(%d+)%s+(.*)$")
        if pid and not skip[tonumber(pid)] then
            table.insert(found.commands, text)
        end
    end
    return found
end

function real_path(folder)
    return os.iorunv("sh", {"-c", "cd \"$1\" && pwd -P", "sh", folder}):trim()
end

local function within(name, prefix, outside)
    if name ~= prefix and name:sub(1, #prefix + 1) ~= prefix .. "/" then
        return false
    end
    for _, other in ipairs(outside) do
        if name == other or name:sub(1, #other + 1) == other .. "/" then
            return false
        end
    end
    return true
end

local function mentions(text, prefix, outside)
    local from = 1
    while true do
        local first = text:find(prefix, from, true)
        if not first then
            return false
        end
        if (first == 1 or text:sub(first - 1, first - 1):match("[%s=:'\"]")) and within(text:sub(first):match("^[^%s'\"]+"), prefix, outside) then
            return true
        end
        from = first + 1
    end
end

local function span(minutes)
    if minutes % 1440 == 0 then
        return math.floor(minutes / 1440) .. " days"
    elseif minutes % 60 == 0 then
        return math.floor(minutes / 60) .. " hours"
    end
    return minutes .. " minutes"
end

-- Why a folder is in use, or nil when it is not: a process has a file of it open (its working directory and a lock it
-- holds are open files), a process names it in its command line, or something was written in it lately. The one test
-- of every removal of a folder that work may be running in. options.minutes is how recent a write counts,
-- options.recent the folders to look for writes in (the folder itself by default), options.outside the folders inside
-- it that belong to somebody else, whose use is not its own.
function busy(folder, running, options)
    local outside = {}
    for _, other in ipairs(options.outside or {}) do
        table.insert(outside, real_path(other))
    end
    local real = real_path(folder)
    local names = {real}
    if path.absolute(folder) ~= real then
        table.insert(names, path.absolute(folder))
    end
    for _, name in ipairs(running.files) do
        if within(name, real, outside) then
            return "a process has files open in it"
        end
    end
    for _, text in ipairs(running.commands) do
        for _, name in ipairs(names) do
            if mentions(text, name, outside) then
                return "a process has it in its command line"
            end
        end
    end
    for _, recent in ipairs(options.recent or {folder}) do
        if os.isdir(recent) and touched_within(recent, options.minutes) then
            return "modified in the last " .. span(options.minutes)
        end
    end
    return nil
end

function sweep(root, options)
    local days = options.days or RETENTION_DAYS
    local live = options.live or worktree_names(options.checkout)
    local report = {removed = {}, kept = {}, freed_kib = 0}
    os.mkdir(root)
    local running, why = activity()
    if not running then
        report.error = why .. ", so nothing was removed"
        if not options.dry then
            io.writefile(path.join(root, STAMP), tostring(os.time()))
        end
        return report
    end
    local before = free_kib(root)
    for _, folder in ipairs(candidates(root)) do
        local name = path.filename(folder)
        local why = live[name] and "a live worktree is named after it" or busy(folder, running, {minutes = days * 1440})
        if why then
            table.insert(report.kept, {folder = folder, why = why})
        else
            if not options.dry then
                os.tryrm(folder)
                if os.exists(folder) then
                    os.vrunv("rm", {"-rf", folder})
                end
            end
            table.insert(report.removed, folder)
        end
    end
    if not options.dry then
        io.writefile(path.join(root, STAMP), tostring(os.time()))
        report.freed_kib = free_kib(root) - before
    end
    return report
end
