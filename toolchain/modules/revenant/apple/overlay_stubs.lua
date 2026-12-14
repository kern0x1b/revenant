local layout = import("device_layout", {anonymous = true})
-- The framework stubs an application links against: the flat-class cuts of flat_classes, and a move to the Swift
-- runtime the project carries for every symbol which one of its libraries and one of the SDK's frameworks both export.
local flat = import("flat_classes", {rootdir = os.scriptdir(), anonymous = true})
local sdkstubs = import("sdkstubs", {rootdir = os.scriptdir(), anonymous = true})
local macho = import("macho", {rootdir = os.scriptdir(), anonymous = true})
local byteorder = import("byteorder", {rootdir = path.join(os.scriptdir(), ".."), anonymous = true})

-- ld's number for iOS in $ld$previous$, and the release from which iOS itself holds the Swift libraries
local IOS = "2"
local SWIFT_IN_THE_SYSTEM = "12.2"
local MOVE = "^%$ld%$previous%$[^$]*%$[^$]*%$(%d+)%$([^$]*)%$[^$]*%$(.+)%$$"

local WRITTEN = {}

function runtime_libraries(installdir)
    local found = table.join(os.files(path.join(installdir, "lib", "swift", "iphoneos", "*.dylib")),
                             os.files(path.join(layout.within(path.join(installdir, "share", "root"), layout.lib_root()), "*", "*.dylib")))
    byteorder.sort(found)
    return found
end

local function frameworks(sdk)
    local found = os.files(path.join(sdk, "System", "Library", "Frameworks", "*.framework", "*.tbd"))
    byteorder.sort(found)
    return found
end

local function stated(file)
    return string.format("%s %d %d", file, os.filesize(file), os.mtime(file))
end

local function key_of(sdk, stubs, libraries)
    local lines = {sdk}
    for _, name in ipairs({"overlay_stubs.lua", "flat_classes.lua", "sdkstubs.lua", "macho.lua"}) do
        table.insert(lines, hash.sha256(path.join(os.scriptdir(), name)))
    end
    for _, file in ipairs(table.join(libraries, stubs)) do
        table.insert(lines, stated(file))
    end
    return table.concat(lines, "\n") .. "\n"
end

local function exports(libraries)
    local found = {}
    for _, file in ipairs(libraries) do
        local data = macho.read(file)
        local image = macho.images(data)[1]
        if image.compatibility_version == 0 then
            raise("the runtime library %s has compatibility version 0: a $ld$previous$ marker with version 0 makes ld64 record the framework's version, so it must be at least 1.0.0", file)
        end
        local library = {install = image.identity, compatibility = macho.version_text(image.compatibility_version),
                         minimum = macho.version_text(image.minimum), arch = image.architecture}
        for _, symbol in ipairs(macho.exported_symbols(data, image)) do
            found[symbol] = found[symbol] or library
        end
    end
    return found
end

local function shares(text, exported)
    for token in text:gmatch("[^%s',%[%]]+") do
        if exported[token] then
            return true
        end
    end
    return false
end

-- The first release at which a marker of Apple's already moves each symbol
local function moved_by_apple(doc)
    local first = {}
    for _, marker in ipairs(sdkstubs.markers(doc)) do
        local platform, start, symbol = marker.token:match(MOVE)
        if platform == IOS and (not first[symbol] or sdkstubs.older(start, first[symbol])) then
            first[symbol] = start
        end
    end
    return first
end

local function moves(doc, exported)
    local apple = moved_by_apple(doc)
    local shared = {}
    for symbol, archs in pairs(sdkstubs.exported(doc)) do
        local library = exported[symbol]
        if library and archs[library.arch] then
            local last = apple[symbol] or SWIFT_IN_THE_SYSTEM
            if sdkstubs.older(library.minimum, last) then
                shared[string.format("$ld$previous$%s$%s$%s$%s$%s$%s$",
                    library.install, library.compatibility, IOS, library.minimum, last, symbol)] = library.arch
            end
        end
    end
    local groups, by_arch = {}, {}
    for _, token in ipairs(byteorder.keys(shared)) do
        local arch = shared[token]
        if not by_arch[arch] then
            by_arch[arch] = {archs = {arch}, tokens = {}}
            table.insert(groups, by_arch[arch])
        end
        table.insert(by_arch[arch].tokens, token)
    end
    return groups
end

function move_symbols(text, exported)
    local parts = sdkstubs.documents(text)
    local changed = false
    for index, part in ipairs(parts) do
        local wanted = moves(sdkstubs.read(part), exported)
        if #wanted > 0 then
            parts[index] = sdkstubs.add_markers(part, wanted)
            changed = true
        end
    end
    return changed and table.concat(parts) or nil
end

local function write(sdk, cut, out, libraries)
    local exported = exports(libraries)
    local written = {}
    if #libraries > 0 then
        for _, stub in ipairs(frameworks(sdk)) do
            local framework = path.basename(path.directory(stub))
            if path.basename(stub) == framework then
                local cut_stub = path.join(cut, framework .. ".framework", framework .. ".tbd")
                local text = io.readfile(os.isfile(cut_stub) and cut_stub or stub)
                local moved = shares(text, exported) and move_symbols(text, exported)
                if moved then
                    io.writefile(path.join(out, framework .. ".framework", framework .. ".tbd"), moved)
                    written[framework] = true
                end
            end
        end
    end
    for _, stub in ipairs(os.files(path.join(cut, "*.framework", "*.tbd"))) do
        local framework = path.basename(stub)
        if not written[framework] then
            os.vcp(stub, path.join(out, framework .. ".framework", framework .. ".tbd"))
        end
    end
end

-- libraries: the dylibs of the Swift runtime the project carries, none without one.
-- Rewrites out only when the SDK's stubs, the runtime's libraries or this generator changed.
function stub_directory(sdk, generated, out, libraries)
    local cut = flat.stub_directory(sdk, path.join(generated, "flat-class-stubs"))
    local session = table.concat(table.join({sdk, out}, libraries), "\n")
    local stamp = path.join(out, "key")
    if WRITTEN[session] and os.isfile(stamp) then
        return out
    end
    local key = key_of(sdk, #libraries > 0 and frameworks(sdk) or {}, libraries)
    if not os.isfile(stamp) or io.readfile(stamp) ~= key then
        os.tryrm(out)
        write(sdk, cut, out, libraries)
        io.writefile(stamp, key)
    end
    WRITTEN[session] = true
    return out
end

function app_link_flags(sdk, generated, out, libraries)
    local flags = flat.app_link_flags(sdk, path.join(generated, "flat-class-stubs"))
    flags[2] = stub_directory(sdk, generated, out, libraries)
    return flags
end
