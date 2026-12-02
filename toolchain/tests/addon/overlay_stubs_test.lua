import("fixtures")

-- Two symbols of the Foundation overlay which the SDK's Foundation exports: for the first Apple holds a marker which
-- moves it to the overlay from iOS 7.0, for the second none.
local MARKED = "_$sSS10FoundationE19_bridgeToObjectiveCSo8NSStringCyF"
local UNMARKED = "_$s10Foundation13URLComponentsV11encodedHostSSSgvg"
local OVERLAY = "@rpath/libswiftFoundation.dylib"

local function move(start, finish, symbol)
    return string.format("$ld$previous$%s$1.0$2$%s$%s$%s$", OVERLAY, start, finish, symbol)
end

local function target(arguments, minimum)
    return {"-target", "armv7-apple-ios" .. minimum, "-miphoneos-version-min=" .. minimum, "-Wno-incompatible-sysroot",
            "-isysroot", arguments.sdk, "--ld-path=" .. arguments.ld64}
end

function failures(arguments)
    local found = {}
    local folder = fixtures.scratch()
    local generated = path.join(folder, "generated")
    local out = path.join(generated, "flat-stubs")
    local library = path.join(folder, "libswiftFoundation.dylib")

    -- A stand-in of the Swift runtime's overlay: the dylib exporting the given names, built for the given release
    local function build_runtime(minimum, symbols, compatibility)
        local lines = {}
        for index, symbol in ipairs(symbols) do
            table.insert(lines, string.format("int exported_%d __asm__(\"%s\") = 1;", index, symbol))
        end
        local source = path.join(folder, "runtime.c")
        io.writefile(source, table.concat(lines, "\n") .. "\n")
        os.vrunv(arguments.clang, table.join(target(arguments, minimum), {"-dynamiclib", source, "-install_name", OVERLAY,
                                                                          "-compatibility_version", compatibility or "1.0.0", "-o", library}))
    end

    -- The moves of the two symbols which the Foundation stub holds, read as a later build of the same project reads them
    local function stubbed()
        local stubs = import("apple.overlay_stubs", {rootdir = arguments.modules, anonymous = true, nocache = true})
        stubs.stub_directory(arguments.sdk, generated, out, {library})
        local stub = path.join(out, "Foundation.framework", "Foundation.tbd")
        return os.isfile(stub) and io.readfile(stub) or ""
    end

    local function expect(what, stub, token, wanted)
        if (stub:find("'" .. token .. "'", 1, true) ~= nil) ~= wanted then
            table.insert(found, string.format("%s: the Foundation stub %s %s", what, wanted and "lacks" or "holds", token))
        end
    end

    local function bound(binary, symbol)
        for line in os.iorunv("nm", {"-m", binary}):gmatch("[^\n]+") do
            if line:find(symbol, 1, true) then
                return line:match("%(from ([^)]+)%)")
            end
        end
    end

    build_runtime("6.0", {MARKED, UNMARKED})
    local stub = stubbed()
    expect("a symbol Apple moves from 7.0", stub, move("6.0", "7.0", MARKED), true)
    expect("a symbol Apple moves from 7.0", stub, move("6.0", "12.2", MARKED), false)
    expect("a symbol no marker of Apple's moves", stub, move("6.0", "12.2", UNMARKED), true)

    local source = path.join(folder, "main.c")
    io.writefile(source, string.format("extern int marked __asm__(\"%s\");\nextern int unmarked __asm__(\"%s\");\n" ..
                                       "int main(void) { return marked + unmarked; }\n", MARKED, UNMARKED))
    -- Foundation ahead of the overlay on the line, as ld meets them when the overlay is only autolinked
    local function link(name, minimum, flags)
        local binary = path.join(folder, name)
        os.vrunv(arguments.clang, table.join(target(arguments, minimum), flags, {source, "-framework", "Foundation", library, "-o", binary}))
        return binary
    end
    local plain = link("plain", "6.0", {})
    if bound(plain, MARKED) ~= "Foundation" or bound(plain, UNMARKED) ~= "Foundation" then
        table.insert(found, "the control link must bind both symbols to the SDK's Foundation, or the stubs prove nothing")
    end
    for _, minimum in ipairs({"6.0", "7.0"}) do
        local binary = link("stubbed-" .. minimum, minimum, {"-F", out})
        for _, symbol in ipairs({MARKED, UNMARKED}) do
            if bound(binary, symbol) ~= "libswiftFoundation" then
                table.insert(found, string.format("a link for iOS %s with the stubs must bind %s to libswiftFoundation, and binds it to %s",
                                                  minimum, symbol, tostring(bound(binary, symbol))))
            end
        end
    end

    build_runtime("6.0", {MARKED})
    stub = stubbed()
    expect("a runtime which no longer exports the symbol", stub, move("6.0", "12.2", UNMARKED), false)
    expect("what the changed runtime still exports", stub, move("6.0", "7.0", MARKED), true)

    build_runtime("7.0", {MARKED, UNMARKED})
    stub = stubbed()
    expect("a runtime built for the release of Apple's marker", stub, move("7.0", "7.0", MARKED), false)
    expect("a runtime built for iOS 7.0", stub, move("7.0", "12.2", UNMARKED), true)

    build_runtime("6.0", {MARKED}, "0")
    local refused
    try { function ()
        stubbed()
    end, catch { function (errors)
        refused = tostring(errors)
    end } }
    if not refused then
        table.insert(found, "a runtime library with compatibility version 0 must be refused, because ld64 would record the framework's version for a $ld$previous$ marker with that version")
    elseif not refused:find("compatibility version 0", 1, true) or not refused:find(path.filename(library), 1, true) then
        table.insert(found, "the refusal for a runtime library with compatibility version 0 must name the library and the zero version: " .. refused)
    end

    os.tryrm(folder)
    return found
end
