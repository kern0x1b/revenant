local USAGE = [==[usage: xmake l frameworks/SwiftUI/tests/abi/check.lua <swiftc> <triple> <sdk> <provider.a|.dylib|.tbd>...
  Compiles probe.swift and styling.swift against the SDK's SwiftUI interface for the triple, lists the undefined SwiftUI, Observation,
  Foundation, os and Swift stdlib symbols it needs, and fails naming every one that no provider exports.]==]

local workspace = import("revenant.workspace", {anonymous = true})

local OWNED = {"SwiftUI", "Observation", "Foundation", "os", "Swift", "_Concurrency", "Synchronization", "_StringProcessing"}

local function owner(symbol)
    local body = symbol:match("^_%$[sS](.*)$")
    if not body then
        return nil
    end
    for start, digits in body:gmatch("()(%d+)") do
        local identifier = body:sub(start + #digits, start + #digits + tonumber(digits) - 1)
        for _, module in ipairs(OWNED) do
            if identifier == module then
                return module
            end
        end
    end
    if body:match("^S[%a]") and not body:match("^So") then
        return "Swift"
    end
    return nil
end

local function names(output)
    local found = {}
    for line in output:gmatch("[^\r\n]+") do
        local name = line:match("^%s*(%S+)%s*$")
        if name then
            found[name] = true
        end
    end
    return found
end

local function exports(provider)
    local listed = {}
    if provider:endswith(".tbd") then
        for name in io.readfile(provider):gmatch("[%w_%$%.]+") do
            if name:sub(1, 1) == "_" then
                listed[name] = true
            end
        end
    else
        listed = names(os.iorunv("xcrun", {"nm", "-gjU", provider}))
    end
    return listed
end

function check(swiftc, triple, sdk, providers, output)
    local here = os.scriptdir()
    os.mkdir(output)
    local needed = {}
    for _, probe in ipairs({"probe.swift", "styling.swift"}) do
        local object = path.join(output, path.basename(probe) .. ".o")
        os.vrunv(swiftc, {"-target", triple, "-sdk", sdk, "-parse-as-library", "-emit-object", "-module-name", "ABIProbe",
                          path.join(here, probe), "-o", object})
        for name in pairs(names(os.iorunv("xcrun", {"nm", "-u", object}))) do
            needed[name] = true
        end
    end
    local provided = {}
    for _, provider in ipairs(providers) do
        for name in pairs(exports(provider)) do
            provided[name] = true
        end
    end

    local missing, counts, total = {}, {}, 0
    for name in pairs(needed) do
        local module = owner(name)
        if module then
            total = total + 1
            counts[module] = (counts[module] or 0) + 1
            if not provided[name] then
                missing[#missing + 1] = {module = module, name = name}
            end
        end
    end
    table.sort(missing, function (a, b)
        if a.module ~= b.module then
            return a.module < b.module
        end
        return a.name < b.name
    end)
    return {total = total, counts = counts, missing = missing}
end

function main(swiftc, triple, sdk, ...)
    local providers = {...}
    if not swiftc or not triple or not sdk or #providers == 0 then
        raise(USAGE)
    end
    local output = workspace.run("swiftui", "abi", (triple:gsub("[^%w%.%-]", "_")))
    local result = check(swiftc, triple, sdk, providers, output)
    for _, module in ipairs(OWNED) do
        if result.counts[module] then
            print(string.format("%-18s %5d needed", module, result.counts[module]))
        end
    end
    print(string.format("total owned symbols: %d, missing: %d", result.total, #result.missing))
    for _, entry in ipairs(result.missing) do
        print(string.format("  missing %-14s %s", entry.module, entry.name))
    end
    if #result.missing > 0 then
        raise("abi: %d symbols the probe needs are not exported by the providers", #result.missing)
    end
end
