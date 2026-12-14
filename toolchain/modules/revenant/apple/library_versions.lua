-- Checks a set of Mach-O dylibs: no library in the set may require from another library in the set a higher
-- compatibility version than that one provides. A dependency outside the set is not checked. The set is run by
-- toolchain/tools/library_versions.lua on a list of files or folders.

import("macho", {rootdir = os.scriptdir()})
import("byteorder", {rootdir = path.join(os.scriptdir(), "..")})

-- The dylibs under a list of files or folders. A path that is neither is an error, so a typo is not a clean check.
function collect(paths)
    local files = {}
    for _, entry in ipairs(table.wrap(paths)) do
        if os.isdir(entry) then
            table.join2(files, os.files(path.join(entry, "**.dylib")))
        elseif os.isfile(entry) then
            table.insert(files, entry)
        else
            raise("no file or folder at %s: the library versions check reads the dylibs under the paths it is given", entry)
        end
    end
    byteorder.sort(files)
    local seen, unique = {}, {}
    for _, file in ipairs(files) do
        local key = path.absolute(file)
        if not seen[key] then
            seen[key] = true
            table.insert(unique, file)
        end
    end
    return unique
end

-- The dylibs of a set that is run by hand: a set without any dylib is an error, named by its paths.
function require_set(paths)
    local files = collect(paths)
    if #files == 0 then
        raise("no dylib under %s: the library versions check needs at least one dylib to read", table.concat(table.wrap(paths), ", "))
    end
    return files
end

function provided(files)
    local found = {}
    for _, file in ipairs(files) do
        local data = macho.read(file)
        for _, image in ipairs(macho.images(data)) do
            if image.identity then
                table.insert(found, {
                    file = file,
                    identity = image.identity,
                    leaf = path.filename(image.identity),
                    compatibility = image.compatibility_version or 0,
                    architecture = image.architecture
                })
            end
        end
    end
    return found
end

-- The libraries of the set that a requirer's name refers to, in its architecture. An exact install name is matched
-- first. Otherwise a relative name (@rpath/<leaf>) is matched by the file name of a library of the set, and an absolute
-- name that no library of the set has exactly is not checked at all: it is a library outside the set.
function candidates(providers, name, architecture)
    local exact, leaves = {}, {}
    local leaf = path.filename(name)
    for _, provider in ipairs(providers) do
        if provider.architecture == architecture then
            if provider.identity == name then
                table.insert(exact, provider)
            elseif provider.leaf == leaf then
                table.insert(leaves, provider)
            end
        end
    end
    if #exact > 0 then
        return exact
    end
    if name:sub(1, 1) == "/" then
        return {}
    end
    return leaves
end

function differs(list)
    for index = 2, #list do
        if list[index].compatibility ~= list[1].compatibility then
            return true
        end
    end
    return false
end

function problems(files)
    files = collect(files)
    local providers = provided(files)
    local found = {}
    local seen = {}
    for _, file in ipairs(files) do
        local data = macho.read(file)
        for _, image in ipairs(macho.images(data)) do
            for index, name in ipairs(image.libraries) do
                local matches = candidates(providers, name, image.architecture)
                if differs(matches) then
                    -- two libraries of the set answer to one name with different versions: the set does not say which one is meant
                    local key = table.concat({file, image.architecture or "", name, "ambiguous"}, "\0")
                    if not seen[key] then
                        seen[key] = true
                        local which = {}
                        for _, provider in ipairs(matches) do
                            table.insert(which, string.format("%s (%s)", provider.file, macho.version_text(provider.compatibility)))
                        end
                        table.insert(found, string.format("%s (%s) requires %s, and the set holds several libraries of that name with different compatibility versions, so the set is ambiguous: %s",
                            path.filename(file), image.architecture or "unknown", name, table.concat(which, ", ")))
                    end
                else
                    local required = image.library_versions[index] and image.library_versions[index].compatibility or 0
                    for _, provider in ipairs(matches) do
                        if required > provider.compatibility then
                            local key = table.concat({file, image.architecture or "", name, tostring(required), provider.file}, "\0")
                            if not seen[key] then
                                seen[key] = true
                                table.insert(found, string.format("%s (%s) requires %s compatibility version %s, but %s provides %s",
                                    path.filename(file), image.architecture or "unknown", name,
                                    macho.version_text(required), path.filename(provider.file), macho.version_text(provider.compatibility)))
                            end
                        end
                    end
                end
            end
        end
    end
    byteorder.sort(found)
    return found
end

function check(paths)
    local found = problems(paths)
    if #found > 0 then
        raise("libraries require a newer compatibility version than another library in the set provides:\n  " .. table.concat(found, "\n  "))
    end
end
