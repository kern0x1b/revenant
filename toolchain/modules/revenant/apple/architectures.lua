import("core.base.semver")
import("byteorder", {rootdir = path.join(os.scriptdir(), "..")})

ARCHITECTURES = {
    armv6 = {first = "2.0", last = "4.2.1"},
    armv7 = {first = "3.0", device = "6.0"},
    armv7s = {first = "6.0"},
    arm64 = {first = "7.0"}
}

function names()
    return table.orderkeys(ARCHITECTURES)
end

local function runs(architecture, release)
    local bounds = ARCHITECTURES[architecture]
    return semver.compare(release, bounds.first) >= 0 and (not bounds.last or semver.compare(release, bounds.last) <= 0)
end

function device_release(architecture)
    local device = ARCHITECTURES[architecture] and ARCHITECTURES[architecture].device
    if not device or not runs(architecture, device) then
        raise("toolchain(apple-ios) names no device release of %s to lower the SDK against", architecture)
    end
    return device
end

function emulated_tls(architecture, minimum)
    local native = architecture == "arm64" and "8.0" or "9.0"
    return semver.compare(minimum, native) < 0
end

function deployment(architecture, declared)
    local bounds = ARCHITECTURES[architecture]
    if not bounds then
        raise("toolchain(apple-ios) builds %s, not %s", table.concat(table.orderkeys(ARCHITECTURES), ", "), architecture)
    end
    if bounds.last and semver.compare(declared, bounds.last) > 0 then
        raise("apple_minimum %s is newer than %s, the last release an %s device runs", declared, bounds.last, architecture)
    end
    if semver.compare(declared, bounds.first) >= 0 then
        return declared
    end
    local reached = {}
    for name in pairs(ARCHITECTURES) do
        if runs(name, declared) then
            table.insert(reached, name)
        end
    end
    byteorder.sort(reached)
    raise("apple_minimum %s is older than %s, the first release an %s device runs; %s", declared, bounds.first, architecture,
          #reached > 0 and ("%s runs it, so build that architecture, or raise apple_minimum to %s"):format(table.concat(reached, " and "), bounds.first)
                        or ("no architecture this toolchain builds runs it, so raise apple_minimum to %s"):format(bounds.first))
end

local LOADER = "6.0"

function slice_deployment(architecture, declared)
    if architecture == "armv7" then
        return LOADER
    end
    return deployment(architecture, declared)
end

function architectures_of(architectures, declared, release)
    local built, skipped = {}, {}
    for _, architecture in ipairs(architectures) do
        if architecture == "armv7" and semver.compare(declared, release) > 0 then
            table.insert(skipped, architecture)
        else
            table.insert(built, architecture)
        end
    end
    if #built == 0 then
        raise("no architecture of the application can be built: apple_minimum %s is newer than the revenant version %s, which only the armv7 slice is built for", declared, release)
    end
    return built, skipped
end

function package_deployment(package)
    local toolchain = assert(package:toolchains(), "a package that reads the deployment is built with the apple-ios toolchain")[1]
    local declared = toolchain:config("minimum")
    if not declared then
        raise("%s is built with the apple-ios toolchain, which needs apple_minimum", package:name())
    end
    return deployment(package:arch(), declared)
end
