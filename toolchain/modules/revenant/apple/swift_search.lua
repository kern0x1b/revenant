function search_flags(target)
    local modules, plugins = {}, {}
    for _, dependency in ipairs(target:orderpkgs()) do
        for _, folder in ipairs(table.wrap((dependency:envs() or {}).REVENANT_SWIFT_MODULES)) do
            table.join2(modules, {"-I", folder})
        end
        for _, folder in ipairs(table.wrap((dependency:envs() or {}).REVENANT_SWIFT_PLUGINS)) do
            table.join2(plugins, {"-plugin-path", folder})
        end
    end
    return modules, plugins
end
