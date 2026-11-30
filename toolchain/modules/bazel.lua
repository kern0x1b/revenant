function startup_options(output_user_root)
    return {"--nohome_rc", "--nosystem_rc", "--output_user_root=" .. output_user_root}
end

-- The canonical repository of a module is its name alone for a well-known one (platforms), else its name and a plus,
-- followed by the version only under a multiple version override. An extension's repository has a second plus.
local function is_module(canonical, module)
    if canonical == module then
        return true
    end
    if canonical:sub(1, #module + 1) ~= module .. "+" then
        return false
    end
    local rest = canonical:sub(#module + 2)
    return rest == "" or (rest:find("^%d") ~= nil and not rest:find("+", 1, true))
end

-- The names the root module gives the modules, from `bazel mod dump_repo_mapping ""`. No name is guessed.
function repository_names(mapping, modules)
    local names = {}
    local absent = {}
    for _, module in ipairs(modules) do
        for apparent, canonical in pairs(mapping) do
            if apparent ~= "" and is_module(canonical, module) and (not names[module] or apparent < names[module]) then
                names[module] = apparent
            end
        end
        if not names[module] then
            table.insert(absent, module)
        end
    end
    return names, absent
end
