function failures(opt)
    local found = {}
    local root = path.absolute(os.projectdir())
    local package = path.join(root, "packages", "s", "swift-runtime")
    local text = io.readfile(path.join(package, "xmake.lua"))
    local sources = import("sources", {rootdir = package, anonymous = true})

    local pins = {
        fork = text:match('add_urls%("https://github%.com/revenant%-ios/swift/archive/(%x+)%.tar%.gz"'),
        overlays = text:match('add_resources%("6%.4%.0", "overlays", "https://github%.com/revenant%-ios/swift/archive/(%x+)%.tar%.gz"'),
        uikit = text:match('add_resources%("6%.4%.0", "uikit", "https://github%.com/revenant%-ios/swift/archive/(%x+)%.tar%.gz"'),
    }

    for _, tree in ipairs({"fork", "overlays", "uikit"}) do
        local commit = pins[tree]
        if not commit then
            table.insert(found, "swift-runtime pins no " .. tree .. " commit in its recipe")
        else
            for _, entry in ipairs(sources[tree]()) do
                local ok = try { function ()
                    os.iorunv("gh", {"api", "repos/revenant-ios/swift/contents/" .. entry .. "?ref=" .. commit})
                    return true
                end }
                if not ok then
                    table.insert(found, "swift-runtime reads " .. entry .. " from its " .. tree .. " tree at " .. commit .. ", and that path is missing or cannot be checked")
                end
            end
        end
    end
    return found
end
