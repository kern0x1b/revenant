local layout = import("device_layout", {anonymous = true})

local function embeddable(package)
    return table.wrap((package:envs() or {}).REVENANT_EMBEDDABLE)[1] ~= nil
end

function libraries(target, all, aliases)
    for _, alias in ipairs(aliases) do
        local package = target:pkg(alias)
        if not package or not embeddable(package) then
            raise("target(%s) names revenant.embed %s, which the target does not require as a package an application can carry", target:name(), alias)
        end
    end
    local embedded, taken = {}, {}
    for _, package in ipairs(all) do
        if table.contains(aliases, package.alias) then
            taken[package.name] = true
            for _, file in ipairs(os.files(path.join(layout.within(package.root, layout.lib(package.name)), "*.dylib"))) do
                table.insert(embedded, {name = path.filename(file), source = file, package = package.alias})
            end
        end
    end
    for _, package in ipairs(all) do
        if not taken[package.name] and package.needs and taken[package.needs] then
            raise("revenant.embed carries %s, and %s stays on the device and is linked against it: carry both, or a process loads two copies", package.needs, package.name)
        end
    end
    return embedded, taken
end
