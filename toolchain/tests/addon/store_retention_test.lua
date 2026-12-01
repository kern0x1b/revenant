import("fixtures")
import("core.base.process")

local DAY = 24 * 60 * 60

local PACKAGE = [[
package("swept")
    set_kind("library")
    add_urls("%s")
    add_versions("1.0", "%s")
    add_versions("2.0", "%s")
    on_load(function (package)
        -- holds a require between the loading of its packages and the record of them
        local gate = os.getenv("SWEPT_GATE")
        if gate then
            io.writefile(gate .. ".loaded", "loaded\n")
            local until_ = os.mclock() + 60000
            while not os.isfile(gate .. ".go") and os.mclock() < until_ do
                os.sleep(50)
            end
        end
    end)
    on_install(function (package)
        io.writefile(path.join(package:installdir("include"), "swept.h"), "int swept(void);\n")
    end)
]]

local function repository_in(folder)
    local release = path.join(folder, "release")
    io.writefile(path.join(release, "data.txt"), "release\n")
    local archive = path.join(folder, "release.tar.gz")
    os.vrunv("tar", {"-czf", archive, "-C", folder, "release"})
    local repository = path.join(folder, "repo")
    local sum = hash.sha256(archive)
    io.writefile(path.join(repository, "packages", "s", "swept", "xmake.lua"), PACKAGE:format(archive, sum, sum))
    return repository
end

local function require_arguments(project)
    return {"require", "-y", "-P", project}
end

local function checkout_of(folder, repository, version, envs)
    local project = path.join(folder, "checkout-" .. version)
    io.writefile(path.join(project, "xmake.lua"), table.concat({
        "add_repositories(\"fake " .. repository .. "\")",
        "add_requires(\"fake@swept " .. version .. "\", {alias = \"swept\"})",
        "target(\"nop\")",
        "    set_kind(\"phony\")",
        "    add_packages(\"swept\")",
        ""
    }, "\n"))
    local log = path.join(project, "require.log")
    local status = os.execv(os.programfile(), require_arguments(project),
                            {envs = table.join(os.getenvs(), envs), curdir = project, stdout = log, stderr = log, try = true})
    return project, status == 0, io.readfile(log) or ""
end

local function installed_by(globaldir, project)
    for _, file in ipairs(os.files(path.join(globaldir, "users", "*.txt"))) do
        local record = io.load(file)
        if path.filename(record.project) == path.filename(project) then
            for _, set in pairs(record.sets) do
                for install in pairs(set) do
                    return install
                end
            end
        end
    end
end

-- an install as one which no require has recorded
local function install_of(packages, digit, about)
    about = about or {}
    local name = "h/hand/1/" .. string.rep(digit, 32) .. (about.generation and ".g" .. about.generation or "")
    local folder = path.join(packages, name)
    io.writefile(path.join(folder, "data"), digit .. "\n")
    io.save(path.join(folder, "manifest.txt"), {plat = "iphoneos", arch = "armv7", deps = about.deps})
    if about.references then
        io.save(path.join(folder, "references.txt"), about.references)
    end
    return folder, name
end

-- a sweep, in a process of its own, while a require is between loading its packages and recording them
local SWEEP = [[
function main(modules, store, now, report)
    local store_retention = import("store_retention", {rootdir = modules, anonymous = true})
    local swept = store_retention.sweep(store, {remove = true, now = tonumber(now)})
    io.save(report, {error = swept.error, removed = #swept.removed})
end
]]

local function race(arguments, store_retention, expect)
    local folder = fixtures.scratch()
    local repository = repository_in(folder)
    local store = path.join(folder, "store")
    local globaldir = path.join(store, "xmake-global", ".xmake")
    os.mkdir(path.join(store, "xmake-global"))
    local envs = {XMAKE_GLOBALDIR = path.join(store, "xmake-global"), XMAKE_MAIN_REPO = fixtures.empty_repository(folder)}
    local project, ok, log = checkout_of(folder, repository, "1.0", envs)
    local name = ok and installed_by(globaldir, project)
    expect(name, "the require before the race failed: " .. log)
    if not name then
        return
    end
    local install = path.join(globaldir, "packages", name)
    local sentinel = path.join(install, "sentinel")
    io.writefile(sentinel, "a require which installed again would not bring this back\n")
    -- nothing says that anybody uses it, and its term has begun
    os.rm(path.join(globaldir, "users"))
    os.tryrm(path.join(install, "references.txt"))
    local now = os.time()
    local first = store_retention.sweep(store, {remove = true, now = now})
    expect(not first.error and #first.waiting == 1, "the install is not waiting for its term before the race")

    local gate = path.join(folder, "gate")
    local script = path.join(folder, "sweep.lua")
    local report = path.join(folder, "sweep.txt")
    io.writefile(script, SWEEP)
    -- process.openv takes a list of NAME=value, unlike os.execv: given a table of names it drops them all
    local environment = {}
    for key, value in pairs(table.join(os.getenvs(), envs, {SWEPT_GATE = gate})) do
        table.insert(environment, key .. "=" .. value)
    end
    local requiring = process.openv(os.programfile(), require_arguments(project),
                                    {envs = environment, curdir = project,
                                     stdout = path.join(folder, "requiring.log"), stderr = path.join(folder, "requiring.err")})
    local until_ = os.mclock() + 60000
    while not os.isfile(gate .. ".loaded") and os.mclock() < until_ do
        os.sleep(50)
    end
    expect(os.isfile(gate .. ".loaded"), "the require did not reach the loading of its package: " ..
           (os.isfile(path.join(folder, "requiring.log")) and io.readfile(path.join(folder, "requiring.log")) or "") ..
           (os.isfile(path.join(folder, "requiring.err")) and io.readfile(path.join(folder, "requiring.err")) or ""))
    local sweeping = process.openv(os.programfile(), {"lua", script, arguments.modules, store, tostring(now + 8 * DAY), report},
                                   {stdout = path.join(folder, "sweeping.log"), stderr = path.join(folder, "sweeping.err")})
    -- long enough for a sweep which the require does not hold off to be done
    local early = sweeping:wait(10000)
    io.writefile(gate .. ".go", "go\n")
    local _, required = requiring:wait(120000)
    if early == 0 then
        sweeping:wait(120000)
    end
    requiring:close()
    sweeping:close()
    local swept = os.isfile(report) and io.load(report)
    expect(required == 0, "the require during the sweep failed: " .. io.readfile(path.join(folder, "requiring.log")))
    expect(swept and not swept.error, "the sweep during the require did not finish")
    expect(early == 0, "the sweep did not wait for the require which was selecting its installs")
    expect(os.isfile(sentinel), "the sweep removed the install which a require had just selected")
    os.tryrm(folder)
end

local function dylib(file, install_name)
    local source = file .. ".c"
    io.writefile(source, "int loaded_symbol_" .. path.basename(file) .. "(void) { return 0; }\n")
    os.vrunv("xcrun", {"clang", "-dynamiclib", "-install_name", install_name, "-o", file, source})
end

-- a tool which loads a library of one install through an rpath and one of another relative to itself,
-- neither of which its manifest names
local function loading_installs(store, packages)
    local by_rpath = install_of(packages, "a")
    local by_loader = install_of(packages, "b")
    local tool, tool_name = install_of(packages, "c")
    local first = path.join(by_rpath, "lib", "libfirst.dylib")
    local second = path.join(by_loader, "lib", "libsecond.dylib")
    os.mkdir(path.directory(first))
    os.mkdir(path.directory(second))
    os.mkdir(path.join(tool, "bin"))
    dylib(first, "@rpath/libfirst.dylib")
    dylib(second, "@loader_path/../../" .. path.filename(by_loader) .. "/lib/libsecond.dylib")
    local main = path.join(store, "tool.c")
    io.writefile(main, "int main(void) { return 0; }\n")
    os.vrunv("xcrun", {"clang", "-o", path.join(tool, "bin", "tool"), main, first, second, "-Wl,-rpath," .. path.join(by_rpath, "lib")})
    io.writefile(path.join(store, "roots", "tool.txt"), tool_name .. "\n")
    return {["an install which a kept binary has an rpath into"] = by_rpath,
            ["an install which a kept binary loads relative to itself"] = by_loader}
end

local function listed(entries, folder)
    for _, entry in ipairs(entries) do
        if path.filename(entry.folder) == path.filename(folder) then
            return entry
        end
    end
end

function failures(arguments)
    local found = {}
    local function expect(condition, line)
        if not condition then
            table.insert(found, line)
        end
    end
    local store_retention = import("store_retention", {rootdir = arguments.modules, anonymous = true})

    local folder = fixtures.scratch()
    local repository = repository_in(folder)

    local store = path.join(folder, "store")
    local globaldir = path.join(store, "xmake-global", ".xmake")
    local packages = path.join(globaldir, "packages")
    os.mkdir(path.join(store, "xmake-global"))
    local envs = {XMAKE_GLOBALDIR = path.join(store, "xmake-global"), XMAKE_MAIN_REPO = fixtures.empty_repository(folder)}

    -- two checkouts, each with its own version of one package
    local gone, gone_ok, gone_log = checkout_of(folder, repository, "1.0", envs)
    local live, live_ok, live_log = checkout_of(folder, repository, "2.0", envs)
    expect(gone_ok, "the require of the first checkout failed: " .. gone_log)
    expect(live_ok, "the require of the second checkout failed: " .. live_log)
    local gone_name, live_name = installed_by(globaldir, gone), installed_by(globaldir, live)
    expect(gone_name and live_name and gone_name ~= live_name, "the two checkouts did not record two installs")
    if #found > 0 then
        return found
    end
    local gone_install, live_install = path.join(packages, gone_name), path.join(packages, live_name)
    os.rm(gone)

    -- installs which nothing recorded
    local needed = install_of(packages, "2")
    local linked = install_of(packages, "3")
    local pinned, pinned_name = install_of(packages, "1", {deps = {needed = {buildhash = string.rep("2", 32), version = "1"}}})
    os.ln(path.join(linked, "data"), path.join(pinned, "link"))
    io.writefile(path.join(store, "roots", "application.txt"), "# a snapshot\n" .. pinned_name .. "\n")
    local referenced = install_of(packages, "4", {references = {[live] = "261201"}})
    local current = install_of(packages, "5", {generation = "0000000a"})
    local superseded = install_of(packages, "5", {generation = "0000000b"})
    local alias = path.join(path.directory(current), string.rep("5", 32))
    os.ln(path.filename(current), alias)
    io.writefile(path.join(store, "roots", "other.txt"), "h/hand/1/" .. string.rep("5", 32) .. "\n")
    local opened = install_of(packages, "6")
    local forgotten = install_of(packages, "7")
    local failed = path.join(globaldir, "cache", "packages", "2612", "h", "hand", "1", string.rep("8", 32))
    io.writefile(path.join(failed, "build.log"), "failed\n")
    -- a recipe with a cache folder of its own has a hash where the version is
    local own = path.join(globaldir, "cache", "packages", "2612", "s", "swept", string.rep("9", 32), path.filename(live_name))
    io.writefile(path.join(own, "build.log"), "failed\n")
    local older = path.join(globaldir, "cache", "packages", "2611", "h", "hand", "1", "source", "data")
    io.writefile(older, "left before builds had folders of their own\n")
    local loaded = loading_installs(store, packages)
    local holder = process.openv("tail", {"-f", path.join(opened, "data")}, {stdout = path.join(folder, "holder.log")})
    os.sleep(500)

    local now = os.time()
    local dry = store_retention.sweep(store, {sizes = true})
    if dry.error then
        holder:kill()
        holder:wait()
        holder:close()
        return {dry.error}
    end
    local entry = listed(dry.waiting, gone_install)
    expect(entry and entry.why:find("gone", 1, true), "the report does not say that what used the install is gone")
    expect(entry and entry.kib and entry.kib > 0, "the report has no size of an unused install")
    expect(not os.isfile(path.join(globaldir, "unused.txt")), "a sweep which does not remove wrote to the store")

    local first = store_retention.sweep(store, {remove = true, now = now})
    expect(#first.removed == 0, "a sweep removed what it saw unused for the first time")
    expect(os.isdir(gone_install), "the first sweep removed the install of the checkout which is gone")

    local early = store_retention.sweep(store, {remove = true, now = now + 6 * DAY})
    expect(#early.removed == 0, "a sweep removed an install before its term was over")

    local due = store_retention.sweep(store, {remove = true, now = now + 8 * DAY})
    holder:kill()
    holder:wait()
    holder:close()
    expect(not os.isdir(gone_install), "the install of the checkout which is gone is still there after the term")
    expect(os.isfile(path.join(live_install, "include", "swept.h")), "the install of the live checkout was removed")
    for what, kept in pairs({["an install which roots/ names"] = pinned, ["a dependency of a kept install"] = needed,
                             ["an install which a kept one links to"] = linked, ["an install a checkout without a record refers to"] = referenced,
                             ["the generation which the plain name links to"] = current, ["an install with an open file"] = opened}) do
        expect(os.isdir(kept), what .. " was removed")
    end
    expect(os.islink(alias), "the link to a kept generation was removed")
    expect(not os.isdir(superseded), "a generation nothing links to or names is still there")
    expect(not os.isdir(forgotten), "an install nothing uses is still there after the term")
    expect(not os.isdir(failed), "the folder of a failed build nothing requires is still there after the term")
    expect(os.isdir(own), "the folder of a failed build a live checkout requires was removed from a cache folder of its own")
    expect(os.isfile(older), "the sweep removed what is not the folder of one build")
    expect(#due.removed == 4, "the sweep removed " .. #due.removed .. " things, not the four unused ones")
    for what, kept in pairs(loaded) do
        expect(os.isdir(kept), what .. " was removed")
    end

    -- a sweep limited to once a day
    local daily = {remove = true, every = DAY}
    local soon = store_retention.sweep(store, table.join(daily, {now = now + 8 * DAY + 60}))
    expect(soon.skipped, "a sweep ran again within the time it is limited to")
    local later = store_retention.sweep(store, table.join(daily, {now = now + 9 * DAY + 60}))
    expect(not later.skipped, "a sweep did not run once its time had passed")

    race(arguments, store_retention, expect)

    os.tryrm(folder)
    return found
end
