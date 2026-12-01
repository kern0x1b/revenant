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

local function recorded(globaldir)
    local installs = {}
    for _, file in ipairs(os.files(path.join(globaldir, "users", "*.txt"))) do
        local record = io.load(file)
        for setname, set in pairs(record.sets) do
            for install in pairs(set) do
                table.insert(installs, {project = record.project, set = setname, install = install})
            end
        end
    end
    return installs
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

    local ok, log = require_in(project, envs, "a")
    expect(ok, "the first install failed: " .. log)
    local first = recorded(globaldir)
    expect(#first == 1, "one require records " .. #first .. " installs, not one")
    local install = first[1] and first[1].install or ""
    expect(first[1] and path.filename(first[1].project) == "project", "the record does not name the project which required")
    expect(first[1] and first[1].set == os.host() .. "/" .. os.arch(), "the record has no set of the platform and architecture")
    expect(install:startswith("k/kept/1.0/") and os.isfile(path.join(globaldir, "packages", install, "include", "kept.h")),
           "the record does not name the folder of the install: " .. install)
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
    local second = recorded(globaldir)
    expect(#second == 1 and second[1].install ~= install,
           "a require of the whole project does not replace what the project resolved: " .. #second .. " installs recorded")
    expect(#os.files(path.join(globaldir, "cache", "downloads", "*")) == 2, "a download is kept more than once")
    expect(#build_folders(globaldir) == 0, "the second build left its cache folder")

    -- xmake sees a changed xmake.lua by its time in whole seconds, and then configures before it installs
    os.sleep(1100)
    ok, log = require_in(project, envs, "broken")
    expect(not ok, "the broken build succeeded: " .. log)
    left = build_folders(globaldir)
    expect(#left == 1 and #os.files(path.join(left[1], "**", "built.txt")) == 1, "a failed build does not keep what it left")
    local names = {}
    for _, entry in ipairs(recorded(globaldir)) do
        names[path.filename(entry.install)] = true
    end
    expect(left[1] and names[path.filename(left[1])], "a failed build is not recorded, so nothing keeps its folder")
    expect(second[1] and names[path.filename(second[1].install)],
           "a require which failed dropped the install the project resolved before")

    os.tryrm(folder)
    return found
end
