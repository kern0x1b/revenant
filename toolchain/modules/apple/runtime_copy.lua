-- The runtime images an application's executables load, copied into the folder that becomes its Frameworks/.
--
-- `xmake lua runtime_copy.lua --output_path FOLDER --libraries FOLDER... --binary FILE...`, as an action of a build
-- runs it. What to copy is read from the load commands, of the binaries and then of what is copied. A name under the
-- phone's /usr/lib/ or /System/Library/, where the Backports are too, is the phone's and is not copied.

import("core.base.hashset")
import("apple.macho", {rootdir = path.join(os.scriptdir(), "..")})

local PHONE = {"/usr/lib/", "/System/Library/"}
local BUNDLED = {"@rpath/", "@executable_path/", "@loader_path/"}

local function prefix_of(name, prefixes)
    for _, prefix in ipairs(prefixes) do
        if name:startswith(prefix) then
            return prefix
        end
    end
end

local function parsed(arguments)
    local values = {["--output_path"] = {}, ["--libraries"] = {}, ["--binary"] = {}, ["--platform"] = {}}
    for index = 1, #arguments, 2 do
        local option, value = arguments[index], arguments[index + 1]
        if not values[option] or not value then
            raise("%s is not an option with a value that the copy of the runtime takes", option)
        end
        table.insert(values[option], value)
    end
    local output = values["--output_path"][1]
    if not output or #values["--binary"] == 0 then
        raise("the copy of the runtime needs --output_path and at least one --binary")
    end
    return output, values["--libraries"], values["--binary"]
end

local function load_commands(file)
    local names, identities = {}, {}
    for _, image in ipairs(macho.images(macho.read(file))) do
        table.join2(names, image.libraries)
        table.insert(identities, image.identity)
    end
    return names, identities
end

local function in_folders(folders, name)
    for _, folder in ipairs(folders) do
        local file = path.join(folder, name)
        if os.isfile(file) then
            return file
        end
    end
end

function main(...)
    local output, folders, binaries = parsed({...})
    os.mkdir(output)

    -- A binary of the application loads another one by its install name; rules_apple puts that one into the bundle.
    local own = hashset.new()
    local queue = {}
    for _, binary in ipairs(binaries) do
        local names, identities = load_commands(binary)
        for _, identity in ipairs(identities) do
            own:insert(identity)
        end
        table.insert(queue, {file = binary, names = names})
    end

    local copied = hashset.new()
    local index = 1
    while index <= #queue do
        local loader = queue[index]
        index = index + 1
        for _, name in ipairs(loader.names) do
            if not prefix_of(name, PHONE) and not own:has(name) then
                local prefix = prefix_of(name, BUNDLED)
                local relative = prefix and name:sub(#prefix + 1)
                local source = prefix == "@rpath/" and in_folders(folders, relative)
                if source then
                    if not copied:has(relative) then
                        copied:insert(relative)
                        local target = path.join(output, relative)
                        os.cp(source, target)
                        table.insert(queue, {file = target, names = load_commands(target)})
                    end
                elseif not (relative and relative:find(".framework/", 1, true)) then
                    -- A framework of the application is bundled by rules_apple's own copy of frameworks.
                    raise("%s loads %s, which is neither the phone's nor in %s", loader.file, name, table.concat(folders, " or "))
                end
            end
        end
    end
end
