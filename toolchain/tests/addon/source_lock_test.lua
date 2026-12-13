import("fixtures")
import("core.base.process")

-- Two concurrent installs of one package, from two projects that share a store, must both succeed
-- and leave one intact install: upstream's package lock (cachedir/package.lock) is what keeps them apart.

local PACKAGE = [[
package("racefix")
    set_kind("library")
    add_urls("%s")
    add_versions("1.0", "%s")
    on_install(function (package)
        -- long enough that the second process starts while the first still holds the install
        os.sleep(3000)
        io.writefile(path.join(package:installdir(), "intact.txt"), "intact")
    end)
]]

local function origin(folder)
    local source = path.join(folder, "origin", "release-1")
    os.mkdir(path.join(source, "include"))
    io.writefile(path.join(source, "include", "racefix.h"), "int racefix(void);\n")
    local archive = path.join(folder, "racefix-1.0.tar.gz")
    os.vrunv("tar", {"-czf", archive, "-C", path.join(folder, "origin"), "release-1"})
    return archive, hash.sha256(archive)
end

local function project_of(folder, repo, name)
    local project = path.join(folder, "project-" .. name)
    os.mkdir(project)
    io.writefile(path.join(project, "xmake.lua"), table.concat({
        "add_repositories(\"fake " .. repo .. "\")",
        "add_requires(\"racefix 1.0\")",
        "target(\"nop\")",
        "    set_kind(\"phony\")",
        "    add_packages(\"racefix\")",
        ""
    }, "\n"))
    return project
end

-- Serialized (default): the install runs under a lock file in the scratch folder, through install_once.lua.
-- TEMPORARY WORKAROUND for the upstream race in package.lua:829 (draft: .cache/scratch/261/upstream-filelock.md).
local function spawn(folder, project, envs, name, serialize)
    local done = path.join(folder, name .. ".done")
    local log = path.join(folder, name .. ".log")
    local wrapper = path.join(folder, name .. ".sh")
    io.writefile(wrapper, "#!/bin/sh\n\"$@\"\necho $? > \"$DONE\"\n")
    os.execv("chmod", {"755", wrapper})
    -- a clean environment: the outer light run's XMAKE_* variables must not reach the install
    local environment = {}
    for key, value in pairs(table.join({PATH = os.getenv("PATH"), HOME = os.getenv("HOME")}, envs, {DONE = done})) do
        table.insert(environment, key .. "=" .. value)
    end
    local install = {os.programfile(), "require", "-y", "-P", project}
    if serialize then
        local helper = path.join(os.projectdir(), "toolchain", "tools", "install_once.lua")
        install = table.join({os.programfile(), "lua", helper, path.join(folder, "install.lock")}, install)
    end
    local child = process.openv(wrapper, install, {envs = environment, curdir = project, stdout = log, stderr = log})
    return {child = child, done = done, log = log}
end

local function finish(run, limit)
    local waited = 0
    while not os.isfile(run.done) and waited < limit do
        os.sleep(200)
        waited = waited + 200
    end
    local ended = os.isfile(run.done)
    run.child:close()
    local status = ended and io.readfile(run.done):trim() or nil
    return status, io.readfile(run.log) or ""
end

function failures(opt)
    local found = {}
    local folder = fixtures.scratch()
    local archive, sha256 = origin(folder)
    local repo = path.join(folder, "repo")
    local package = path.join(repo, "packages", "r", "racefix")
    os.mkdir(package)
    io.writefile(path.join(package, "xmake.lua"), PACKAGE:format(archive, sha256))
    local store = path.join(folder, "store")
    os.mkdir(store)
    local envs = {XMAKE_GLOBALDIR = store, XMAKE_MAIN_REPO = fixtures.empty_repository(folder)}

    -- both start together: the second must wait for the first's lock, not install over it
    local serialize = not (opt and opt.serialize == false)
    local first = spawn(folder, project_of(folder, repo, "a"), envs, "a", serialize)
    local second = spawn(folder, project_of(folder, repo, "b"), envs, "b", serialize)
    local first_status, first_log = finish(first, 240000)
    local second_status, second_log = finish(second, 240000)
    if first_status ~= "0" then
        table.insert(found, "the first concurrent install did not succeed (" .. tostring(first_status) .. "): " .. first_log)
    end
    if second_status ~= "0" then
        table.insert(found, "the second concurrent install did not succeed (" .. tostring(second_status) .. "): " .. second_log)
    end

    -- the install folders of the global folder's packages; its download cache keeps a folder of its own
    local packages = path.join(store, ".xmake", "packages", "r", "racefix", "1.0")
    local installs = os.dirs(path.join(packages, "*"))
    if #installs ~= 1 then
        table.insert(found, "two concurrent installs left " .. #installs .. " install folders, not one")
    end
    local intact = os.files(path.join(packages, "*", "intact.txt"))
    if #intact ~= 1 or (#intact == 1 and io.readfile(intact[1]) ~= "intact") then
        table.insert(found, "the install left no intact marker: " .. tostring(#intact) .. " found")
    end
    os.tryrm(folder)
    return found
end
