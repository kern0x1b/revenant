import("fixtures")

-- fails is built by a build tool which exits non-zero; needsfail waits for it in the install queue
local FAILS = [[
package("fails")
    set_kind("library")
    on_install(function (package)
        io.writefile("Makefile", "all:\n\tfalse\n")
        os.vrunv("make", {})
    end)
]]

local NEEDS_FAILS = [[
package("needsfail")
    set_kind("library")
    add_deps("fails")
    on_install(function (package)
        io.writefile(path.join(package:installdir(), "ok.txt"), "ok\n")
    end)
]]

local TIMEOUT = 60000
local SECONDS = 30000

function failures()
    local found = {}
    local function expect(condition, line)
        if not condition then
            table.insert(found, line)
        end
    end

    local folder = fixtures.scratch()
    local repository = path.join(folder, "repo")
    io.writefile(path.join(repository, "packages", "f", "fails", "xmake.lua"), FAILS)
    io.writefile(path.join(repository, "packages", "n", "needsfail", "xmake.lua"), NEEDS_FAILS)
    local project = path.join(folder, "project")
    os.mkdir(project)
    io.writefile(path.join(project, "xmake.lua"), table.concat({
        "add_repositories(\"fake " .. repository .. "\")",
        "add_requires(\"fake@needsfail\")",
        "target(\"nop\")",
        "    set_kind(\"phony\")",
        "    add_packages(\"needsfail\")",
        ""
    }, "\n"))
    local store = path.join(folder, "store")
    os.mkdir(store)
    local envs = {XMAKE_GLOBALDIR = store, XMAKE_MAIN_REPO = fixtures.empty_repository(folder)}

    local log = path.join(folder, "require.log")
    local started = os.mclock()
    local status, errors = os.execv(os.programfile(), {"require", "-y", "-P", project},
                                    {envs = table.join(os.getenvs(), envs), curdir = project, stdout = log, stderr = log,
                                     try = true, timeout = TIMEOUT})
    local elapsed = os.mclock() - started
    local output = io.readfile(log) or ""

    expect(errors ~= "wait process timeout",
           "the command was still running after " .. TIMEOUT // 1000 .. " seconds, waiting for the failed install: " .. output)
    expect(status and status ~= 0, "the command exited 0 after a package install failed: " .. output)
    expect(elapsed < SECONDS, "the command took " .. elapsed // 1000 .. " seconds to end after a package install failed")
    expect(output:find("install.txt", 1, true), "the command does not name the log of the failed install: " .. output)

    os.tryrm(folder)
    return found
end
