-- Where revenant's own files live on the device. The system partition is small and the data partition is not, so every
-- library, engine and app revenant installs sits under one root on the data partition. This module is the only place
-- that writes the root: each install name, runtime path, package folder and check reads it from here, and a literal
-- of the old system folders anywhere else fails the host tests (device_layout_test).
local byteorder = import("byteorder", {rootdir = path.join(os.scriptdir(), "..")})

local ROOT = "/private/var/revenant"

-- The byte budget of the files a package puts under /usr, /Library or /System, outside the exemptions below. The
-- system partition has room for a few libraries and no more; anything larger belongs under the root.
local BUDGET = 1024 * 1024

-- Apple's own folders that a tweak, its preference bundle, a preference loader entry or a launch daemon must be installed
-- in for the system to find it. They are the only folders outside the root that a package may fill, and their files do
-- not count toward the budget.
local SYSTEM = {
    tweaks = "/Library/MobileSubstrate/DynamicLibraries",
    preference_bundles = "/Library/PreferenceBundles",
    preference_loader = "/Library/PreferenceLoader/Preferences",
    launch_daemons = "/Library/LaunchDaemons",
}

local EXEMPT = {
    {folder = SYSTEM.tweaks:sub(2) .. "/"},
    {folder = SYSTEM.preference_bundles:sub(2) .. "/"},
    {folder = SYSTEM.preference_loader:sub(2) .. "/"},
    {folder = SYSTEM.launch_daemons:sub(2) .. "/", suffix = ".plist"},
}

-- The folder Apple's own convention names for one kind of system file a package may install: tweaks, preference_bundles,
-- preference_loader or launch_daemons.
function system_folder(kind)
    return assert(SYSTEM[kind], "the device layout has no system folder named " .. tostring(kind))
end

-- A device folder as a Lua pattern, for a match on a line of text that names a file under it.
function pattern_of(folder)
    return (folder:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
end

-- The path of a device folder under a root directory, such as the root of a package's staged tree.
function within(directory, folder)
    return path.join(directory, folder:sub(2))
end

-- The root of revenant's files on the device.
function root()
    return ROOT
end

-- The folder of the libraries of one package or engine: lib/<name> under the root. A runtime package is named by its
-- name, the WebKit engine by its own name and rev-fw by its name too.
function lib(name)
    return ROOT .. "/lib/" .. name
end

-- The folder above every package's libraries, for a check that a name is under it.
function lib_root()
    return ROOT .. "/lib"
end

-- The folder of applications revenant installs. An app's folder in /Applications is a symlink into it.
function applications()
    return ROOT .. "/Applications"
end

-- The folder SpringBoard and installd scan for applications. A package leaves one symlink per app here, into
-- applications(), so the system partition holds the link and not the bundle.
function system_applications()
    return "/Applications"
end

-- The folder of the daemon programs revenant installs, which the daemon rule uses by default. A daemon that the system
-- itself must find in /usr/libexec names that folder through revenant.install, with the reason in its xmake.lua.
function libexec()
    return ROOT .. "/libexec"
end

-- The byte budget of the non-exempt files a package puts under the system folders.
function budget()
    return BUDGET
end

-- Whether a file of a package, named relative to its root (usr/lib/x.dylib), may sit under the system folders without
-- counting toward the budget.
function exempt(relative)
    for _, entry in ipairs(EXEMPT) do
        if relative:startswith(entry.folder) and (not entry.suffix or relative:endswith(entry.suffix)) then
            return true
        end
    end
    return false
end

-- Whether a path of a package root is a symlink or sits under one: a link takes no room on the system partition, and the
-- bytes it names are counted where they are.
local function through_link(files_root, relative)
    local prefix = ""
    for part in relative:gmatch("[^/]+") do
        prefix = prefix == "" and part or prefix .. "/" .. part
        if os.islink(path.join(files_root, prefix)) then
            return true
        end
    end
    return false
end

-- The files of a package root that sit under /usr, /Library, /System or /Applications, outside the exemptions and
-- outside any symlink, with their sizes, by name, and their total. The package writer refuses a package whose total is
-- over the budget and names them. An app's folder in /Applications is a link into the root, so only an app installed
-- directly there counts.
function over_budget(files_root)
    local sizes, names, total = {}, {}, 0
    for _, file in ipairs(os.files(path.join(files_root, "**"))) do
        local relative = path.relative(file, files_root)
        local top = relative:match("^([^/]+)/")
        if (top == "usr" or top == "Library" or top == "System" or top == "Applications") and not exempt(relative)
           and not through_link(files_root, relative) then
            sizes[relative] = os.filesize(file)
            total = total + sizes[relative]
            table.insert(names, relative)
        end
    end
    byteorder.sort(names)
    local found = {}
    for _, name in ipairs(names) do
        table.insert(found, {name = name, size = sizes[name]})
    end
    return found, total
end
