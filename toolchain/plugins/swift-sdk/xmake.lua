task("swift-sdk")
    set_category("plugin")
    on_run("main")
    set_menu {
        usage = "xmake swift-sdk [--packages=NAMES] DIRECTORY",
        description = "Write a Swift SDK bundle for armv7 iOS 6, which swift build takes with --swift-sdk.",
        options = {
            {nil, "directory", "v", nil, "Where the bundle and the project it is read from are written."},
            {nil, "packages", "kv", "", "The packages of the project the bundle links, comma separated, such as backports: each must be required by the project."}
        }
    }
