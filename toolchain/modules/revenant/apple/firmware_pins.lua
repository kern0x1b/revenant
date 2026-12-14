local PINNED = {
    {architecture = "armv7", release = "6.0", version = "6.0+iPod4.1"},
    {architecture = "armv7", release = "6.1.3", version = "6.1.3+iPhone4.1"},
    {architecture = "armv7s", release = "6.0", version = "6.0+iPhone5.1"},
    {architecture = "arm64", release = "7.0.1", version = "7.0.1+iPhone6.1"}
}

local function parts(release)
    local found = {}
    for part in release:gmatch("%d+") do
        table.insert(found, tonumber(part))
    end
    return found
end

local function older(a, b)
    local left, right = parts(a), parts(b)
    for index = 1, math.max(#left, #right) do
        if (left[index] or 0) ~= (right[index] or 0) then
            return (left[index] or 0) < (right[index] or 0)
        end
    end
    return false
end

function pinned_firmware(architecture, release)
    local chosen
    for _, pin in ipairs(PINNED) do
        if pin.architecture == architecture and not older(pin.release, release) and (not chosen or older(pin.release, chosen.release)) then
            chosen = pin
        end
    end
    return chosen and chosen.version
end

function firmware_alias(architecture, release)
    return "iphoneos-firmware-" .. architecture .. "-" .. release
end

function require_firmware(architecture, release)
    local version = pinned_firmware(architecture, release)
    if version then
        add_requires("revenant@iphoneos-firmware " .. version, {alias = firmware_alias(architecture, release), host = true})
    end
    return version
end
