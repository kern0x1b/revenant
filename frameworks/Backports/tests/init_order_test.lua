local macho = import("@addon.revenant.apple.macho", {anonymous = true})
local workspace = import("@addon.revenant.workspace", {anonymous = true})

local ATTACH = "_revenant_backports_attach"
local LOAD = "_revenant_backports_load"
local STUB = "^_revenant_stub_"
local USAGE = "usage: ./xmakew l -P . frameworks/Backports/tests/init_order_test.lua check FOLDER"

function describe(data, found)
    local description = {categories = false, stubs = false, unreadable = not found.symtab}
    local initialisers = {}
    local width, layout = 4, "<I4"
    if found.wide then
        width, layout = 8, "<I8"
    end
    for _, section in ipairs(found.sections) do
        if section.name == "__port_catlist" and section.size > 0 then
            description.categories = true
        elseif section.name == "__mod_init_func" then
            description.initialisers = found.base + section.offset
            for offset = 0, section.size - width, width do
                table.insert(initialisers, string.unpack(layout, data, description.initialisers + offset + 1) & ~1)
            end
        end
    end
    local function position(symbol)
        local address = macho.symbol(data, found, symbol)
        if address then
            for index, initialiser in ipairs(initialisers) do
                if initialiser == address & ~1 then
                    return index
                end
            end
        end
    end
    description.attach = position(ATTACH)
    description.load = position(LOAD)
    for _, entries in pairs(macho.code_symbols(data, found)) do
        for _, entry in ipairs(entries) do
            if entry.name:find(STUB) then
                description.stubs = true
            end
        end
    end
    return description
end

function problems(name, description)
    local found = {}
    if description.unreadable then
        return {name .. ": it has no symbol table, so neither its initialisers nor its stubs can be read"}
    end
    if description.categories and not description.attach then
        table.insert(found, name .. ": it has categories of its own and revenant_backports_attach is not among its initialisers, so they are never added")
    end
    if description.stubs and not description.load then
        table.insert(found, name .. ": it has stubs and revenant_backports_load is not among its initialisers, so they are never registered")
    end
    if description.attach and description.load and description.attach > description.load then
        table.insert(found, string.format("%s: revenant_backports_load (initialiser %d) runs before revenant_backports_attach (initialiser %d), so a stub would take the place of a member the library implements in a category",
            name, description.load, description.attach))
    end
    return found
end

local function check(folder)
    local libraries = os.files(path.join(folder, "*.dylib"))
    table.sort(libraries)
    local checked, failures = 0, {}
    for _, library in ipairs(libraries) do
        local data = macho.read(library)
        local both = false
        for _, found in ipairs(macho.images(data)) do
            local description = describe(data, found)
            local wrong = problems(path.filename(library), description)
            if description.attach and description.load then
                both = true
            end
            table.join2(failures, wrong)
        end
        if both then
            checked = checked + 1
        end
    end
    for _, failure in ipairs(failures) do
        print(failure)
    end
    if #failures > 0 then
        raise("init order: %d problem(s) in %s", #failures, folder)
    end
    if checked == 0 then
        raise("init order: no library in %s has both initialisers; a check that reads nothing would pass for every library", folder)
    end
    print(string.format("init order: revenant_backports_attach runs before revenant_backports_load in %d of %d libraries; none is out of order", checked, #libraries))
end

function main(command, folder)
    if command ~= "check" or not folder then
        raise(USAGE)
    end
    check(folder)
end
