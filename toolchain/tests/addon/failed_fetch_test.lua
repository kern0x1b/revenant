import("fixtures")

-- G2: a fetch that fails ends the process that made it, and the kernel releases the package lock with the process.
-- xmake 3.1.3 as shipped has no try/finally around the fetch (the patch that added one is gone), so this is the
-- property that makes the patch unnecessary: after the failure, no lock file of the store is held.

local RECIPE = [[
package("fakefail")
    set_kind("library")
    set_description("a fetch that fails, for the failed-fetch test")
    add_urls("file://%s")
    add_versions("1.0", "0000000000000000000000000000000000000000000000000000000000000000")
    on_install(function (package) end)
]]

function failures(arguments)
    local found = {}
    local folder = fixtures.scratch()
    local repo = path.join(folder, "repo")
    local recipedir = path.join(repo, "packages", "f", "fakefail")
    os.mkdir(recipedir)
    io.writefile(path.join(recipedir, "xmake.lua"), string.format(RECIPE, path.join(folder, "missing", "fakefail-1.0.tar.gz")))
    local project = path.join(folder, "project")
    os.mkdir(project)
    io.writefile(path.join(project, "xmake.lua"), string.format('add_repositories("expo %s")\nadd_requires("fakefail 1.0")\ntarget("t")\n    set_kind("phony")\n    add_packages("fakefail")\n', repo))
    local global = path.join(folder, "global")
    local environment = {XMAKE_GLOBALDIR = global}

    local status = os.execv(os.programfile(), {"f", "-y", "-P", project}, {curdir = project, envs = environment, try = true})
    if status == 0 then
        table.insert(found, "a fetch of a file that does not exist configures")
    end

    local locks = os.files(path.join(global, ".xmake", "**.lock"))
    if #locks == 0 then
        table.insert(found, "the failed fetch made no lock file, so the check has nothing to read")
    end
    for _, lock in ipairs(locks) do
        if os.execv("lockf", {"-k", "-t", "0", lock, "true"}, {try = true}) ~= 0 then
            table.insert(found, "a lock is still held after the failed fetch: " .. lock)
        end
    end

    -- a second process on the same package fails at once, rather than waiting for the first
    local again = os.execv(os.programfile(), {"f", "-y", "-P", project}, {curdir = project, envs = environment, try = true})
    if again == 0 then
        table.insert(found, "the second configure of the same failing package configures")
    end
    os.tryrm(folder)
    return found
end
