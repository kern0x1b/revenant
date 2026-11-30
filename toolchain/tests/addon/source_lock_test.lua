import("fixtures")
import("core.base.process")

local PATCH = "--- a/data.txt\n+++ b/data.txt\n@@ -1 +1 @@\n-pristine\n+patched\n"

local PACKAGE = [[
package("racefix")
    set_kind("library")
    add_urls("%s")
    add_versions("1.0", "%s")
    add_configs("variant", {description = "the build of the package that this process installs", default = "a", type = "string"})
    on_load(function (package)
        io.writefile(path.join(os.getenv("RACE_MARKERS"), os.getenv("RACE_NAME") .. ".started"), "started")
    end)
    on_source(function (package)
        %s
    end)
    on_install(function (package)
        local markers = os.getenv("RACE_MARKERS")
        local name = os.getenv("RACE_NAME")
        local other = name == "a" and "b" or "a"
        local data = path.absolute("data.txt")
        io.writefile(path.join(markers, name .. ".unpacked"), os.isfile(path.join(markers, "a.finished")) and "after" or "before")
        local held = 0
        while name == "b" and not os.isfile(path.join(markers, "a.seen")) and held < 90000 do
            os.sleep(100)
            held = held + 100
        end
        os.vrunv("patch", {"-p1", "-i", path.join(package:scriptdir(), "patches", "fix.patch")})
        io.writefile(path.join(markers, name .. ".patched"), "patched")
        local waited = 0
        if os.getenv("RACE_SAME") == "1" then
            while name == "a" and not os.isfile(path.join(markers, "b.started")) and waited < 90000 do
                os.sleep(100)
                waited = waited + 100
            end
            if name == "a" then
                os.sleep(5000)
            end
        else
            while not os.isfile(path.join(markers, other .. ".unpacked")) and waited < 90000 do
                os.sleep(100)
                waited = waited + 100
            end
        end
        io.writefile(path.join(markers, name .. ".seen"), io.readfile(data))
        io.writefile(path.join(package:installdir("include"), "racefix.h"), "int racefix(void);\n")
        io.writefile(path.join(markers, name .. ".finished"), "finished")
    end)
]]

local SHARED = ""
local OWN = [[import("package_recipes", {rootdir = "%s", anonymous = true}).own_cache(package)]]

local function origin(folder)
    local release = path.join(folder, "release-1")
    os.mkdir(release)
    io.writefile(path.join(release, "data.txt"), "pristine\n")
    local archive = path.join(folder, "release-1.tar.gz")
    os.vrunv("tar", {"-czf", archive, "-C", folder, "release-1"})
    return archive, hash.sha256(archive)
end

local function project_of(folder, repo, variant, name)
    local project = path.join(folder, "project-" .. name)
    os.mkdir(project)
    io.writefile(path.join(project, "xmake.lua"), table.concat({
        "add_repositories(\"fake " .. repo .. "\")",
        "add_requires(\"fake@racefix\", {alias = \"racefix\", configs = {variant = \"" .. variant .. "\"}})",
        "target(\"nop\")",
        "    set_kind(\"phony\")",
        "    add_packages(\"racefix\")",
        ""
    }, "\n"))
    return project
end

local function waited_for(file, limit)
    local waited = 0
    while not os.isfile(file) and waited < limit do
        os.sleep(100)
        waited = waited + 100
    end
    return os.isfile(file)
end

local function spawn(folder, project, envs, name)
    local done = path.join(folder, name .. ".done")
    local log = path.join(folder, name .. ".log")
    local wrapper = path.join(folder, name .. ".sh")
    io.writefile(wrapper, "#!/bin/sh\n\"$@\"\necho $? > \"$DONE\"\n")
    os.execv("chmod", {"755", wrapper})
    local environment = {}
    for key, value in pairs(table.join(os.getenvs(), envs, {DONE = done})) do
        table.insert(environment, key .. "=" .. value)
    end
    local child = process.openv(wrapper, {os.programfile(), "require", "-y", "-P", project},
                                {envs = environment, curdir = project, stdout = log, stderr = log})
    return {child = child, done = done, log = log}
end

local function finish(run, limit)
    local ended = waited_for(run.done, limit)
    run.child:close()
    local status = ended and io.readfile(run.done):trim() or nil
    return status, io.readfile(run.log) or ""
end

local function two_builds(source, same)
    local report = {errors = {}, seen = {}}
    local variants = same and {a = "a", b = "a"} or {a = "a", b = "b"}
    local folder = fixtures.scratch()
    local archive, sha256 = origin(folder)
    local repo = path.join(folder, "repo")
    local package = path.join(repo, "packages", "r", "racefix")
    os.mkdir(path.join(package, "patches"))
    io.writefile(path.join(package, "patches", "fix.patch"), PATCH)
    io.writefile(path.join(package, "xmake.lua"), PACKAGE:format(archive, sha256, source))
    local store = path.join(folder, "store")
    local markers = path.join(folder, "markers")
    os.mkdir(store)
    os.mkdir(markers)
    local envs = {XMAKE_GLOBALDIR = store, XMAKE_MAIN_REPO = fixtures.empty_repository(folder), RACE_MARKERS = markers, RACE_SAME = same and "1" or "0"}

    local first = spawn(folder, project_of(folder, repo, variants.a, "a"), table.join(envs, {RACE_NAME = "a"}), "a")
    if not waited_for(path.join(markers, "a.patched"), 120000) then
        table.insert(report.errors, "the first install did not reach its patch step: " .. (io.readfile(first.log) or ""))
    end
    local second = spawn(folder, project_of(folder, repo, variants.b, "b"), table.join(envs, {RACE_NAME = "b"}), "b")
    local first_status, first_log = finish(first, 120000)
    local second_status, second_log = finish(second, 120000)
    if first_status ~= "0" then
        table.insert(report.errors, "the first install of the package did not succeed (" .. tostring(first_status) .. "): " .. first_log)
    end
    if second_status ~= "0" then
        table.insert(report.errors, "the second install of the package did not succeed (" .. tostring(second_status) .. "): " .. second_log)
    end
    for _, variant in ipairs({"a", "b"}) do
        local seen = path.join(markers, variant .. ".seen")
        report.seen[variant] = os.isfile(seen) and io.readfile(seen) or nil
    end
    local order = path.join(markers, "b.unpacked")
    report.order = os.isfile(order) and io.readfile(order) or nil
    os.tryrm(folder)
    return report
end

function failures(opt)
    local found = {}
    local own = OWN:format(opt.modules)

    -- in the one source folder xmake gives a name and version, the second
    -- install unpacks over the first, which may then fail either of the two
    local control = two_builds(SHARED)
    if control.order ~= "before" then
        table.insert(found, "two installs of different configs do not overlap (" .. tostring(control.order) .. "), so a pass proves nothing: " .. table.concat(control.errors, "\n"))
    end
    if control.seen.a ~= "pristine\n" then
        table.insert(found, "the control, which shares one cache folder, compiled " .. string.format("%q", tostring(control.seen.a)) ..
            ": the race this test stands for did not happen, so a pass proves nothing")
    end

    local apart = two_builds(own)
    for _, line in ipairs(apart.errors) do
        table.insert(found, line)
    end
    for _, variant in ipairs({"a", "b"}) do
        if apart.seen[variant] ~= "patched\n" then
            table.insert(found, "the install of build " .. variant .. " compiled the source as " .. string.format("%q", tostring(apart.seen[variant])) ..
                ", not patched: another install of the same package unpacked over the folder this one was building in")
        end
    end

    for _, case in ipairs({{"control", SHARED}, {"own cache", own}}) do
        local same = two_builds(case[2], true)
        for _, line in ipairs(same.errors) do
            table.insert(found, "two installs of one key, " .. case[1] .. ": " .. line)
        end
        if same.order == "before" then
            table.insert(found, "two installs of one key, " .. case[1] .. ": the second was installing while the first still was")
        end
        if same.seen.a ~= "patched\n" then
            table.insert(found, "two installs of one key, " .. case[1] .. ": the first compiled the source as " .. string.format("%q", tostring(same.seen.a)) ..
                ", not patched: the second unpacked over the folder it was building in")
        end
        if same.seen.b ~= nil and same.seen.b ~= "patched\n" then
            table.insert(found, "two installs of one key, " .. case[1] .. ": the second compiled the source as " .. string.format("%q", same.seen.b) .. ", not patched")
        end
    end
    return found
end
