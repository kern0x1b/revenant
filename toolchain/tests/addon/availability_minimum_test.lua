local function value_after(argv, key)
    for index, item in ipairs(argv) do
        if item == key then
            return argv[index + 1]
        end
    end
end

function failures(opt)
    local found = {}
    local policy = import("apple.architectures", {rootdir = opt.modules, anonymous = true})
    local swift = import("apple.swift", {rootdir = opt.modules, anonymous = true})
    import("apple.bundle", {rootdir = opt.modules, anonymous = true})
    import("apple.merge", {rootdir = opt.modules, anonymous = true})
    import("apple.platform", {rootdir = opt.modules, anonymous = true})
    import("packaging", {rootdir = opt.modules, anonymous = true})
    local release = "26.2"
    local minimum = "17.0"

    local built, skipped = policy.architectures_of({"arm64", "armv7"}, minimum, release)
    if table.concat(built, ",") ~= "arm64,armv7" or #skipped ~= 0 then
        table.insert(found, "an app at iOS 17.0 is built for both slices: " .. table.concat(built, ",") .. " skipped " .. table.concat(skipped, ","))
    end
    if policy.slice_deployment("armv7", minimum) ~= "6.0" or policy.slice_deployment("arm64", minimum) ~= minimum then
        table.insert(found, "the armv7 slice is not the iOS 6.0 loader format, or the arm64 slice is not at the minimum")
    end
    local armv7 = swift.runtime_flags({architecture = "armv7", deployment = policy.slice_deployment("armv7", minimum), availability = minimum,
                                       sdk = "/unused", resources = "/unused", module = "Client"})
    if value_after(armv7, "-target") ~= "armv7-apple-ios6.0" or value_after(armv7, "-availability-target-version") ~= minimum then
        table.insert(found, "the armv7 slice of an app at iOS 17.0 is not armv7-apple-ios6.0 with availability 17.0")
    end
    local arm64 = swift.runtime_flags({architecture = "arm64", deployment = policy.slice_deployment("arm64", minimum), availability = minimum,
                                       sdk = "/unused", resources = "/unused", module = "Client"})
    if value_after(arm64, "-target") ~= "arm64-apple-ios17.0" or value_after(arm64, "-availability-target-version") ~= minimum then
        table.insert(found, "the arm64 slice of an app at iOS 17.0 is not arm64-apple-ios17.0 with availability 17.0")
    end

    built, skipped = policy.architectures_of({"arm64", "armv7"}, "27.0", release)
    if table.concat(built, ",") ~= "arm64" or table.concat(skipped, ",") ~= "armv7" then
        table.insert(found, "an app at iOS 27 is built for arm64 only, the armv7 slice skipped: built " .. table.concat(built, ",") .. " skipped " .. table.concat(skipped, ","))
    end
    local unset = swift.runtime_flags({architecture = "armv7", deployment = "6.0", sdk = "/unused", resources = "/unused", module = "Client"})
    if value_after(unset, "-availability-target-version") then
        table.insert(found, "swiftc is given an availability version when the toolchain sets none")
    end
    return found
end
