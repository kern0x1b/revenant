-- The slices of a universal package resolve the commit of the main architecture's lock section, end to end: a real
-- xmake configures and installs the package from a local repository of two commits, in the way packaging.universal
-- configures a slice, with its own config folder.
import("fixtures")

local GIT_IDENTITY = {"-c", "user.name=revenant", "-c", "user.email=revenant@invalid"}
local PACKAGE = "testpkg"
local LOCK_KEY = "macosx|arm64"

local function git(folder, args)
    return os.iorunv("git", table.join({"-C", folder}, GIT_IDENTITY, args)):trim()
end

-- A bare repository of the package source, with two commits: the older says "older", the newer says "newer". The recipe
-- of a commit names one of them as its version, as the dependency fixture does, so the lock pins a commit.
local function source(work, marker)
    io.writefile(path.join(work, "source.txt"), marker .. "\n")
    git(work, {"add", "."})
    git(work, {"commit", "-q", "-m", "source " .. marker})
    return git(work, {"rev-parse", "HEAD"})
end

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

-- The recipe of one commit: it installs the marker of the source commit it names as its version.
local function recipe(repository, version)
    return string.format([[
package("testpkg")
    set_description("the commit marker of a test repository")
    set_kind("binary")
    add_urls("file://%s")
    add_versions("1.0", "%s")
    on_install(function (package)
        io.writefile(path.join(package:installdir(), "installed.txt"), io.readfile("source.txt"))
    end)
]], repository, version)
end

local function commit(repo, text, message)
    io.writefile(path.join(repo, "packages", "t", PACKAGE, "xmake.lua"), text)
    git(repo, {"add", "."})
    git(repo, {"commit", "-q", "-m", message})
    return git(repo, {"rev-parse", "HEAD"})
end

-- Stdin is closed, so no prompt can wait for an answer, and the output of the run goes to its own log, so a hang shows
-- its last line. Each run gets a minimal environment of its own (no variable of the outer run leaks in) and its project
-- by -P. `timeout` bounds each run. The shared store and the cache of the checkout are not used: the run has no
-- variable that names them.
local function xmake(folder, project, globaldir, configdir, args)
    local log = path.join(folder, "xmake-" .. path.filename(configdir) .. "-" .. args[1] .. ".log")
    local env = {
        "PATH=" .. os.getenv("PATH"),
        "HOME=" .. os.getenv("HOME"),
        "XMAKE_GLOBALDIR=" .. globaldir,
        "XMAKE_CONFIGDIR=" .. configdir,
        "XMAKE_ADDONS_SOURCEDIRS={}",
    }
    -- the task comes first, as the dependency fixture writes it: `f -y -P <project>`
    local task = table.remove(args, 1)
    os.execv("env", table.join({"-i"}, env, {"timeout", "300", os.programfile(), task, "-P", project}, args, {"-vD"}), {
        stdin = "/dev/null",
        stdout = log,
        stderr = log,
    })
end

-- The marker the package installed in a fresh global folder: the one installed file of the run.
local function installed_marker(globaldir)
    local found = {}
    for _, file in ipairs(os.files(path.join(globaldir, "**", "installed.txt"))) do
        if os.isfile(file) then
            table.insert(found, file)
        end
    end
    if #found ~= 1 then
        return nil
    end
    return (io.readfile(found[1]):trim())
end

local function lock_commit(lockfile, key)
    local lock = io.load(lockfile)
    for name, item in pairs(lock[key] or {}) do
        if name:startswith(PACKAGE .. "#") then
            return item.repo and item.repo.commit
        end
    end
end

function failures(opt)
    local found = {}
    local packaging = import("@addon.revenant.packaging", {anonymous = true})
    local folder = fixtures.scratch()
    local repo = path.join(folder, "recipes")
    local project = path.join(folder, "app")
    os.mkdir(path.join(repo, "packages", "t", PACKAGE))
    os.mkdir(project)
    git(repo, {"init", "-q", "-b", "main"})
    local repository, source_older, source_newer = origin(folder)
    local older = commit(repo, recipe(repository, source_older), "recipe for the older source")
    local newer = commit(repo, recipe(repository, source_newer), "recipe for the newer source")
    io.writefile(path.join(project, "xmake.lua"), string.format([[
set_project("slices")
set_policy("package.requires_lock", true)
add_repositories("recipes %s")
add_requires("%s")
target("app")
    set_kind("phony")
    add_packages("%s")
]], repo, PACKAGE, PACKAGE))
    local lockfile = path.join(project, "xmake-requires.lock")

    -- the main architecture resolves the older commit, and the lock records it
    git(repo, {"checkout", "-q", older})
    xmake(folder, project, path.join(folder, "global-main"), path.join(folder, "config-main"), {"f", "-y", "-p", "macosx", "-a", "arm64"})
    xmake(folder, project, path.join(folder, "global-main"), path.join(folder, "config-main"), {"require", "-y"})
    if lock_commit(lockfile, LOCK_KEY) ~= older then
        table.insert(found, "the main architecture's lock records the older commit, got " .. tostring(lock_commit(lockfile, LOCK_KEY)))
        os.tryrm(folder)
        return found
    end
    if installed_marker(path.join(folder, "global-main")) ~= "older" then
        table.insert(found, "the main architecture installs the older marker, got " .. tostring(installed_marker(path.join(folder, "global-main"))))
    end

    -- the repository moves on: its branch is the newer commit
    git(repo, {"checkout", "-q", "main"})

    -- control: a slice without the copy has no lock section, so it installs from the moving branch
    xmake(folder, project, path.join(folder, "global-control"), path.join(folder, "config-control"), {"f", "-y", "-p", "macosx", "-a", "x86_64"})
    xmake(folder, project, path.join(folder, "global-control"), path.join(folder, "config-control"), {"require", "-y"})
    local control = installed_marker(path.join(folder, "global-control"))
    if control ~= "newer" then
        table.insert(found, "control: a slice without the copy installs the moving branch's newer marker, which is the bug; got " .. tostring(control))
    end

    -- packaging copies the main section over the slice's section, then the slice is configured from it
    packaging.sync_slice_locks({lockfile = lockfile, requires_lock = true, plat = "macosx", arch = "arm64", architectures = {"arm64", "x86_64"}})
    if lock_commit(lockfile, "macosx|x86_64") ~= older then
        table.insert(found, "the slice's section names the main architecture's commit after the copy")
    end
    xmake(folder, project, path.join(folder, "global-copy"), path.join(folder, "config-copy"), {"f", "-y", "-p", "macosx", "-a", "x86_64"})
    xmake(folder, project, path.join(folder, "global-copy"), path.join(folder, "config-copy"), {"require", "-y"})
    if installed_marker(path.join(folder, "global-copy")) ~= "older" then
        table.insert(found, "the slice configured after the copy installs the older commit's marker, got " .. tostring(installed_marker(path.join(folder, "global-copy"))))
    end

    -- the main section's pin moves to the newer commit: the slice follows it on the next configure
    local lock = io.load(lockfile)
    for name, item in pairs(lock[LOCK_KEY]) do
        if name:startswith(PACKAGE .. "#") then
            item.repo.commit = newer
        end
    end
    io.writefile(lockfile, string.serialize(lock, {orderkeys = true}))
    packaging.sync_slice_locks({lockfile = lockfile, requires_lock = true, plat = "macosx", arch = "arm64", architectures = {"arm64", "x86_64"}})
    xmake(folder, project, path.join(folder, "global-moved"), path.join(folder, "config-moved"), {"f", "-y", "-p", "macosx", "-a", "x86_64"})
    xmake(folder, project, path.join(folder, "global-moved"), path.join(folder, "config-moved"), {"require", "-y"})
    if installed_marker(path.join(folder, "global-moved")) ~= "newer" then
        local listed = os.files(path.join(folder, "global-moved", "**"))
        table.insert(found, "after the main pin moves, the slice follows it to the newer marker, got " .. tostring(installed_marker(path.join(folder, "global-moved"))) .. "; files under global-moved: " .. #listed)
        for _, file in ipairs(listed) do
            table.insert(found, "  " .. file)
        end
    end

    -- a project that locks its packages and has no section for the main architecture is refused before any slice
    local refused = fixtures.refusal(function ()
        packaging.sync_slice_locks({lockfile = path.join(folder, "absent.lock"), requires_lock = true, plat = "macosx", arch = "arm64", architectures = {"arm64", "x86_64"}})
    end)
    if not refused or not refused:find("has no [\"macosx|arm64\"] section", 1, true) then
        table.insert(found, "a lock with no main section is refused before a slice: " .. tostring(refused))
    end

    -- the scratch folder stays for a failure, so its logs can be read
    if #found == 0 then
        os.tryrm(folder)
    end
    return found
end
