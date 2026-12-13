local memo = import("@addon.revenant.memo", {anonymous = true})

local NAMES = memo.names()

local function lists_folder()
    return memo.lists_folder()
end

local root = path.absolute(path.directory(os.scriptdir()))

local output = {}

function output.write(text)
    print("%s", text)
    io.flush()
end

local function say(format, ...)
    local values = {...}
    output.write(#values > 0 and string.format(format, ...) or format)
end

local function cache()
    return import("@addon.revenant.cache", {anonymous = true})
end

local function digest(text)
    return memo.digest(text)
end

local function git(folder, args)
    return memo.git(folder, args)
end

local GATE_LINES = 30
local GATE_EXCLUDES = {"/.git", "/.xmake", "/build", "/.cache", "/.cache-private", "/.cache-boot", "/.cache-*", "/.claude/worktrees"}

local function succeeded(command, opt)
    opt = opt or {}
    return os.execv(command[1], table.slice(command, 2), {try = true, curdir = opt.curdir or root, envs = opt.envs, stdout = opt.output, stderr = opt.output}) == 0
end

local function gate_folder()
    return path.join(root, "build", "backports-gate")
end

local function gate_tree(folder)
    return path.join(folder, "tree")
end

local function git_records(folder, args, what)
    return memo.git_records(folder, args, what)
end

local function split_records(text, what)
    return memo.split_records(text, what)
end

local function gate_ignored(folder)
    local lines = {}
    local what = "the list of what git ignores"
    for _, entry in ipairs(split_records(git_records(folder, {"ls-files", "--others", "--ignored", "--exclude-standard", "--directory", "-z"}, what), what)) do
        table.insert(lines, "/" .. entry:gsub("([%*%?%[\\])", "\\%1"))
    end
    return table.concat(lines, "\n") .. "\n"
end

local function gate_sync_arguments(tree, ignored)
    local args = {"-a", "--delete"}
    for _, pattern in ipairs(GATE_EXCLUDES) do
        table.insert(args, "--exclude=" .. pattern)
    end
    if ignored then
        table.insert(args, "--exclude-from=" .. ignored)
    end
    table.insert(args, root .. "/")
    table.insert(args, tree .. "/")
    return args
end

local function gate_commands(tree)
    return {
        {os.programfile(), "f", "-P", tree, "-p", "iphoneos", "-a", "armv7", "--component=Backports", "-y"},
        {os.programfile(), "build", "-P", tree, "-y"},
    }
end

local function failure_lines(text)
    local report = import("ci.log", {rootdir = os.scriptdir()}).report(text)
    local lines = {}
    for _, found in ipairs(report.modules) do
        table.insert(lines, "swiftc failed for " .. found.module)
        table.join2(lines, found.diagnostics)
    end
    for _, name in ipairs(report.failed) do
        table.insert(lines, "failed: " .. name)
    end
    table.join2(lines, report.errors)
    if #lines == 0 then
        local tail = {}
        for line in text:gmatch("[^\n]+") do
            table.insert(tail, line)
        end
        for index = math.max(1, #tail - GATE_LINES + 1), #tail do
            table.insert(lines, tail[index])
        end
    end
    return lines
end

local function explain_failure(logfile)
    local lines = failure_lines(io.readfile(logfile))
    for index = 1, math.min(#lines, GATE_LINES) do
        say("%s", lines[index])
    end
    if #lines > GATE_LINES then
        say("... %d more", #lines - GATE_LINES)
    end
    say("the Backports build failed; the whole log is %s", logfile)
end

local function backports_build()
    local folder = gate_folder()
    local tree = gate_tree(folder)
    local logfile = path.join(folder, "prepush.log")
    os.mkdir(folder)
    local output = io.open(logfile, "w")
    local ignored = path.join(folder, "ignored.txt")
    io.writefile(ignored, gate_ignored(root))
    os.mkdir(tree)
    local ok = os.execv("rsync", gate_sync_arguments(tree, ignored), {try = true, stdout = output, stderr = output}) == 0
    if ok then
        for _, command in ipairs(gate_commands(tree)) do
            if not succeeded(command, {curdir = tree, output = output}) then
                ok = false
                break
            end
        end
    end
    output:close()
    if not ok then
        explain_failure(logfile)
    end
    return ok
end

local function in_own_temporary(name, run)
    local folder = import("@addon.revenant.workspace", {anonymous = true}).fresh(name)
    local result, failure
    try {
        function ()
            result = run({XMAKE_TMPDIR = folder, TMPDIR = folder})
        end,
        catch {
            function (raised)
                failure = tostring(raised)
            end
        },
        finally {
            function ()
                os.tryrm(folder)
            end
        }
    }
    if failure then
        raise("%s", failure)
    end
    return result
end

local function lua(script, ...)
    local command = table.join({os.programfile(), "l", "-P", root, path.join(root, script)}, {...})
    return in_own_temporary("step-tmp", function (envs)
        return succeeded(command, {envs = envs})
    end)
end

local function backports_exports()
    local built = path.join(gate_tree(gate_folder()), "build", "iphoneos", "armv7", "release")
    return lua("frameworks/Backports/tests/export_baseline_test.lua", "check", built)
end

local function backports_device_imports()
    local built = path.join(gate_tree(gate_folder()), "build", "iphoneos", "armv7", "release")
    return lua("frameworks/Backports/tests/device_imports_test.lua", built)
end

local function backports_init_order()
    local built = path.join(gate_tree(gate_folder()), "build", "iphoneos", "armv7", "release")
    return lua("frameworks/Backports/tests/init_order_test.lua", "check", built)
end

local function backports_device_globals()
    local tree = gate_tree(gate_folder())
    return in_own_temporary("step-tmp", function (envs)
        return succeeded({os.programfile(), "l", "-P", tree, path.join(tree, "frameworks", "Backports", "tests", "device_globals_test.lua")}, {envs = envs})
    end)
end

local MEMO_VERSION = "prepush memo 4"
local MEMO_KEEP = 40
local TOOLS = {"toolchain/modules/", "toolchain/addon.lua", "xmake.lua"}
local GRAPH = {"xmake.lua", "xmakew", ".gitattributes", ".gitignore", "toolchain/**", "frameworks/**",
               "packages/**", "addons/**", "emulator/**", "recompiler/**", "neon/**", "tools/**"}
local ALWAYS = {"tools/prepush.lua"}
local AMBIENT_SKIPS = {REVENANT_CACHE = true}

local function call(script, ...)
    local arguments = table.pack(...)
    local ok = true
    try {
        function ()
            import(path.basename(script), {rootdir = path.join(root, path.directory(script)), anonymous = true}).main(table.unpack(arguments, 1, arguments.n))
        end,
        catch {
            function (errors)
                say("%s", tostring(errors))
                ok = false
            end
        }
    }
    return ok
end

local function digests_stable(runner)
    if not runner("toolchain/tools/recipe_digests.lua") then
        return false
    end
    local stable = true
    for line in git(root, {"status", "--porcelain", "--untracked-files=no", "--", "packages"}):gmatch("[^\n]+") do
        if line:find("/port/digest.lua$") then
            say("regenerated digest differs from the committed one: %s", line:sub(4))
            stable = false
        end
    end
    return stable
end

local function digest_reads()
    local reads = {"toolchain/tools/recipe_digests.lua", "packages/*/*/port/digest.lua"}
    table.join2(reads, TOOLS)
    for _, recipe in ipairs(import("@addon.revenant.digest", {anonymous = true}).recipes()) do
        table.join2(reads, recipe.inputs)
    end
    return reads
end

local function analysis_cache()
    return import("@addon.revenant.analysis_cache", {anonymous = true})
end

local function backports_sdk()
    return import("sdk", {rootdir = path.join(root, "frameworks", "Backports", "tools"), anonymous = true})
end

local function installed_facts()
    return memo.installed_facts(function (text) say("prepush: %s", text) end)
end
local function restore_analysis()
    local analysis = analysis_cache()
    try {
        function ()
            for _, line in ipairs(analysis.lines_of("restored", analysis.restore(analysis.folders(backports_sdk())), "from the store")) do
                say("prepush: %s", line)
            end
        end,
        catch {
            function (errors)
                say("prepush: the shared analysis cache could not be restored (%s); the checks compute what they need", (tostring(errors):gsub("\n.*", "")))
            end
        }
    }
end

local function publish_analysis()
    local analysis = analysis_cache()
    try {
        function ()
            for _, line in ipairs(analysis.lines_of("published", analysis.publish(analysis.folders(backports_sdk())), "to the store")) do
                say("prepush: %s", line)
            end
        end,
        catch {
            function (errors)
                say("prepush: the analysis could not be published to the shared store (%s); the next checkout computes it again", (tostring(errors):gsub("\n.*", "")))
            end
        }
    }
end

local function dyld_caches()
    return import("@addon.revenant.apple.dyld_caches", {anonymous = true})
end

local device_text

local function device_facts()
    if not device_text then
        device_text = table.concat({installed_facts(), dyld_caches().identity()}, "\n--\n")
    end
    return device_text
end

local function provide_device_caches()
    local cloned, skipped = dyld_caches().provision()
    for _, entry in ipairs(cloned) do
        say("prepush: cloned the iOS %s device cache from %s (copy on write)", entry.release, entry.from)
    end
    for _, release in ipairs(table.orderkeys(skipped)) do
        say("prepush: %s holds no cache, so iOS %s was not cloned over it", skipped[release], release)
    end
end

local function selected(files, step)
    return memo.selected(files, step, ALWAYS)
end

local function inputs(folder, reader, hasher)
    return memo.inputs(folder, reader, hasher)
end

local function key_of(input, step)
    return memo.key_of(input, step, MEMO_VERSION, ALWAYS, AMBIENT_SKIPS)
end

local function recalled(store, step, key)
    return memo.recalled(store, step.name, key)
end

local function remembered(store, step, key, record)
    return memo.remembered(store, step.name, key, record, MEMO_KEEP)
end
local function age_of(at)
    local seconds = math.max(0, os.time() - (tonumber(at) or os.time()))
    if seconds < 90 then
        return string.format("%.0f s ago", seconds)
    elseif seconds < 5400 then
        return string.format("%.0f min ago", seconds // 60)
    end
    return string.format("%.1f h ago", seconds / 3600)
end

local function provenance(record)
    return string.format("ran %s s in %s at %s, %s", record.seconds, record.worktree, (record.head or ""):sub(1, 9), age_of(record.at))
end

local function batch(steps, keep_going)
    local results = {}
    for _, step in ipairs(steps) do
        local started = os.time()
        say("start %s", step.name)
        local ok = step.inline()
        say("%s %s %ds", ok and "ok" or "FAIL", step.name, os.time() - started)
        table.insert(results, {name = step.name, ok = ok, seconds = os.time() - started})
        if not ok and not keep_going then
            break
        end
    end
    return results
end

local function run_steps(steps, opt)
    local failed = {}
    local keys, hits, misses = {}, {}, {}
    local keyed = os.time()
    if opt.key then
        say("prepush: computing the keys of %d checks", #steps)
    end
    for _, step in ipairs(steps) do
        keys[step.name] = opt.key and opt.key(step) or nil
        local record = keys[step.name] and not opt.fresh and recalled(opt.store, step, keys[step.name])
        if record then
            hits[step.name] = record
        else
            table.insert(misses, step)
        end
    end
    if opt.key then
        say("prepush: keys done in %ds, %d of %d checks have a remembered verdict%s", os.time() - keyed, #steps - #misses, #steps, opt.fresh and " (not used, --fresh)" or "")
    end
    local record_of = function (step, seconds)
        if keys[step.name] then
            remembered(opt.store, step, keys[step.name], {seconds = seconds, worktree = opt.worktree or "", head = opt.head or "", at = os.time()})
        end
    end
    local grouped = {}
    for _, step in ipairs(misses) do
        if step.inline then
            table.insert(grouped, step)
        end
    end
    local verdicts = {}
    local stopped = false
    local heavy_started = false
    local function stop_at(name)
        stopped = not opt.keep_going
        if stopped then
            say("prepush: %s failed; the run stops here%s", name, heavy_started and "" or ", and no heavy check was started")
        end
    end
    for _, step in ipairs(steps) do
        local hit = hits[step.name]
        if stopped then
            break
        elseif hit then
            say("ok %s memo (%s)", step.name, provenance(hit))
        elseif step.inline then
            if not verdicts[step.name] then
                local produced = (opt.batch or batch)(grouped, opt.keep_going)
                for _, result in ipairs(produced) do
                    verdicts[result.name] = result
                end
            end
            local result = verdicts[step.name]
            if result and result.ok then
                record_of(step, result.seconds)
            else
                if not result then
                    say("FAIL %s: the process that runs the checks left no verdict for it", step.name)
                end
                table.insert(failed, step.name)
                stop_at(step.name)
            end
        else
            if step.heavy and not heavy_started then
                heavy_started = true
                if #failed == 0 then
                    say("prepush: the light checks are green; starting the heavy ones")
                else
                    say("prepush: starting the heavy checks although %s failed (--keep-going)", table.concat(failed, ", "))
                end
                if opt.before_heavy then
                    opt.before_heavy()
                end
            end
            local started = os.time()
            say("start %s", step.name)
            local ok = step.run()
            local seconds = os.time() - started
            if ok then
                record_of(step, seconds)
            end
            say("%s %s %ds", ok and "ok" or "FAIL", step.name, seconds)
            if not ok then
                table.insert(failed, step.name)
                stop_at(step.name)
            end
        end
    end
    if heavy_started and opt.after_heavy then
        opt.after_heavy()
    end
    return failed
end

local STEPS = {
    {name = "credentials", reads = {"agent-skills/tests/"}, inline = function () return call("agent-skills/tests/credentials.lua", "test") end},
    {name = "copied_text", reads = {"agent-skills/tests/"}, inline = function () return call("agent-skills/tests/copied_text.lua", "test") end},
    {name = "recipe digests", reads = digest_reads, facts = installed_facts, inline = function () return digests_stable(call) end},
    {name = "backports arm64 subclass link", heavy = true, reads = {"frameworks/Backports/src/", "frameworks/Backports/tests/alias_metaclass_arm64_test.lua", "packages/l/ld64/"},
     facts = installed_facts, run = function () return lua("frameworks/Backports/tests/alias_metaclass_arm64_test.lua") end},
    {name = "backports build", reads = GRAPH, heavy = true, facts = device_facts, run = backports_build},
    {name = "backports exports", reads = GRAPH, heavy = true, facts = device_facts, run = backports_exports},
    {name = "backports device imports", reads = GRAPH, heavy = true, facts = device_facts, run = backports_device_imports},
    {name = "backports init order", reads = GRAPH, heavy = true, facts = device_facts, run = backports_init_order},
    {name = "backports device globals", reads = GRAPH, heavy = true, facts = device_facts, run = backports_device_globals},
}

local function parse_arguments(arguments)
    local parsed = {keep_going = false, list = false, only = nil, fresh = false, inline = nil, results = nil}
    local function names(argument, value)
        assert(value, argument .. " needs a comma-separated list of check names; --list prints them")
        local found = {}
        for name in value:gmatch("[^,]+") do
            table.insert(found, name)
        end
        return found
    end
    local index = 1
    while index <= #arguments do
        local argument = arguments[index]
        if argument == "--keep-going" then
            parsed.keep_going = true
        elseif argument == "--list" then
            parsed.list = true
        elseif argument == "--fresh" then
            parsed.fresh = true
        elseif argument == "--only" then
            index = index + 1
            parsed.only = names(argument, arguments[index])
        elseif argument == "--inline" then
            index = index + 1
            parsed.inline = names(argument, arguments[index])
        elseif argument == "--results" then
            index = index + 1
            parsed.results = arguments[index]
            assert(parsed.results, "--results needs the file the verdicts are written to")
        else
            raise("unknown argument %s; the arguments are test, --list, --only <check,...>, --keep-going and --fresh", argument)
        end
        index = index + 1
    end
    return parsed
end

local function select_steps(steps, only)
    if not only then
        return steps
    end
    local wanted = {}
    for _, name in ipairs(only) do
        wanted[name] = true
    end
    local selected = {}
    for _, step in ipairs(steps) do
        if wanted[step.name] then
            table.insert(selected, step)
            wanted[step.name] = nil
        end
    end
    local unknown = table.keys(wanted)
    table.sort(unknown)
    assert(#unknown == 0, "no such check: " .. table.concat(unknown, ", ") .. "; --list prints the names")
    return selected
end

local function spawned_batch(steps, keep_going)
    local names = {}
    for _, step in ipairs(steps) do
        table.insert(names, step.name)
    end
    local results = path.join(lists_folder(), "verdicts-" .. NAMES.next())
    local command = {os.programfile(), "l", "-P", root, path.join(root, "tools", "prepush.lua"), "--inline", table.concat(names, ","), "--results", results}
    if keep_going then
        table.insert(command, "--keep-going")
    end
    succeeded(command)
    local verdicts = {}
    if os.isfile(results) then
        for line in io.readfile(results):gmatch("[^\n]+") do
            local name, status, seconds = line:match("^(.-)\t(%a+)\t(%d+)$")
            if name then
                table.insert(verdicts, {name = name, ok = status == "ok", seconds = tonumber(seconds)})
            end
        end
        os.tryrm(results)
    end
    return verdicts
end

function main(command, ...)
    local arguments = command and table.join({command}, {...}) or {}
    local parsed = parse_arguments(arguments)
    if parsed.list then
        for _, step in ipairs(STEPS) do
            print("%s%s", step.name, step.heavy and " (heavy)" or "")
        end
        return
    end
    if not parsed.inline then
        provide_device_caches()
    end
    if parsed.inline then
        local results = batch(select_steps(STEPS, parsed.inline), parsed.keep_going)
        local lines, failed = {}, {}
        for _, result in ipairs(results) do
            table.insert(lines, string.format("%s\t%s\t%d", result.name, result.ok and "ok" or "FAIL", result.seconds))
            if not result.ok then
                table.insert(failed, result.name)
            end
        end
        if parsed.results then
            io.writefile(parsed.results, table.concat(lines, "\n") .. "\n")
        end
        if #failed > 0 then
            raise("%d of %d checks failed: %s", #failed, #results, table.concat(failed, ", "))
        end
        return
    end
    local steps = select_steps(STEPS, parsed.only)
    say("prepush: reading the state of the tree")
    local read_at = os.time()
    local input = inputs(root)
    local tracked_count = 0
    for _ in pairs(input.files) do
        tracked_count = tracked_count + 1
    end
    say("prepush: %d files, %d of them uncommitted or untracked (%ds)", tracked_count, input.dirty, os.time() - read_at)
    local failed = run_steps(steps, {
        keep_going = parsed.keep_going,
        fresh = parsed.fresh,
        store = path.join(cache().store(), "memo"),
        worktree = path.filename(root),
        head = git(root, {"rev-parse", "HEAD"}):trim(),
        key = function (step) return key_of(input, step) end,
        batch = spawned_batch,
        before_heavy = restore_analysis,
        after_heavy = publish_analysis,
    })
    if #failed > 0 then
        raise("%d of %d checks failed: %s", #failed, #steps, table.concat(failed, ", "))
    end
    if parsed.only then
        say("prepush: %d of %d checks passed (--only); a push needs all of them", #steps, #STEPS)
    else
        say("prepush: %d checks passed", #steps)
    end
end
