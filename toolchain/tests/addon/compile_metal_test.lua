-- What the Metal action of a build and the Metal toolchain package refuse, with programs which stand in for the real
-- ones.
import("fixtures")

local function raises(action)
    local message
    try {
        action,
        catch {
            function (raised)
                message = tostring(raised)
            end
        }
    }
    return message
end

function failures(opt)
    local found = {}
    local folder = fixtures.scratch()
    local script = path.join(opt.modules, "apple", "compile_metal.lua")
    local source = path.join(folder, "a.metal")
    io.writefile(source, "")
    io.writefile(path.join(folder, "a.h"), "")

    local function program(name, text)
        local file = path.join(folder, name)
        io.writefile(file, "#!/bin/sh\n" .. text .. "\n")
        os.vrunv("chmod", {"755", file})
        return file
    end
    local silent = program("silent", "exit 0")
    local refusing = program("refusing", "echo \"$1: REFUSED shade: no such thing\"")
    local failing = program("failing", "echo 'nothing was translated' >&2; exit 1")

    local function check(what, wanted, tools, options, inputs)
        local arguments = table.join({"lua", script, "--metal", tools[1], "--metallib", tools[2], "--air2es", tools[3],
                                      path.join(folder, "a.metallib"), path.join(folder, "a.es2")},
                                     options, {"--"}, inputs)
        local message = raises(function ()
            os.iorunv(os.programfile(), arguments, {curdir = folder})
        end)
        if not wanted and message then
            table.insert(found, what .. " must succeed: " .. message)
        elseif wanted and not (message and message:find(wanted, 1, true)) then
            table.insert(found, string.format("%s must fail saying \"%s\": %s", what, wanted, tostring(message)))
        end
    end

    check("a compilation which refuses nothing", nil, {silent, silent, silent}, {"-ffast-math"}, {source})
    check("a repository without the Metal toolchain", "REVENANT_METAL_TOOLCHAIN_DMG", {"", "", ""}, {}, {source})
    check("a target of the build's own", "does not change it", {silent, silent, silent},
          {"-target", "air64-apple-ios8.0"}, {source})
    check("a minimum version of the build's own", "does not change it", {silent, silent, silent},
          {"-miphoneos-version-min=8.0"}, {source})
    check("headers alone", "has no .metal source", {silent, silent, silent}, {}, {path.join(folder, "a.h")})
    check("a function air2es refuses", "REFUSED shade: no such thing", {silent, silent, refusing}, {}, {source})
    check("a library air2es cannot translate", "nothing was translated", {silent, silent, failing}, {}, {source})

    local root = path.join(opt.modules, "..", "..")
    local image = import("image", {rootdir = path.join(root, "packages", "m", "metal-toolchain", "port"), anonymous = true})
    local other = path.join(folder, "other.dmg")
    io.writefile(other, "not the image")
    for what, case in pairs({
        ["an unset image"] = {nil, "set REVENANT_METAL_TOOLCHAIN_DMG"},
        ["an image which is no file"] = {path.join(folder, "absent.dmg"), "is not a file"},
        ["an image of another checksum"] = {other, "is not the pinned image"}
    }) do
        local message = raises(function ()
            image.verified(case[1])
        end)
        if not (message and message:find(case[2], 1, true)) then
            table.insert(found, string.format("%s must be refused saying \"%s\": %s", what, case[2], tostring(message)))
        end
    end

    os.tryrm(folder)
    return found
end
