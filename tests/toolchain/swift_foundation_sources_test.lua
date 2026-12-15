local RECIPES = {
    {name = "swift-collections", paths = {"CMakeLists.txt", "Package.swift"}},
    {name = "swift-foundation-icu", paths = {"CMakeLists.txt"}},
    {name = "swift-syntax", paths = {"CMakeLists.txt", "Sources/SwiftSyntax"}},
    {name = "swift-foundation", paths = {"CMakeLists.txt", "Sources/FoundationEssentials/CMakeLists.txt",
                                          "Sources/FoundationInternationalization/CMakeLists.txt", "Sources/FoundationMacros/CMakeLists.txt",
                                          "Sources/FoundationEssentials/Data/Representations/Data+LegacyRepresentation.swift"}},
}

function failures(opt)
    local found = {}
    local repository = path.absolute(os.projectdir())
    for _, recipe in ipairs(RECIPES) do
        local text = io.readfile(path.join(repository, "packages", "s", recipe.name, "xmake.lua"))
        local repo, commit = text:match("add_urls%(\"https://github%.com/([%w%-]+/[%w%-]+)/archive/(%x+)%.tar%.gz\"")
        if not commit or #commit ~= 40 then
            table.insert(found, recipe.name .. " pins no full commit in its add_urls")
        else
            for _, entry in ipairs(recipe.paths) do
                local ok = try { function ()
                    os.iorunv("gh", {"api", "repos/" .. repo .. "/contents/" .. entry .. "?ref=" .. commit})
                    return true
                end }
                if not ok then
                    table.insert(found, recipe.name .. " reads " .. entry .. " from " .. repo .. " at " .. commit .. ", and that path is missing or cannot be checked")
                end
            end
        end
    end
    return found
end
