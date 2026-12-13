import("fixtures")

-- Behaviour of the device layout: the expected paths are written out here, not read from the rule, so the test
-- fails on any code that still installs into the system partition.
local ROOT_LIB = "/private/var/revenant/lib/"
local CONTROL = "Package: org.example.layout\nName: Layout\nArchitecture: iphoneos-arm\nDescription: a layout\n"
local MEGABYTE = string.rep("x", 1024 * 1024 + 1024)

-- Tracked code that names one of the system folders revenant installed into before the layout moved.
local OLD_FOLDERS = {"usr/lib/rev", '"usr", "lib", "rev'}
local EXEMPT_FILES = {["toolchain/tests/addon/device_layout_test.lua"] = true, ["toolchain/modules/apple/device_layout.lua"] = true}
local EXEMPT_FOLDERS = {"docs/", "emulator/"}

local function literal_problems(repository)
    local problems = {}
    for relative in os.iorunv("git", {"-C", repository, "ls-files"}):gmatch("[^\n]+") do
        local skipped = EXEMPT_FILES[relative] or relative:endswith(".md")
        for _, folder in ipairs(EXEMPT_FOLDERS) do
            skipped = skipped or relative:startswith(folder)
        end
        if not skipped then
            local text = io.readfile(path.join(repository, relative), {encoding = "binary"})
            local number = 0
            for line in (text .. "\n"):gmatch("([^\n]*)\n") do
                number = number + 1
                for _, old in ipairs(OLD_FOLDERS) do
                    if line:find(old, 1, true) then
                        table.insert(problems, relative .. ":" .. number .. ": " .. line:trim())
                        break
                    end
                end
            end
        end
    end
    return problems
end

local function write_deb(folder, name, files)
    local root = path.join(folder, name, "root")
    for relative, data in pairs(files) do
        local file = path.join(root, relative)
        os.mkdir(path.directory(file))
        io.writefile(file, data)
    end
    local control = path.join(folder, name, "control")
    io.writefile(control, CONTROL)
    return {control = control, version = "1.0", root = root, outputdir = path.join(folder, name, "out")}
end

function failures(opt)
    local shared = import("apple.shared_runtime", {rootdir = opt.modules, anonymous = true})
    local debian = import("debian", {rootdir = opt.modules, anonymous = true})
    local found = {}
    local folder = fixtures.scratch()

    -- a shared runtime's folder is under the device root, so its files are not on the system partition
    if shared.folder_of("org.example.base") ~= ROOT_LIB .. "org.example.base" then
        table.insert(found, "a shared runtime is staged under " .. ROOT_LIB .. "<name>, got " .. shared.folder_of("org.example.base"))
    end

    -- a package with a 2 MB dylib under /usr/lib is refused, and the file is named
    local big = write_deb(folder, "big", {["usr/lib/big.dylib"] = MEGABYTE})
    local refused = fixtures.refusal(function () debian.write(big) end)
    if not refused or not refused:find("usr/lib/big.dylib", 1, true) then
        table.insert(found, "a package with a 2 MB dylib under /usr/lib is refused, naming that file, got " .. tostring(refused))
    end

    -- a package under the budget is written, and so are the exempt folders and the device root
    local small = write_deb(folder, "small", {["usr/lib/small.dylib"] = "small"})
    if fixtures.refusal(function () debian.write(small) end) then
        table.insert(found, "a package under the budget is written")
    end
    local exempt = write_deb(folder, "exempt", {
        ["Library/MobileSubstrate/DynamicLibraries/tweak.dylib"] = MEGABYTE,
        ["Library/PreferenceBundles/Prefs.bundle/Prefs"] = MEGABYTE,
        ["Library/LaunchDaemons/org.example.plist"] = MEGABYTE,
        ["private/var/revenant/lib/x/y.dylib"] = MEGABYTE,
    })
    if fixtures.refusal(function () debian.write(exempt) end) then
        table.insert(found, "tweaks, preference bundles, launch daemon plists and the device root are outside the budget")
    end

    -- no tracked code names a system folder by a literal: the code takes every folder from the rule
    local problems = literal_problems(path.directory(path.directory(opt.modules)))
    if #problems > 0 then
        table.insert(found, #problems .. " line(s) name a system folder by a literal: " .. table.concat(problems, "; "))
    end
    return found
end
