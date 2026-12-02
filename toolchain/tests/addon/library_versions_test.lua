import("fixtures")

local check = import("@addon.revenant.apple.library_versions", {anonymous = true})

local function word(value)
    return string.char(value % 256, math.floor(value / 256) % 256, math.floor(value / 65536) % 256, math.floor(value / 16777216) % 256)
end

local function dylib(command, name, current, compatibility)
    local text = name .. "\0"
    while #text % 4 ~= 0 do
        text = text .. "\0"
    end
    return word(command) .. word(24 + #text) .. word(24) .. word(2) .. word(current) .. word(compatibility) .. text
end

local function image(identity, loads)
    local commands = {}
    if identity then
        table.insert(commands, dylib(0xD, identity[1], identity[2], identity[3]))
    end
    for _, load in ipairs(loads) do
        table.insert(commands, dylib(0xC, load[1], load[2], load[3]))
    end
    local body = table.concat(commands)
    return word(0xFEEDFACE) .. word(12) .. word(9) .. word(6) .. word(#commands) .. word(#body) .. word(0) .. body
end

local function write_dylib(folder, name, identity, loads)
    local file = path.join(folder, name)
    io.writefile(file, image(identity, loads), {encoding = "binary"})
    return file
end

function failures()
    local found = {}
    local function expect(name, condition, detail)
        if not condition then
            table.insert(found, string.format("%s: %s", name, detail))
        end
    end

    local one = 65536
    local two = 131072

    local folder = fixtures.scratch()

    local a = write_dylib(folder, "libA.dylib", {"@rpath/libA.dylib", one, one}, {})
    local b = write_dylib(folder, "libB.dylib", {"@rpath/libB.dylib", one, one}, {{"@rpath/libA.dylib", one, one}})
    local accepted = check.problems({folder})
    expect("a set where no library requires a higher compatibility version than provided passes",
        #accepted == 0, "refused: " .. table.concat(accepted, "; "))

    os.tryrm(b)
    local bad = write_dylib(folder, "libB.dylib", {"@rpath/libB.dylib", one, one}, {{"@rpath/libA.dylib", two, two}})
    local refused = check.problems({folder})
    expect("a set where a library requires a higher compatibility version than provided is refused and names the requiring library",
        #refused == 1 and refused[1]:find("libB.dylib", 1, true) ~= nil and refused[1]:find("libA.dylib", 1, true) ~= nil
        and refused[1]:find("2.0.0", 1, true) ~= nil and refused[1]:find("1.0.0", 1, true) ~= nil,
        "got " .. table.concat(refused, "; "))

    local raised
    try { function ()
        check.check({folder})
    end, catch { function (errors)
        raised = tostring(errors)
    end } }
    expect("check raises for a refused set",
        raised ~= nil and raised:find("libB.dylib", 1, true) ~= nil, "message " .. tostring(raised))

    os.tryrm(folder)
    folder = fixtures.scratch()
    write_dylib(folder, "libB.dylib", {"@rpath/libB.dylib", one, one}, {{"@rpath/libC.dylib", two, two}})
    local outside = check.problems({folder})
    expect("a dependency outside the set is not checked",
        #outside == 0, "refused: " .. table.concat(outside, "; "))

    os.tryrm(folder)
    return found
end
