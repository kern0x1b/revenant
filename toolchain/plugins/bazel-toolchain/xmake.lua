task("bazel-toolchain")
    set_category("plugin")
    on_run("main")
    set_menu {
        usage = "xmake bazel-toolchain DIRECTORY WORKSPACE",
        description = "Write a Bazel toolchain repository and rc file for armv7 iOS 6, for the application in WORKSPACE.",
        options = {
            {nil, "directory", "v", nil, "Where the repository, the rc file and the projects they are read from are written."},
            {nil, "workspace", "v", nil, "The application's Bazel workspace, which is read and not changed."}
        }
    }
