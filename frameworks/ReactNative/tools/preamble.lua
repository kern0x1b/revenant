function lines(root)
    return {
        string.format('add_repositories("revenant %s")', root),
        'set_config("apple_minimum", "6.0")',
        string.format("includes(%q)", path.join(root, "pin.lua")),
    }
end
