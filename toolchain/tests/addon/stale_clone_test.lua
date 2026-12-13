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

-- the clone of a repository in a config folder, where xmake keeps it: <configdir>/.xmake/<plat>/<arch>/repositories/<name>
local function slice_clone(configdir, name)
    return path.join(configdir, ".xmake", "macosx", "arm64", "repositories", name)
end

-- the project declares each repository by name, and requires the packages
local function write_project(project, urls, requires)
    local names = {}
    for name in pairs(urls) do
        table.insert(names, name)
    end
    table.sort(names)
    local repositories = {}
    for _, name in ipairs(names) do
        table.insert(repositories, string.format('add_repositories("%s %s")', name, urls[name]))
    end
    io.writefile(path.join(project, "xmake.lua"), string.format([[
set_project("consumer")
set_policy("package.requires_lock", true)
%s
add_requires(%s)
target("app")
    set_kind("phony")
    add_packages(%s)
]], table.concat(repositories, "\n"), requires, requires))
end

-- the stale case: the lock is written at commit A, the checkout moves to B and the clones stay at A, then a requirement
-- is added to the locked project: its entry must take the checkout's commit B. A second repository (its lock entry stays
-- at the commit it was locked at) and a slice's clone (configured with its XMAKE_CONFIGDIR, as packaging does) are pinned too.
local function stale_case(folder, fixed)
    local repository, older, newer = origin(folder)
    local repo = path.join(folder, "recipes")
    local others = path.join(folder, "others")
    local serve = path.join(folder, "serve")
    local project = path.join(folder, "app")
    local global = path.join(folder, "global")
    local config = path.join(folder, "config")
    local slice = path.join(folder, "slice", "config")
    local lockfile = path.join(project, "xmake-requires.lock")
    os.mkdir(repo)
    os.mkdir(others)
    os.mkdir(project)
    os.mkdir(serve)
    git(repo, {"init", "-q", "-b", "main"})
    git(others, {"init", "-q", "-b", "main"})
    commit_recipes(repo, repository, {"testpkg", "testpkg2"}, older, "recipes at A")
    commit_recipes(others, repository, {"testpkg3"}, older, "others at O")
    local bare = path.join(serve, "recipes.git")
    local bare_others = path.join(serve, "others.git")
    git(serve, {"init", "-q", "--bare", bare})
    git(serve, {"init", "-q", "--bare", bare_others})
    git(repo, {"push", "-q", bare, "main"})
    git(others, {"push", "-q", bare_others, "main"})
    local port, pid = daemon(serve)
    local url = string.format("git://127.0.0.1:%d/recipes.git", port)
    local others_url = string.format("git://127.0.0.1:%d/others.git", port)
    -- the checkout is a working copy of the served repository: its origin is the url the project declares
    git(repo, {"remote", "add", "origin", url})
    local commit_o = git(others, {"rev-parse", "HEAD"})
    local urls = {recipes = url, others = others_url}
    local found = {}
    try {function ()
        -- an earlier run left a slice's clone of the repository, at A (a plain clone, as xmake makes it)
        git(folder, {"clone", "-q", url, slice_clone(slice, "recipes")})

        write_project(project, urls, '"testpkg", "testpkg3"')
        if fixed then
            pin(repo, project, global, config, lockfile)
        end
        xmake(folder, project, global, config, {"f", "-y", "-p", "macosx", "-a", "arm64"})
        xmake(folder, project, global, config, {"require", "-y"})

        -- the checkout moves on to B, and the origin follows; the clones stay where they are
        local commit_b = commit_recipes(repo, repository, {"testpkg", "testpkg2"}, newer, "recipes at B")
        git(repo, {"push", "-q", bare, "main"})
        local moved_o = commit_recipes(others, repository, {"testpkg3"}, newer, "others at O2")
        git(others, {"push", "-q", bare_others, "main"})

        -- a requirement is added to the locked project
        write_project(project, urls, '"testpkg", "testpkg2", "testpkg3"')
        if fixed then
            pin(repo, project, global, config, lockfile)
            -- packaging pins the slice before the slice configures, with the slice's XMAKE_CONFIGDIR
            pin(repo, project, global, slice, lockfile)
        end
        xmake(folder, project, global, config, {"f", "-y", "-p", "macosx", "-a", "arm64"})
        xmake(folder, project, global, config, {"require", "-y"})
        local commits = lock_commits(lockfile)
        if commits.testpkg2 ~= commit_b then
            table.insert(found, string.format("testpkg2 is locked at %s, the checkout's commit is %s (testpkg, locked before, is at %s)",
                tostring(commits.testpkg2), commit_b, tostring(commits.testpkg)))
        end
        if commits.testpkg3 ~= commit_o then
            table.insert(found, string.format("testpkg3 is locked at %s, its locked commit is %s: a repository other than the checkout's moved",
                tostring(commits.testpkg3), commit_o))
        end
        local slice_recipes = git(slice_clone(slice, "recipes"), {"rev-parse", "HEAD"})
        if slice_recipes ~= commit_b then
            table.insert(found, string.format("the slice's clone of the checkout's repository is at %s, the checkout's commit is %s", slice_recipes, commit_b))
        end
        if fixed then
            if git(slice_clone(slice, "others"), {"rev-parse", "HEAD"}) ~= commit_o then
                table.insert(found, "the slice's clone of the other repository is not at its locked commit " .. commit_o)
            end
            -- a lock that names one repository at two commits is refused, before any configure
            local bad = path.join(project, "xmake-requires-bad.lock")
            local lock = io.load(lockfile)
            lock[LOCK_KEY]["testpkg3#disagree"] = {repo = {url = others_url, commit = moved_o}, version = "1.0"}
            io.writefile(bad, string.serialize(lock, {orderkeys = true}))
            local refused = false
            try {function ()
                pin(repo, project, global, config, bad)
            end, catch {function ()
                refused = true
            end}}
            if not refused then
                table.insert(found, "a lock naming one repository at two commits was not refused")
            end
        end
    end, catch {function (errors)
        table.insert(found, "the stale case stopped: " .. tostring(errors))
    end}}
    os.execv("/bin/kill", {tostring(pid)}, {try = true})
    return found
end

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
        write_project(project, {recipes = url}, '"testpkg"')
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
