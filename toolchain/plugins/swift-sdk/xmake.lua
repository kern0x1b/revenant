task("swift-sdk")
    set_category("plugin")
    on_run("main")
    set_menu {
        usage = "xmake swift-sdk DIRECTORY",
        description = "Write a Swift SDK bundle for armv7 iOS 6, which swift build takes with --swift-sdk.",
        options = {
            {nil, "directory", "v", nil, "Where the bundle and the project it is read from are written."}
        }
    }
