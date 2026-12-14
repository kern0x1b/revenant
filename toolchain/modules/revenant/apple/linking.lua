import("macho")
local layout = import("device_layout", {anonymous = true})

local function environment(package, name)
    return table.wrap((package:envs() or {})[name])[1]
end

local function packages_of(target)
    local packages = target:pkgs()
    local ordered = {}
    for _, name in ipairs(table.orderkeys(packages)) do
        table.insert(ordered, packages[name])
    end
    return ordered
end

function link_first_libraries(target)
    local first = {}
    for _, package in ipairs(packages_of(target)) do
        if environment(package, "REVENANT_LINK_FIRST") then
            for _, name in ipairs(table.wrap(package:get("links"))) do
                first[name] = true
            end
        end
    end
    return table.orderkeys(first)
end

function link_orders(first, links)
    local leading = {}
    for _, name in ipairs(first) do
        leading[name] = true
    end
    local orders = {}
    for _, name in ipairs(first) do
        for _, other in ipairs(links) do
            if not leading[other] then
                table.insert(orders, {name, other})
            end
        end
    end
    return orders
end

function weak_frameworks(images)
    local names = {}
    for _, image in ipairs(images) do
        for index, library in ipairs(image.libraries) do
            local name = library:match("^/System/Library/Frameworks/([^/]+)%.framework/")
            if name and not image.library_strength[index] then
                names[name] = true
            end
        end
    end
    return table.orderkeys(names)
end

local function shared_names(package)
    local names = {}
    local value = environment(package, "REVENANT_SHARED_PACKAGE")
    for _, entry in ipairs(value and value:split(";") or {}) do
        table.insert(names, (entry:match("^([^=]+)")))
    end
    return names
end

function linked_images(target)
    local files = {}
    for _, package in ipairs(packages_of(target)) do
        for _, name in ipairs(shared_names(package)) do
            local folder = layout.within(path.join(package:installdir(), "share", "root"), layout.lib(name))
            for _, link in ipairs(table.wrap(package:get("links"))) do
                table.insert(files, path.join(folder, "lib" .. link .. ".dylib"))
            end
        end
    end
    for _, dependency in ipairs(target:orderdeps()) do
        if dependency:is_shared() then
            table.insert(files, dependency:targetfile())
        end
    end
    local images = {}
    for _, file in ipairs(files) do
        if os.isfile(file) then
            table.insert(images, macho.images(macho.read(file))[1])
        end
    end
    return images
end
