local PROBE_TEXT = {"libplist", "-fuse-ld", "generic.swift:", "libfoo.a", "AR-NOTFOUND"}

local function clean(line)
    local text = line:gsub("\27%[[%d;?]*%a", ""):gsub("\r", "")
    text = text:gsub("^%d+%-%d+%-%d+T%d+:%d+:%d+%.%d+Z ", "")
    return (text:gsub("^%d%d:%d%d:%d%d ", ""))
end

function probe(line)
    if line:find("build/.gens/", 1, true) and line:find("/probes/", 1, true) then
        return true
    end
    for _, text in ipairs(PROBE_TEXT) do
        if line:find(text, 1, true) then
            return true
        end
    end
    return line:find("^curl: %(%d+%) .*error: 404") ~= nil
end

function primary(line)
    if line:find("|", 1, true) or line:find("swiftc failed for", 1, true) then
        return nil
    end
    if line:find("^error: ") or line:find(" error: ", 1, true) then
        return line
    end
    return nil
end

local function add(list, seen, value)
    if not seen[value] then
        seen[value] = true
        table.insert(list, value)
    end
end

function report(text)
    local result = {failed = {}, errors = {}, modules = {}}
    local seen = {failed = {}, errors = {}}
    local pending = {}
    local attributed = {}
    local previous = false
    for line in text:gmatch("[^\n]+") do
        line = clean(line)
        local module = line:match("swiftc failed for (%S+) with: ")
        local probing = probe(line)
        local failed = line:match("^%[%s*%d+%%%]: (%S+) .* failed %d")
        if module then
            local diagnostics = {}
            for i = 1, math.min(3, #pending) do
                diagnostics[i] = pending[i]
                attributed[pending[i]] = true
            end
            table.insert(result.modules, {module = module, diagnostics = diagnostics})
            pending = {}
        elseif failed then
            add(result.failed, seen.failed, failed)
        elseif line:find("^errors: ") then
            add(result.errors, seen.errors, line)
        elseif not probing and not (previous and line:find("linker command failed", 1, true)) then
            local message = primary(line)
            if message then
                add(result.errors, seen.errors, message)
                if message:match("^%S+:%d+:%d+: error: ") then
                    table.insert(pending, message)
                end
            end
        end
        previous = probing
    end
    local errors = {}
    for _, message in ipairs(result.errors) do
        if not attributed[message] then
            table.insert(errors, message)
        end
    end
    result.errors = errors
    return result
end

local function test_suite()
    local count = 0
    local function check(name, got, want)
        count = count + 1
        assert(got == want, string.format("test %s: got %s, want %s", name, tostring(got), tostring(want)))
    end
    local function read(name)
        return io.readfile(path.join(os.scriptdir(), "data", name))
    end
    local function contains(list, value)
        for _, item in ipairs(list) do
            if item:find(value, 1, true) then
                return true
            end
        end
        return false
    end

    local swift = report(read("swift.log"))
    check("the swiftc module is named", swift.modules[1] and swift.modules[1].module, "swiftSpatial")
    check("its first real diagnostic is kept", swift.modules[1] and swift.modules[1].diagnostics[1]:find("invalid redeclaration", 1, true) ~= nil, true)
    check("the module's diagnostic is listed under the module only", contains(swift.errors, "invalid redeclaration"), false)
    check("the AppIntents probe errors are dropped", contains(swift.errors, "/probes/"), false)

    local runtime = report(read("runtime.log"))
    check("the libplist probe is dropped", contains(runtime.errors, "libplist"), false)
    check("the linker failure of the libplist probe is dropped", contains(runtime.errors, "linker command failed"), false)
    check("the curl 404 probe is dropped", contains(runtime.errors, "404"), false)
    check("the generic.swift probe is dropped", contains(runtime.errors, "generic.swift"), false)
    check("the probe names no module", #runtime.modules, 0)

    local checks = report(read("checks.log"))
    check("the failed test is named", checks.failed[1], "repository/comments_check")
    check("the comment finding is kept", contains(checks.errors, "error: 1 files carry comments"), true)
    check("the stale lowered members are kept", contains(checks.errors, "lowered-members.txt no longer matches"), true)
    check("the negative run that exited 0 is kept", contains(checks.errors, "exited 0, but a negative case must fail"), true)

    print("ci log: %d tests passed", count)
end

function main(...)
    local args = {...}
    if args[1] ~= "test" or #args ~= 1 then
        raise("usage: ./xmakew l -P . tools/ci/log.lua test")
    end
    test_suite()
end
