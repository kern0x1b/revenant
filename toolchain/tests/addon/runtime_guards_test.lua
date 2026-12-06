-- apple.runtime_guards.compare judges a strong import of a recorded symbol by the system of the
-- deployment: a symbol that system exports may be imported strongly, and any other is refused. The
-- system of the minimum is a small set of names here, so the rule is checked without a firmware.

local LIBRARY = "libswiftFoundation.dylib"
-- _NSDataDeallocatorFree is recorded in the guard table and was exported from iOS 7; _NSURLCanonicalPathKey
-- is recorded too and is iOS 10's.
local OLD = "_NSDataDeallocatorFree"
local NEW = "_NSURLCanonicalPathKey"

local function compare(guards, minimum, minimum_exports)
    local imports = {[LIBRARY] = {[OLD] = false, [NEW] = false}}
    return guards.compare({[LIBRARY] = {OLD, NEW}}, {
        imports = imports, exported = {}, minimum = minimum, minimum_exports = minimum_exports})
end

local function mentioning(problems, symbol)
    local found = {}
    for _, problem in ipairs(problems) do
        if problem:find(symbol, 1, true) then
            table.insert(found, problem)
        end
    end
    return found
end

function failures(opt)
    local found = {}
    local guards = import("apple.runtime_guards", {rootdir = opt.modules, anonymous = true})
    local system = {[OLD] = true}
    local function exports_at_eight(symbol)
        return system[symbol] == true
    end

    -- 6.0: no system data is given, so both strong imports are refused, as before the system was consulted.
    local at_six = compare(guards, "6.0", nil)
    if #mentioning(at_six, OLD) ~= 1 or #mentioning(at_six, NEW) ~= 1 then
        table.insert(found, "at 6.0 each strong import must be refused once without a system that exports it: " .. table.concat(at_six, "; "))
    end

    -- 8.0: the system exports the old symbol, so it may be imported strongly; the newer one stays refused.
    local at_eight = compare(guards, "8.0", exports_at_eight)
    if #mentioning(at_eight, OLD) ~= 0 then
        table.insert(found, "at 8.0 a strong import of " .. OLD .. ", which the system of 8.0 exports, must be accepted: " ..
            table.concat(mentioning(at_eight, OLD), "; "))
    end
    if #mentioning(at_eight, NEW) ~= 1 then
        table.insert(found, "at 8.0 a strong import of " .. NEW .. ", which the system of 8.0 does not export, must be refused once: " ..
            table.concat(mentioning(at_eight, NEW), "; "))
    end
    return found
end
