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
    local app = swift.runtime_flags({
        architecture = "armv7", deployment = "6.0", availability = "26.2", sdk = "/unused", resources = "/unused", module = "Client"})
    if value_after(app, "-target") ~= "armv7-apple-ios6.0" then
        table.insert(found, "an app declaring iOS 6.0 is not compiled for armv7-apple-ios6.0: " .. tostring(value_after(app, "-target")))
    end
    if value_after(app, "-availability-target-version") ~= "26.2" then
        table.insert(found, "swiftc is not given the revenant version 26.2 as its availability version: " .. tostring(value_after(app, "-availability-target-version")))
    end
    local unset = swift.runtime_flags({
        architecture = "armv7", deployment = "6.0", sdk = "/unused", resources = "/unused", module = "Client"})
    if value_after(unset, "-availability-target-version") then
        table.insert(found, "swiftc is given an availability version when the toolchain sets none")
    end
    local embedded = swift.compile_flags({
        architecture = "armv7", deployment = "6.0", availability = "26.2", sdk = "/unused", modules = "/unused", module = "Client"})
    if value_after(embedded, "-target") ~= "armv7-apple-ios6.0" or value_after(embedded, "-availability-target-version") ~= "26.2" then
        table.insert(found, "the embedded Swift compile does not carry availability 26.2 at the deployment target 6.0")
    end
    return found
end
