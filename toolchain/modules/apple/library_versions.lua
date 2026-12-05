-- Checks a set of Mach-O dylibs: no library in the set may require from another library in the set a higher
-- compatibility version than that one provides. A dependency outside the set is not checked. The set is run by
-- toolchain/tools/library_versions.lua on a list of files or folders.

import("macho", {rootdir = os.scriptdir()})
import("byteorder", {rootdir = path.join(os.scriptdir(), "..")})

function collect(paths)
    local files = {}
    for _, entry in ipairs(table.wrap(paths)) do
        if os.isdir(entry) then
            table.join2(files, os.files(path.join(entry, "**.dylib")))
        elseif os.isfile(entry) then
            table.insert(files, entry)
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

function provided(files)
    local found = {}
    for _, file in ipairs(files) do
        local data = macho.read(file)
        for _, image in ipairs(macho.images(data)) do
            if image.identity then
                -- a library is named by its install name, which may be absolute, while a requirer names it as @rpath/<leaf>
                local leaf = path.filename(image.identity)
                found[leaf] = found[leaf] or {}
                table.insert(found[leaf], {
                    file = file,
                    identity = image.identity,
                    compatibility = image.compatibility_version or 0,
                    architecture = image.architecture
                })
            end
        end
    end
    return found
end

function problems(files)
    files = collect(files)
    local has = provided(files)
    local found = {}
    local seen = {}
    for _, file in ipairs(files) do
        local data = macho.read(file)
        for _, image in ipairs(macho.images(data)) do
            for index, name in ipairs(image.libraries) do
                local providers = has[path.filename(name)]
                if providers then
                    local required = image.library_versions[index] and image.library_versions[index].compatibility or 0
                    for _, provider in ipairs(providers) do
                        -- a fat library holds one slice per architecture, and a slice links the slice of its own architecture
                        if provider.architecture == image.architecture and required > provider.compatibility then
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
