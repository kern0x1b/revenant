-- Two light suites run at the same time, each by its own orchestrator in its own run folder, and both must pass.
-- firmware_test and slice_lock_test failed this way when another run of the checkout was in progress: they shared
-- a scratch folder, a partial download and a file the other run removed. Each run's folder is made here, so the
-- two orchestrators do not share one, and each suite's result is read from its own log.
local process = import("core.base.process")

local SUITES = {"firmware_test", "slice_lock_test"}

-- The memo store: a write in progress by another run is a temporary file beside its entry. Pruning the
-- store after a write must not remove it, or that run's move into place fails. Here the other run's
-- temporary file is planted as the oldest entry of a folder that the prune trims, so the prune runs
-- against it on every attempt; no timing is involved.
local function memo_prune(arguments, found)
    local memo = import("@addon.revenant.memo", {anonymous = true})
    local folder = import("@addon.revenant.workspace", {anonymous = true}).fresh("memo-prune")
    local previous = os.getenv("REVENANT_STORE")
    os.setenv("REVENANT_STORE", path.join(folder, "store"))
    local directory = path.join(folder, "store", "suite-memo", "keys")
    os.mkdir(directory)
    local inflight = path.join(directory, "00-inflight.tmp.1")
    io.writefile(inflight, "a value another run is moving into place")
    for index = 1, 40 do
        io.writefile(path.join(directory, string.format("k%02d", index)), "an entry")
    end
    local failure
    try {
        function ()
            memo.cached_value("keys", "newkey", function () return "value" end)
        end,
        catch {
            function (raised)
                failure = tostring(raised)
            end
        }
    }
    os.setenv("REVENANT_STORE", previous or "")
    if failure then
        table.insert(found, "a memo write raised: " .. failure)
    elseif not os.isfile(inflight) then
        table.insert(found, "the memo prune removed the temporary file of a write in progress")
    end
end

-- Two runs of the arm64 alias test in one worktree each get a folder of their own. On main the test
-- used <repository>/.cache/scratch/backports-alias-metaclass for every run and cleared it at the start
-- (alias_metaclass_arm64_test.lua:49-50 at e2d826138), so the second run removed the first run's objects.
local function alias_folders(arguments, found)
    local root = path.absolute(path.join(arguments.modules, "..", ".."))
    local alias = import("alias_metaclass_arm64_test", {rootdir = path.join(root, "frameworks", "Backports", "tests"), anonymous = true})
    if not alias.scratch_folder then
        table.insert(found, "the alias test has no scratch_folder: on main every run used <repository>/.cache/scratch/backports-alias-metaclass and cleared it (alias_metaclass_arm64_test.lua:49-50 at e2d826138)")
        return
    end
    local first, second = alias.scratch_folder(), alias.scratch_folder()
    if first == second then
        table.insert(found, "two runs of the alias test share the folder " .. first)
    end
    os.tryrm(first)
    os.tryrm(second)
end

function failures(arguments)
    local found = {}
    memo_prune(arguments, found)
    alias_folders(arguments, found)
    local root = path.absolute(path.join(arguments.modules, "..", ".."))
    local light = path.join(root, "toolchain", "tests", "light_suites.lua")
    local folder = import("@addon.revenant.workspace", {anonymous = true}).fresh("concurrent-scratch")
    local children = {}
    for index, suite in ipairs(SUITES) do
        local log = path.join(folder, string.format("%d-%s.log", index, suite))
        local child = process.openv(os.programfile(), {"l", "-P", root, light, suite},
                                    {outpath = log, errpath = log, envs = {REVENANT_LIGHT_CHILD = ""}})
        table.insert(children, {process = child, log = log, suite = suite})
    end
    for _, child in ipairs(children) do
        local _, status = child.process:wait(-1)
        local text = io.readfile(child.log) or ""
        if status ~= 0 or not text:find("light suites: 1 passed", 1, true) then
            local tail = {}
            for line in text:gmatch("[^\n]+") do
                table.insert(tail, line)
            end
            local last = table.slice(tail, math.max(1, #tail - 15), #tail)
            table.insert(found, string.format("%s, run beside %s, did not pass (status %s):\n%s",
                                              child.suite, SUITES[1] == child.suite and SUITES[2] or SUITES[1],
                                              tostring(status), table.concat(last, "\n")))
        end
    end
    return found
end
