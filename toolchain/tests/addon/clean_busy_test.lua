import("fixtures")
import("core.base.process")

local OLD = "202001010000"
local IDENTITY = {"-c", "user.name=revenant", "-c", "user.email=revenant@example.invalid"}

local function aged(folder)
    os.vrunv("find", {folder, "-exec", "touch", "-t", OLD, "{}", "+"})
end

local function filled(folder, name)
    os.mkdir(folder)
    io.writefile(path.join(folder, name), name .. "\n")
    aged(folder)
    return folder
end

-- a repository whose worktrees have a build/ and a .xmake/, and a cache root with a scratch folder named after each
local function world(home)
    local repository = fixtures.empty_repository(home)
    io.writefile(path.join(repository, ".gitignore"), "build/\n.xmake/\n")
    os.vrunv("git", {"-C", repository, "add", ".gitignore"})
    os.vrunv("git", table.join({"-C", repository}, IDENTITY, {"commit", "-q", "-m", "ignore"}))
    local made = {repository = repository, root = path.join(home, "cache"), worktrees = {}}
    for _, name in ipairs({"cwd", "args", "fresh", "idle", "main"}) do
        local folder = repository
        if name ~= "main" then
            folder = path.join(home, "worktrees", name)
            os.vrunv("git", {"-C", repository, "worktree", "add", "-q", folder, "-b", name})
        end
        made.worktrees[name] = {
            folder = folder,
            build = filled(path.join(folder, "build"), "output"),
            xmake = filled(path.join(folder, ".xmake"), "state"),
            scratch = filled(path.join(made.root, "scratch", path.filename(folder)), "data")
        }
    end
    made.orphan = filled(path.join(made.root, "scratch", "orphan"), "data")
    made.dyld = filled(path.join(made.root, "dyld"), "data")
    -- a write just now, in the build of a worktree no process is in
    io.writefile(path.join(made.worktrees.fresh.build, "output"), "written now\n")
    return made
end

local function present(folder)
    return os.isdir(folder)
end

local function check(found, made, level, kept, gone)
    for _, name in ipairs({"cwd", "args", "fresh", "idle", "main"}) do
        local tree = made.worktrees[name]
        local expect = table.contains(kept, name)
        for _, what in ipairs({"build", "xmake", "scratch"}) do
            if present(tree[what]) ~= expect then
                table.insert(found, string.format("%s: the %s of %s %s", level, what, name, expect and "was removed" or "was kept"))
            end
        end
    end
    if present(made.orphan) then
        table.insert(found, level .. ": an idle scratch folder no worktree names was kept")
    end
    if (level == "all") == present(made.dyld) then
        table.insert(found, level .. ": the rest of the cache root " .. (level == "all" and "was kept" or "was removed"))
    end
    if not present(made.worktrees.main.folder) then
        table.insert(found, level .. ": a checkout was removed")
    end
end

local function why_of(report, folder)
    for _, item in ipairs(report.kept) do
        if item.folder == folder then
            return item.why
        end
    end
end

local function scenario(arguments, level, found)
    local cleaning = import("cleaning", {rootdir = arguments.modules, anonymous = true})
    local home = fixtures.scratch()
    local made = world(home)
    local log = path.join(home, "holders.log")
    local holders = {
        process.openv("sleep", {"600"}, {curdir = made.worktrees.cwd.folder, stdout = log, stderr = log}),
        process.openv("perl", {"-e", "sleep 600", made.worktrees.args.folder}, {stdout = log, stderr = log})
    }
    os.sleep(500)
    local report = cleaning.run(level, {checkout = made.repository, root = made.root})
    for _, holder in ipairs(holders) do
        holder:kill()
        holder:close()
    end
    if report.error then
        table.insert(found, level .. ": the run stopped: " .. report.error)
    else
        check(found, made, level, {"cwd", "args", "fresh"}, {"idle", "main"})
        local reasons = {
            [made.worktrees.cwd.build] = "a process has files open in it",
            [made.worktrees.args.xmake] = "a process has it in its command line",
            [made.worktrees.fresh.build] = "modified in the last 1 hours",
            [made.worktrees.cwd.scratch] = "is in use"
        }
        for folder, reason in pairs(reasons) do
            local why = why_of(report, folder)
            if not why or not why:find(reason, 1, true) then
                table.insert(found, string.format("%s: %s is kept for %s, not for %s", level, folder, tostring(why), reason))
            end
        end
        if why_of(report, made.worktrees.idle.build) or why_of(report, made.orphan) then
            table.insert(found, level .. ": an idle folder is reported as kept")
        end
    end
    os.tryrm(home)
end

-- a program in folder which fails the way a listing fails: it writes text to its error output and exits with 1
local function failing(folder, name, text)
    local file = path.join(folder, name)
    io.writefile(file, "#!/bin/sh\necho '" .. text .. "' >&2\nexit 1\n")
    os.vrunv("chmod", {"755", file})
    return file
end

-- tools/clean.lua as a command, with the listing tool on PATH first: its exit status, its output, and whether the
-- folders of the fixture cache root are all still there. Only the levels which remove nothing outside the fixture are
-- run for real (--scratch), and the others as dry runs: the default level and --all would reach the build folders of
-- this checkout, were the listing not refused.
local function command(home, made, bin, flags, label, expect, found)
    local log = path.join(home, label .. ".log")
    local handle = io.open(log, "wb")
    local argv = table.join({"l", "-P", os.projectdir(), path.join(os.projectdir(), "tools", "clean.lua")}, flags)
    local status = os.execv(os.programfile(), argv, {try = true, curdir = os.projectdir(), stdout = handle, stderr = handle,
                                                     envs = {PATH = bin .. ":" .. os.getenv("PATH"),
                                                             REVENANT_CACHE = made.root,
                                                             REVENANT_STORE = path.join(home, "store")}})
    handle:close()
    local output = io.readfile(log)
    if status == 0 then
        table.insert(found, label .. ": the command exited 0 although the listing failed")
    end
    for _, text in ipairs(expect) do
        if not output:find(text, 1, true) then
            table.insert(found, string.format("%s: the output does not say %q: %s", label, text, output:trim()))
        end
    end
    if not present(made.orphan) or not present(made.dyld) then
        table.insert(found, label .. ": a folder of the cache root was removed although the listing failed")
    end
end

-- lsof, or pgrep, failing while the other one lists: the command exits non-zero, names the tool that failed and its
-- error, and removes nothing. The failing tool is the only one in the first place of PATH; the other is the real one.
local function listing(found)
    local cases = {
        {tool = "lsof", flags = {"--dry-run"}, reason = "lsof did not list the open files"},
        {tool = "lsof", flags = {"--scratch"}, reason = "lsof did not list the open files"},
        {tool = "lsof", flags = {"--all", "--dry-run"}, reason = "lsof did not list the open files"},
        {tool = "pgrep", flags = {"--scratch"}, reason = "pgrep did not list the running commands"}
    }
    for _, case in ipairs(cases) do
        local home = fixtures.scratch()
        local made = world(home)
        local bin = path.join(home, "bin")
        os.mkdir(bin)
        local text = "fake " .. case.tool .. " refused the listing"
        failing(bin, case.tool, text)
        local label = case.tool .. " " .. table.concat(case.flags, " ")
        command(home, made, bin, case.flags, label, {case.reason, text}, found)
        os.tryrm(home)
    end
end

function failures(arguments)
    local found = {}
    scenario(arguments, "default", found)
    scenario(arguments, "all", found)
    listing(found)
    local cleaning = import("cleaning", {rootdir = arguments.modules, anonymous = true})
    local home = fixtures.scratch()
    local made = world(home)
    local report = cleaning.run("default", {checkout = made.repository, root = made.root, dry = true})
    if report.error or #report.removed == 0 or not present(made.worktrees.idle.build) or not present(made.orphan) then
        table.insert(found, "a dry run removed a folder or listed none")
    end
    os.tryrm(home)
    return found
end
