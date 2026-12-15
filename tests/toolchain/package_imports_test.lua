function failures(opt)
    local found = {}
    local repository = path.absolute(os.projectdir())
    local recipes = os.files(path.join(repository, "packages", "*", "*", "xmake.lua"))
    for _, recipe in ipairs(recipes) do
        local text = io.readfile(recipe)
        local name = path.relative(recipe, repository)
        for module in text:gmatch('import%("revenant%.[%w_.]+"') do
            table.insert(found, name .. " imports " .. module .. " by its bare name: a package's install sees the toolchain's modules only through @addon.toolchain")
        end
        for module in text:gmatch('import%("@addon%.toolchain%.([%w_.]+)"') do
            local file = path.join(opt.toolchain, "modules", module:gsub("%.", "/") .. ".lua")
            if not os.isfile(file) then
                table.insert(found, name .. " imports @addon.toolchain." .. module .. ", which the pinned toolchain does not have")
            end
        end
    end
    return found
end
