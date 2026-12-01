-- The imports of what a build linked, checked against the phone's iOS with the check `xmake build` runs.
--
-- `xmake lua check_imports.lua --output FILE --cache CACHE --backports FOLDER --libraries FOLDER...` and then either
-- `--bundle ARCHIVE`, an application as it is installed, or `--binary FILE [--library FILE...]`, a linked image and
-- the libraries the build linked it to. FILE is written when every non-weak import resolves.

import("apple.dyld", {rootdir = path.join(os.scriptdir(), "..")})
import("apple.macho", {rootdir = path.join(os.scriptdir(), "..")})
import("apple.runtime_copy", {rootdir = path.join(os.scriptdir(), "..")})
import("apple.runtime_guards", {rootdir = path.join(os.scriptdir(), "..")})

local function parsed(arguments)
    local values = {["--output"] = {}, ["--cache"] = {}, ["--backports"] = {}, ["--libraries"] = {},
                    ["--bundle"] = {}, ["--binary"] = {}, ["--library"] = {}}
    for index = 1, #arguments, 2 do
        local option, value = arguments[index], arguments[index + 1]
        if not values[option] or not value then
            raise("%s is not an option with a value that the check of the imports takes", option)
        end
        table.insert(values[option], value)
    end
    if #values["--output"] == 0 or #values["--cache"] == 0 or #values["--bundle"] + #values["--binary"] ~= 1 then
        raise("the check of the imports needs --output, --cache and one --bundle or --binary")
    end
    return values
end

-- A bundle is checked with what it carries and nothing else, so a library missing from its Frameworks/ fails.
local function unpack_bundle(archive, folder)
    if os.isdir(archive) then
        os.cp(path.join(archive, "*"), folder, {symlink = true})
    else
        os.vrunv("unzip", {"-q", path.absolute(archive), "-d", folder})
    end
end

-- A linked image is checked with what an application would carry beside it.
local function lay_out(values, folder)
    local files = table.join(values["--binary"], values["--library"])
    local arguments = {"--output_path", folder}
    for _, libraries in ipairs(values["--libraries"]) do
        table.join2(arguments, {"--libraries", libraries})
    end
    for _, file in ipairs(files) do
        local placed = path.join(folder, path.filename(file))
        os.cp(file, placed)
        table.join2(arguments, {"--binary", placed})
    end
    runtime_copy(table.unpack(arguments))
end

function main(...)
    local values = parsed({...})
    local output, cache = values["--output"][1], values["--cache"][1]
    local architecture = path.filename(cache):match("_([^_]+)$")
    local release = path.filename(path.directory(cache))
    if not os.exists(cache) then
        raise("the imports cannot be checked: there are no libraries of iOS %s at %s; run `xmake firmware --arch=%s fetch %s`",
              release, cache, architecture, release)
    end
    local folder = path.absolute(output .. ".images")
    os.tryrm(folder)
    os.mkdir(folder)
    if values["--bundle"][1] then
        unpack_bundle(values["--bundle"][1], folder)
    else
        lay_out(values, folder)
    end

    local binaries = macho.binaries_under(folder)
    if #binaries == 0 then
        raise("%s holds no Mach-O image to check", values["--bundle"][1] or values["--binary"][1])
    end
    local runtime = {}
    for _, binary in ipairs(binaries) do
        for _, libraries in ipairs(values["--libraries"]) do
            if os.isfile(path.join(libraries, path.filename(binary))) then
                table.insert(runtime, binary)
                break
            end
        end
    end
    -- The Backports are the phone's, installed by their own package, so no bundle carries them.
    local backports = {}
    for _, folder in ipairs(values["--backports"]) do
        table.join2(backports, os.files(path.join(folder, "*.dylib")))
    end
    dyld.check(cache, table.join(binaries, backports), folder,
               {exempt = backports, runtime = runtime, guards = runtime_guards.guards()})
    os.rm(folder)
    io.writefile(output, "")
end
