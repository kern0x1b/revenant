local function value_after(argv, key)
    for index, item in ipairs(argv) do
        if item == key then
            return argv[index + 1]
        end
    end
end

function failures(opt)
    local found = {}
    local swift = import("apple.swift", {rootdir = opt.modules, anonymous = true})
    local declared = swift.runtime_flags({
        architecture = "armv7", deployment = "6.0", availability = "26.0", sdk = "/unused", resources = "/unused", module = "Client"})
    if value_after(declared, "-target") ~= "armv7-apple-ios6.0" then
        table.insert(found, "the app's target is not armv7-apple-ios6.0: " .. tostring(value_after(declared, "-target")))
    end
    if value_after(declared, "-availability-target-version") ~= "26.0" then
        table.insert(found, "swiftc is not given -availability-target-version 26.0: " .. tostring(value_after(declared, "-availability-target-version")))
    end
    local undeclared = swift.runtime_flags({
        architecture = "armv7", deployment = "6.0", sdk = "/unused", resources = "/unused", module = "Client"})
    if value_after(undeclared, "-availability-target-version") then
        table.insert(found, "swiftc is given an availability version with no apple_minimum declared")
    end
    return found
end
