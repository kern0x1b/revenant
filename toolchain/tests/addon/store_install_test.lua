import("fixtures")

local PACKAGE = [[
package("kept")
    set_kind("library")
    add_urls("%s")
    add_versions("1.0", "%s")
    add_resources("1.0", "extra", "%s", "%s")
    add_configs("variant", {description = "tells two builds of the package apart", default = "a", type = "string"})
    on_install(function (package)
        assert(os.isfile("data.txt"))
        local unpacked = os.files(path.join(package:resourcedir("extra"), "**extra.txt"))
        assert(#unpacked == 1, "the resource is not unpacked: " .. table.concat(os.filedirs(path.join(package:resourcedir("extra"), "**")), " "))
        io.writefile("built.txt", "left in the build folder\n")
        if package:config("variant") == "broken" then
            raise("this build fails")
        end
        io.writefile(path.join(package:installdir("include"), "kept.h"), "int kept(void);\n")
    end)
]]

local function tarball(folder, name, file)
    local source = path.join(folder, name)
    os.mkdir(source)
    io.writefile(path.join(source, file), name .. "\n")
    local archive = path.join(folder, name .. ".tar.gz")
    os.vrunv("tar", {"-czf", archive, "-C", folder, name})
    return archive, hash.sha256(archive)
end

local function require_in(project, envs, variant)
    io.writefile(path.join(project, "xmake.lua"), table.concat({
        "add_repositories(\"fake " .. envs.REPOSITORY .. "\")",
        "add_requires(\"fake@kept\", {alias = \"kept\", configs = {variant = \"" .. variant .. "\"}})",
        "target(\"nop\")",
        "    set_kind(\"phony\")",
        "    add_packages(\"kept\")",
        ""
    }, "\n"))
    local log = path.join(project, "require.log")
    local status = os.execv(os.programfile(), {"require", "-y", "-P", project},
                            {envs = table.join(os.getenvs(), envs), curdir = project, stdout = log, stderr = log, try = true})
    return status == 0, io.readfile(log) or ""
end

-- the installs of the package, a link of a generation counted with the folder it points to
local function installs(globaldir)
    local found = {}
    for _, entry in ipairs(os.filedirs(path.join(globaldir, "packages", "k", "kept", "1.0", "*"))) do
        if not entry:endswith(".lock") and not entry:endswith(".tmp") and not os.islink(entry) then
            table.insert(found, entry)
        end
    end
    table.sort(found)
    return found
end

local function build_folders(globaldir)
    return os.dirs(path.join(globaldir, "cache", "packages", "*", "k", "kept", "1.0", "*"))
end

function failures()
    local found = {}
    local function expect(condition, line)
        if not condition then
            table.insert(found, line)
        end
    end

    local folder = fixtures.scratch()
    local archive, sha256 = tarball(folder, "release", "data.txt")
    local resource, resource_sha256 = tarball(folder, "extra", "extra.txt")
    local repository = path.join(folder, "repo")
    io.writefile(path.join(repository, "packages", "k", "kept", "xmake.lua"), PACKAGE:format(archive, sha256, resource, resource_sha256))
    local project = path.join(folder, "project")
    os.mkdir(project)
    local store = path.join(folder, "store")
    os.mkdir(store)
    local globaldir = path.join(store, ".xmake")
    local envs = {XMAKE_GLOBALDIR = store, XMAKE_MAIN_REPO = fixtures.empty_repository(folder), REPOSITORY = repository}

    -- a month of builds that is over, and the install of another project, which still exists
    local pastmonth = path.join(globaldir, "cache", "packages", "2001")
    os.mkdir(path.join(pastmonth, "k", "kept", "1.0", "left"))
    local other = path.join(folder, "other")
    os.mkdir(other)
    local other_ok, other_log = require_in(other, envs, "other")
    expect(other_ok, "the install of the other project failed: " .. other_log)
    local kept_other = installs(globaldir)
    expect(#kept_other == 1, "the first require leaves " .. #kept_other .. " installs, not one")
    expect(not os.isdir(pastmonth), "the build folder of a past month stays after a require")

    local ok, log = require_in(project, envs, "a")
    expect(ok, "the first install failed: " .. log)
    local first = installs(globaldir)
    expect(#first == 2, "two projects, two variants: " .. #first .. " installs, not two")
    local install = first[1] and first[1] or ""
    expect(os.isfile(path.join(install, "include", "kept.h")), "the install has no header: " .. install)
    local left = build_folders(globaldir)
    expect(#left == 0, "the build left its cache folder after the install: " .. table.concat(left, ", "))
    for _, digest in ipairs({sha256, resource_sha256}) do
        expect(os.isfile(path.join(globaldir, "cache", "downloads", digest)), "a verified download is not kept: " .. digest)
    end

    -- another build of the version has both downloads without their origin
    os.rm(archive)
    os.rm(resource)
    ok, log = require_in(project, envs, "b")
    expect(ok, "a second build did not take the kept downloads: " .. log)
    local second = installs(globaldir)
    expect(#second == 2, "a require after a change of the configuration leaves " .. #second .. " installs, not two")
    local names = {}
    for _, entry in ipairs(second) do
        names[entry] = true
    end
    local survivors = 0
    for _, entry in ipairs(first) do
        if names[entry] then
            survivors = survivors + 1
        end
    end
    expect(survivors == 1, "the install the project left must go and the one of the other project stay: " .. survivors .. " of the first two stay")
    expect(#os.files(path.join(globaldir, "cache", "downloads", "*")) == 2, "a download is kept more than once")
    expect(#build_folders(globaldir) == 0, "the second build left its cache folder")

    -- an install which a process is installing, its lock held, is not touched
    os.sleep(1100)
    local held
    for _, entry in ipairs(second) do
        if not entry:find(path.filename(path.directory(second[1])), 1, true) then
            held = entry
        end
    end
    held = held or second[1]
    local lock = io.openlock(held .. ".lock")
    expect(lock and lock:trylock(), "the lock of an install cannot be taken")
    ok, log = require_in(project, envs, "c")
    expect(ok, "the third variant failed: " .. log)
    expect(os.isdir(held), "an install whose lock a process holds was removed")
    if lock then
        lock:unlock()
        lock:close()
    end

    -- xmake sees a changed xmake.lua by its time in whole seconds, and then configures before it installs
    os.sleep(1100)
    local before = installs(globaldir)
    ok, log = require_in(project, envs, "broken")
    expect(not ok, "the broken build succeeded: " .. log)
    left = build_folders(globaldir)
    expect(#left == 1 and #os.files(path.join(left[1], "**", "built.txt")) == 1, "a failed build does not keep what it left")
    local after = installs(globaldir)
    expect(#after == #before, "a require which failed removed an install: " .. #after .. " of " .. #before .. " stay")

    os.tryrm(folder)
    return found
end
