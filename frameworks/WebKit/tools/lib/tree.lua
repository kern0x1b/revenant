local shared = import("revenant.member", {anonymous = true})

function member(...)
    return shared.root(os.scriptdir(), ...)
end

function revenant(...)
    return shared.checkout(member(), ...)
end

function modules(name)
    return import(name, {rootdir = member("src", "modules"), anonymous = true})
end

function where(name)
    local found = os.iorunv(os.programfile(), {"where", "-P", revenant(), name}, {curdir = revenant()}):trim()
    local last
    for line in found:gmatch("[^\n]+") do
        last = line:trim()
    end
    if not last or not os.isdir(last) then
        raise("xmake where %s answered %s, which is not a folder; configure for iphoneos and install the packages first", name, found)
    end
    return last
end

function engine_source(given)
    if given then
        return path.absolute(given)
    end
    return path.join(where("webkit"), "src")
end

local function webkit_package()
    return (import("private.action.require.impl.repository").packagedir("webkit", {name = "revenant"}))
end

function patches()
    return path.join(webkit_package(), "patches")
end

function recipe()
    return path.join(webkit_package(), "xmake.lua")
end

function arguments(argv, flags)
    return shared.arguments(argv, flags)
end
