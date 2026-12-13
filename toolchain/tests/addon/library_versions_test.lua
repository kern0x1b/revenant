import("fixtures")

local check = import("@addon.revenant.apple.library_versions", {anonymous = true})
local layout = import("@addon.revenant.apple.device_layout", {anonymous = true})

local ARMV7 = {12, 9}
local ARMV7S = {12, 11}

local function word(value)
    return string.char(value % 256, math.floor(value / 256) % 256, math.floor(value / 65536) % 256, math.floor(value / 16777216) % 256)
end

local function wide(value)
    return string.char(math.floor(value / 16777216) % 256, math.floor(value / 65536) % 256, math.floor(value / 256) % 256, value % 256)
end

local function dylib(command, name, current, compatibility)
    local text = name .. "\0"
    while #text % 4 ~= 0 do
        text = text .. "\0"
    end
    return word(command) .. word(24 + #text) .. word(24) .. word(2) .. word(current) .. word(compatibility) .. text
end

local function image(identity, loads, architecture)
    architecture = architecture or ARMV7
    local commands = {}
    if identity then
        table.insert(commands, dylib(0xD, identity[1], identity[2], identity[3]))
    end
    for _, load in ipairs(loads) do
        table.insert(commands, dylib(0xC, load[1], load[2], load[3]))
    end
    local body = table.concat(commands)
    return word(0xFEEDFACE) .. word(architecture[1]) .. word(architecture[2]) .. word(6) .. word(#commands) .. word(#body) .. word(0) .. body
end

local function write_dylib(folder, name, identity, loads, architecture)
    local file = path.join(folder, name)
    io.writefile(file, image(identity, loads, architecture), {encoding = "binary"})
    return file
end

-- A fat file: a big-endian header of slices, each at its own page
local function write_fat(folder, name, slices)
    local entries, bodies, offset = {}, {}, 0x1000
    for _, slice in ipairs(slices) do
        table.insert(entries, wide(slice.architecture[1]) .. wide(slice.architecture[2]) .. wide(offset) .. wide(#slice.body) .. wide(12))
        table.insert(bodies, {offset = offset, body = slice.body})
        offset = offset + #slice.body
        offset = offset + (0x1000 - offset % 0x1000) % 0x1000
    end
    local out = wide(0xCAFEBABE) .. wide(#slices) .. table.concat(entries)
    for _, body in ipairs(bodies) do
        out = out .. string.rep("\0", body.offset - #out) .. body.body
    end
    local file = path.join(folder, name)
    io.writefile(file, out, {encoding = "binary"})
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
        and refused[1]:find("2.0", 1, true) ~= nil and refused[1]:find("1.0", 1, true) ~= nil,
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

    -- A fat library holds one slice per architecture, and a slice links the slice of its own architecture
    os.tryrm(folder)
    folder = fixtures.scratch()
    write_fat(folder, "libA.dylib", {
        {architecture = ARMV7, body = image({"@rpath/libA.dylib", one, one}, {}, ARMV7)},
        {architecture = ARMV7S, body = image({"@rpath/libA.dylib", 0, 0}, {}, ARMV7S)}
    })
    local consumer = write_dylib(folder, "libB.dylib", {"@rpath/libB.dylib", one, one}, {{"@rpath/libA.dylib", one, one}}, ARMV7)
    local slices = check.problems({folder})
    expect("a fat provider is compared only with the slice of the requiring library's architecture",
        #slices == 0, "refused: " .. table.concat(slices, "; "))

    os.tryrm(consumer)
    write_dylib(folder, "libB.dylib", {"@rpath/libB.dylib", one, one}, {{"@rpath/libA.dylib", one, one}}, ARMV7S)
    local mismatched = check.problems({folder})
    expect("a requiring slice is compared with the provider slice of its own architecture",
        #mismatched == 1 and mismatched[1]:find("libB.dylib", 1, true) ~= nil and mismatched[1]:find("armv7s", 1, true) ~= nil
        and mismatched[1]:find("libA.dylib", 1, true) ~= nil,
        "got " .. table.concat(mismatched, "; "))

    -- A provider named by an absolute install name (as the runtime's own copies are) is matched by the @rpath name a requirer uses
    os.tryrm(folder)
    folder = fixtures.scratch()
    write_dylib(folder, "libA.dylib", {layout.lib("org.example") .. "/libA.dylib", 0, 0}, {})
    write_dylib(folder, "libB.dylib", {"@rpath/libB.dylib", one, one}, {{"@rpath/libA.dylib", one, one}})
    local absolute = check.problems({folder})
    expect("a provider with an absolute install name is matched by the @rpath name a requirer uses and refused when too low",
        #absolute == 1 and absolute[1]:find("libB.dylib", 1, true) ~= nil and absolute[1]:find("libA.dylib", 1, true) ~= nil,
        "got " .. table.concat(absolute, "; "))

    -- A set given a path that does not exist, or a set without any dylib, is an error that names the path
    local function raised(run)
        local message
        try { function ()
            run()
        end, catch { function (errors)
            message = tostring(errors)
        end } }
        return message
    end

    os.tryrm(folder)
    folder = fixtures.scratch()
    local absent = path.join(folder, "absent")
    local missing = raised(function () check.collect({absent}) end)
    expect("a path that does not exist is an error that names the path",
        missing ~= nil and missing:find(absent, 1, true) ~= nil, "message " .. tostring(missing))

    local empty = path.join(folder, "empty")
    os.mkdir(empty)
    local none = raised(function () check.require_set({empty}) end)
    expect("a set without any dylib is an error that names the path",
        none ~= nil and none:find(empty, 1, true) ~= nil, "message " .. tostring(none))

    -- The wrapper checks its own libraries with those of its dependencies, so an empty set is not refused by the check itself
    local silent = raised(function () check.check({empty}) end)
    expect("the check itself accepts an empty set, so a package without dylibs does not start to fail",
        silent == nil and #check.problems({empty}) == 0, "raised " .. tostring(silent))

    -- An absolute name that no library of the set has exactly is a library outside the set and is not checked
    os.tryrm(folder)
    folder = fixtures.scratch()
    write_dylib(folder, "libA.dylib", {"@rpath/libA.dylib", one, one}, {})
    write_dylib(folder, "libB.dylib", {"@rpath/libB.dylib", one, one}, {{"/System/Library/Other/libA.dylib", two, two}})
    local outside = check.problems({folder})
    expect("an absolute name outside the set is not checked, even when a library of the set has its leaf name",
        #outside == 0, "refused: " .. table.concat(outside, "; "))

    -- An absolute name that a library of the set has exactly is checked against that library
    os.tryrm(folder)
    folder = fixtures.scratch()
    write_dylib(folder, "libA.dylib", {layout.lib("org.example") .. "/libA.dylib", one, one}, {})
    write_dylib(folder, "libB.dylib", {"@rpath/libB.dylib", one, one}, {{layout.lib("org.example") .. "/libA.dylib", two, two}})
    local exact = check.problems({folder})
    expect("an absolute name that a library of the set has exactly is checked against that library",
        #exact == 1 and exact[1]:find("libB.dylib", 1, true) ~= nil and exact[1]:find("libA.dylib", 1, true) ~= nil,
        "got " .. table.concat(exact, "; "))

    -- An exact install name is matched before a library of the same leaf name: the exact one decides
    os.tryrm(folder)
    folder = fixtures.scratch()
    local two_dir = path.join(folder, "two")
    os.mkdir(two_dir)
    write_dylib(folder, "libA.dylib", {"@rpath/libA.dylib", one, one}, {})
    write_dylib(two_dir, "libA.dylib", {"/usr/lib/other/libA.dylib", two * 4, two * 4}, {})
    write_dylib(folder, "libB.dylib", {"@rpath/libB.dylib", one, one}, {{"@rpath/libA.dylib", one, one}})
    local precise = check.problems({folder})
    expect("an exact install name decides, and a library of the same leaf name elsewhere in the set does not make the set ambiguous",
        #precise == 0, "refused: " .. table.concat(precise, "; "))

    -- Two libraries of the set answer to one relative name with different versions: the set is ambiguous, and both are named
    os.tryrm(folder)
    folder = fixtures.scratch()
    local one_dir = path.join(folder, "one")
    two_dir = path.join(folder, "two")
    os.mkdir(one_dir)
    os.mkdir(two_dir)
    write_dylib(one_dir, "libA.dylib", {"/usr/lib/a/libA.dylib", one, one}, {})
    write_dylib(two_dir, "libA.dylib", {"/usr/lib/b/libA.dylib", two, two}, {})
    write_dylib(folder, "libB.dylib", {"@rpath/libB.dylib", one, one}, {{"@rpath/libA.dylib", one, one}})
    local ambiguous = check.problems({folder})
    expect("two libraries of the set with one name and different versions make the set ambiguous, and both are named",
        #ambiguous == 1 and ambiguous[1]:find("ambiguous", 1, true) ~= nil
        and ambiguous[1]:find(path.join("one", "libA.dylib"), 1, true) ~= nil
        and ambiguous[1]:find(path.join("two", "libA.dylib"), 1, true) ~= nil,
        "got " .. table.concat(ambiguous, "; "))

    -- The same two libraries with one version are not ambiguous: each is checked, and both satisfy the requirement
    os.tryrm(folder)
    folder = fixtures.scratch()
    one_dir = path.join(folder, "one")
    two_dir = path.join(folder, "two")
    os.mkdir(one_dir)
    os.mkdir(two_dir)
    write_dylib(one_dir, "libA.dylib", {"/usr/lib/a/libA.dylib", one, one}, {})
    write_dylib(two_dir, "libA.dylib", {"/usr/lib/b/libA.dylib", one, one}, {})
    write_dylib(folder, "libB.dylib", {"@rpath/libB.dylib", one, one}, {{"@rpath/libA.dylib", one, one}})
    local same = check.problems({folder})
    expect("two libraries of the set with one name and one version are not ambiguous",
        #same == 0, "refused: " .. table.concat(same, "; "))

    os.tryrm(folder)
    return found
end
