function lines(root)
    return {
        string.format('add_repositories("revenant %s")', root),
        string.format("includes(%q)", path.join(root, "toolchain")),
        'set_config("apple_minimum", "6.0")',
        string.format("includes(%q)", path.join(root, "toolchain", "includes", "apple-ios")),
    }
end
