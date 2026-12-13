import("fixtures")

local CONTROL = "Package: org.example.layout\nName: Layout\nArchitecture: iphoneos-arm\nDescription: a layout\n"
local MEGABYTE = string.rep("x", 1024 * 1024 + 1024)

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
    local layout = import("apple.device_layout", {rootdir = opt.modules, anonymous = true})
    local shared = import("apple.shared_runtime", {rootdir = opt.modules, anonymous = true})
    local debian = import("debian", {rootdir = opt.modules, anonymous = true})
    local found = {}
    local folder = fixtures.scratch()

    if layout.root() ~= "/private/var/revenant" then
        table.insert(found, "the device root of revenant's files is /private/var/revenant, got " .. tostring(layout.root()))
    end
    if layout.lib("org.example.base") ~= "/private/var/revenant/lib/org.example.base" then
        table.insert(found, "a package's libraries are in lib/<name> under the root, got " .. tostring(layout.lib("org.example.base")))
    end
    if layout.applications() ~= "/private/var/revenant/Applications" then
        table.insert(found, "apps are in Applications under the root, got " .. tostring(layout.applications()))
    end

    -- every package that writes a folder reads it from the rule, not a string of its own
    if shared.folder_of("org.example.base") ~= layout.lib("org.example.base") then
        table.insert(found, "a shared runtime is staged in the rule's lib folder, got " .. shared.folder_of("org.example.base"))
    end

    -- the budget: non-exempt files under /usr, /Library and /System have a named budget
    local small = write_deb(folder, "small", {["usr/lib/small.dylib"] = "small"})
    if not debian.write(small) then
        table.insert(found, "a package under the budget is written")
    end
    local big = write_deb(folder, "big", {["usr/lib/big.dylib"] = MEGABYTE, ["private/var/revenant/lib/x/y.dylib"] = MEGABYTE})
    local refused = fixtures.refusal(function () debian.write(big) end)
    if not refused or not refused:find("usr/lib/big.dylib (", 1, true) or refused:find("lib/x/y.dylib", 1, true) then
        table.insert(found, "a package over the budget under /usr is refused, naming the file over it, got " .. tostring(refused))
    end
    local exempt = write_deb(folder, "exempt", {
        ["Library/MobileSubstrate/DynamicLibraries/tweak.dylib"] = MEGABYTE,
        ["Library/PreferenceBundles/Prefs.bundle/Prefs"] = MEGABYTE,
        ["Library/LaunchDaemons/org.example.plist"] = MEGABYTE,
        ["private/var/revenant/lib/x/y.dylib"] = MEGABYTE,
    })
    if fixtures.refusal(function () debian.write(exempt) end) then
        table.insert(found, "tweaks, preference bundles, launch daemon plists and the rule's folder are outside the budget")
    end
    local lib_over = write_deb(folder, "over", {["Library/Other/x.dylib"] = MEGABYTE})
    if not fixtures.refusal(function () debian.write(lib_over) end) then
        table.insert(found, "a package over the budget under /Library other than the exempt folders is refused")
    end

    -- no path literal of the layout outside the rule: the repository's tracked code names the folders through it
    local repository = path.directory(path.directory(opt.modules))
    local problems = layout.literal_problems(repository)
    if #problems > 0 then
        table.insert(found, "these name a device folder by a literal, not through the rule: " .. table.concat(problems, "; "))
    end
    return found
end
