-- A requirement added to a locked project is locked at the checkout's commit, not at the commit of a stale cached clone
-- of the repository (issue #272), and a deleted lock is written again by a configure (xmakew passes --require=y).
--
-- The repository is served by git daemon, as a remote is: its clone sits in the project's config folder, the checkout
-- (a working copy of the same repository) moves on, and the fix pins the clone to the checkout's commit before resolving.
-- STALE_CLONE_NOFIX=1 runs the same sequence without the fix: that is the control, which must fail for the stale reason.
import("fixtures")

local GIT_IDENTITY = {"-c", "user.name=revenant", "-c", "user.email=revenant@invalid"}
local LOCK_KEY = "macosx|arm64"
local PIN = path.join(os.scriptdir(), "..", "..", "tools", "pin_repository.lua")

local function git(folder, args)
    return os.iorunv("git", table.join({"-C", folder}, GIT_IDENTITY, args)):trim()
end

-- one source commit of the test package: its content names the marker
local function source(work, marker)
    io.writefile(path.join(work, "source.txt"), marker .. "\n")
    git(work, {"add", "."})
    git(work, {"commit", "-q", "-m", "source " .. marker})
    return git(work, {"rev-parse", "HEAD"})
end

-- a bare origin of the package sources: the older and the newer source commit
local function origin(folder)
    local repository = path.join(folder, "origin.git")
    local work = path.join(folder, "origin-work")
    os.mkdir(work)
    git(work, {"init", "-q", "-b", "main"})
    local older = source(work, "older")
    local newer = source(work, "newer")
    git(folder, {"init", "-q", "--bare", repository})
    git(work, {"push", "-q", repository, "main"})
    return repository, older, newer
end

-- the recipe of a package at one recipe commit: it names the source commit as its version
local function recipe(name, repository, version)
    return string.format([[
package("%s")
    set_description("a package of the stale clone test")
    set_kind("binary")
    add_urls("file://%s")
    add_versions("1.0", "%s")
    on_install(function (package)
        os.cp("source.txt", package:installdir("installed.txt"))
    end)
]], name, repository, version)
end

-- commit the recipes of the given packages, all at one source commit
local function commit_recipes(repo, repository, packages, version, message)
    for _, name in ipairs(packages) do
        local dir = path.join(repo, "packages", name:sub(1, 1), name)
        os.mkdir(dir)
        io.writefile(path.join(dir, "xmake.lua"), recipe(name, repository, version))
    end
    git(repo, {"add", "."})
    git(repo, {"commit", "-q", "-m", message})
    return git(repo, {"rev-parse", "HEAD"})
end

-- one run of xmake with a minimal environment of its own, its project by -P, and a log of its output
local function xmake(folder, project, globaldir, configdir, args)
    local log = path.join(folder, "xmake-" .. path.filename(configdir) .. "-" .. args[1] .. ".log")
    local env = {
        "PATH=" .. os.getenv("PATH"),
        "HOME=" .. os.getenv("HOME"),
        "XMAKE_GLOBALDIR=" .. globaldir,
        "XMAKE_CONFIGDIR=" .. configdir,
        "XMAKE_ADDONS_SOURCEDIRS={}",
    }
    local task = table.remove(args, 1)
    os.execv("env", table.join({"-i"}, env, {"timeout", "300", os.programfile(), task, "-P", project}, args, {"-vD"}), {
        stdin = "/dev/null",
        stdout = log,
        stderr = log,
    })
end

-- the fix, as xmakew runs it before a configure: pins the clones of the locked repositories in the project's config folder
local function pin(root, project, globaldir, configdir, lockfile)
    os.execv("env", {"-i", "PATH=" .. os.getenv("PATH"), "HOME=" .. os.getenv("HOME"),
        "XMAKE_GLOBALDIR=" .. globaldir, "XMAKE_CONFIGDIR=" .. configdir, "XMAKE_ADDONS_SOURCEDIRS={}",
        os.programfile(), "lua", "-P", project, PIN, root, lockfile},
        {stdin = "/dev/null", stdout = path.join(project, "pin.log"), stderr = path.join(project, "pin.log")})
end

-- a free local port
local function free_port()
    return tonumber(os.iorunv("python3", {"-I", "-c", "import socket; s = socket.socket(); s.bind(('127.0.0.1', 0)); print(s.getsockname()[1])"}):trim())
end

-- git daemon serving base on a free port; returns the port and the pid of the daemon (for the stop)
local function daemon(base)
    local port = free_port()
    local pidfile = path.join(base, "daemon.pid")
    os.execv("/bin/sh", {"-c", "echo $$ > \"$1\"; exec git daemon --reuseaddr --export-all --listen=127.0.0.1 --port=\"$2\" --base-path=\"$3\" \"$3\"",
        "sh", pidfile, tostring(port), base}, {detach = true})
    for _ = 1, 100 do
        if os.isfile(pidfile) and #io.readfile(pidfile):trim() > 0 then
            break
        end
        os.execv("/bin/sleep", {"0.1"})
    end
    assert(os.isfile(pidfile), "git daemon did not start")
    return port, tonumber(io.readfile(pidfile):trim())
end

-- the commit of every lock entry for the arm64 architecture, by repository key name
local function lock_commits(lockfile)
    local commits = {}
    for key, item in pairs(io.load(lockfile)[LOCK_KEY] or {}) do
        commits[key:match("^(%w+)#")] = item.repo.commit
    end
    return commits
end

local function write_project(project, url, requires)
    io.writefile(path.join(project, "xmake.lua"), string.format([[
set_project("consumer")
set_policy("package.requires_lock", true)
add_repositories("recipes %s")
add_requires(%s)
target("app")
    set_kind("phony")
    add_packages(%s)
]], url, requires, requires))
end

-- the stale case: the lock is written at commit A, the checkout moves to B and the clone stays at A, then a requirement
-- is added to the locked project: its entry must take the checkout's commit B
local function stale_case(folder, fixed)
    local repository, older, newer = origin(folder)
    local repo = path.join(folder, "recipes")
    local serve = path.join(folder, "serve")
    local bare = path.join(serve, "recipes.git")
    local project = path.join(folder, "app")
    local global = path.join(folder, "global")
    local config = path.join(folder, "config")
    os.mkdir(repo)
    os.mkdir(project)
    os.mkdir(serve)
    git(repo, {"init", "-q", "-b", "main"})
    commit_recipes(repo, repository, {"testpkg", "testpkg2"}, older, "recipes at A")
    git(serve, {"init", "-q", "--bare", bare})
    git(repo, {"push", "-q", bare, "main"})
    local port, pid = daemon(serve)
    local url = string.format("git://127.0.0.1:%d/recipes.git", port)
    local lockfile = path.join(project, "xmake-requires.lock")
    local found = {}
    local ok = try {function ()
        write_project(project, url, '"testpkg"')
        if fixed then
            pin(repo, project, global, config, lockfile)
        end
        xmake(folder, project, global, config, {"f", "-y", "-p", "macosx", "-a", "arm64"})
        xmake(folder, project, global, config, {"require", "-y"})
        local commit_a = lock_commits(lockfile).testpkg

        -- the checkout moves on: B is the origin's main; the clone of the repository has not been refreshed
        local commit_b = commit_recipes(repo, repository, {"testpkg", "testpkg2"}, newer, "recipes at B")
        git(repo, {"push", "-q", bare, "main"})

        -- a requirement is added to the locked project
        write_project(project, url, '"testpkg", "testpkg2"')
        if fixed then
            pin(repo, project, global, config, lockfile)
        end
        xmake(folder, project, global, config, {"f", "-y", "-p", "macosx", "-a", "arm64"})
        xmake(folder, project, global, config, {"require", "-y"})
        local commits = lock_commits(lockfile)
        if commits.testpkg2 ~= commit_b then
            table.insert(found, string.format("testpkg2 is locked at %s, the checkout's commit is %s (testpkg, locked before, is at %s)",
                tostring(commits.testpkg2), commit_b, tostring(commit_a)))
        end
        return true
    end, catch {function (errors)
        table.insert(found, "the stale case stopped: " .. tostring(errors))
    end}}
    os.execv("/bin/kill", {tostring(pid)}, {try = true})
    return found
end

-- the deleted lock: a configure writes it again at the checkout's commit, with xmakew's --require=y when the lock is missing
local function deleted_lock_case(folder, fixed)
    local repository, older, newer = origin(folder)
    local repo = path.join(folder, "recipes")
    local serve = path.join(folder, "serve")
    local bare = path.join(serve, "recipes.git")
    local project = path.join(folder, "app")
    local global = path.join(folder, "global")
    local config = path.join(folder, "config")
    os.mkdir(repo)
    os.mkdir(project)
    os.mkdir(serve)
    git(repo, {"init", "-q", "-b", "main"})
    local head = commit_recipes(repo, repository, {"testpkg"}, newer, "recipes at the checkout")
    git(serve, {"init", "-q", "--bare", bare})
    git(repo, {"push", "-q", bare, "main"})
    local port, pid = daemon(serve)
    local url = string.format("git://127.0.0.1:%d/recipes.git", port)
    local lockfile = path.join(project, "xmake-requires.lock")
    local found = {}
    try {function ()
        write_project(project, url, '"testpkg"')
        xmake(folder, project, global, config, {"f", "-y", "-p", "macosx", "-a", "arm64"})
        xmake(folder, project, global, config, {"require", "-y"})
        os.rm(lockfile)

        -- with every package installed, the configure is the only step: xmakew adds --require=y when the lock is missing
        local flags = fixed and {"--require=y"} or {}
        xmake(folder, project, global, config, table.join({"f", "-y", "-p", "macosx", "-a", "arm64"}, flags))
        local after = os.isfile(lockfile) and lock_commits(lockfile).testpkg or nil
        if after ~= head then
            table.insert(found, string.format("a deleted lock is written again by configure at the checkout's commit %s, got %s", head, tostring(after)))
        end
    end, catch {function (errors)
        table.insert(found, "the deleted-lock case stopped: " .. tostring(errors))
    end}}
    os.execv("/bin/kill", {tostring(pid)}, {try = true})
    return found
end

function failures(opt)
    local fixed = os.getenv("STALE_CLONE_NOFIX") == nil
    local found = {}
    table.join2(found, stale_case(fixtures.scratch(), fixed))
    table.join2(found, deleted_lock_case(fixtures.scratch(), fixed))
    return found
end
