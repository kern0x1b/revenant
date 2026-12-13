local workspace = import("workspace", {rootdir = path.join(os.scriptdir(), "..", "..", "modules"), anonymous = true})
local lowered = import("lowered", {rootdir = path.join(os.scriptdir(), "..", "..", "modules", "apple"), anonymous = true})

local TARGET = "armv7-apple-ios6.0"
local HEADER = path.join("System", "Library", "Frameworks", "Fixture.framework", "Headers", "Fixture.h")

local function next_build()
    return import("lowered", {rootdir = path.join(os.scriptdir(), "..", "..", "modules", "apple"), anonymous = true, nocache = true})
end

-- The files the lowering reads by name come from the SDK; the rest is made up.
local function fixture(sdk, folder)
    local copied = {}
    for _, file in ipairs(lowered.sdk_input_files(sdk)) do
        if os.isfile(file) then
            local relative = path.relative(file, sdk)
            local copy = path.join(folder, relative)
            os.mkdir(path.directory(copy))
            os.cp(file, copy)
            os.vrunv("/bin/chmod", {"u+w", copy})
            table.insert(copied, relative)
        end
    end
    io.writefile(path.join(folder, HEADER), "extern int FixtureValueOne;\n")
    return copied
end

function failures(arguments)
    local found = {}
    local output = workspace.fresh("overlay-content")
    os.rm(output)
    local sdk, elsewhere = path.join(output, "Fixture.sdk"), path.join(output, "moved", "Fixture.sdk")
    local named = fixture(arguments.sdk, sdk)
    local out = path.join(output, "overlay")
    local stamp = path.join(out, "input.digest")
    local set = lowered.parse("class NSDateInterval\n")
    set.weak_classes = {}
    local function build(from, into)
        next_build().overlay(from, into, set, nil, nil, TARGET)
        return io.readfile(path.join(into, "input.digest")):split("\n")[1]
    end

    local first = build(sdk, out)
    local built_at = os.mtime(stamp)
    os.sleep(1100)
    if build(sdk, out) ~= first or os.mtime(stamp) ~= built_at then
        table.insert(found, "an unchanged SDK rebuilt the overlay")
    end

    -- The same size and modification time, as a reinstall from an archive can give: only the content tells.
    local header, reference = path.join(sdk, HEADER), path.join(output, "reference")
    os.vrunv("/bin/cp", {"-p", header, reference})
    io.writefile(header, "extern int FixtureValueTwo;\n")
    os.vrunv("/usr/bin/touch", {"-r", reference, header})
    local edited = build(sdk, out)
    if edited == first or os.mtime(stamp) == built_at then
        table.insert(found, "a header changed in place under the same path did not rebuild the overlay")
    end

    local previous = edited
    for _, relative in ipairs(named) do
        local file = path.join(sdk, relative)
        io.writefile(file, io.readfile(file) .. (relative:endswith(".apinotes") and "# edited\n" or "// edited\n"))
        local key = build(sdk, out)
        if key == previous then
            table.insert(found, "an edit of " .. relative .. ", which the lowering reads, did not change the key")
        end
        previous = key
    end
    edited = previous

    os.mkdir(path.directory(elsewhere))
    os.vrunv("/bin/cp", {"-R", sdk, elsewhere})
    if build(elsewhere, path.join(output, "other")) ~= edited then
        table.insert(found, "a copy of the SDK under another path has another key")
    end
    if build(elsewhere, out) ~= edited then
        table.insert(found, "the same SDK under another path changed the key of a built overlay")
    end
    local vfs = io.readfile(path.join(out, "vfs.yaml"))
    if not vfs:find(elsewhere, 1, true) or vfs:find(sdk, 1, true) then
        table.insert(found, "the overlay still names the files of the SDK it is no longer built for")
    end
    return found
end
