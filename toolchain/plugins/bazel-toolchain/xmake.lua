task("bazel-toolchain")
    set_category("plugin")
    on_run("main")
    set_menu {
        usage = "xmake bazel-toolchain [--platform=REQUIRES] [--platform-libraries=NAMES] [--metal-translator=REQUIRES] DIRECTORY WORKSPACE",
        description = "Write a Bazel toolchain repository and rc file for armv7 iOS 6, for the application in WORKSPACE.",
        options = {
            {nil, "platform", "kv", "revenant@backports", "The requirement of the package of the platform libraries every image links, written as the alias platform."},
            {nil, "platform-libraries", "kv", "", "The libraries config of the platform package, comma separated; empty takes the package's own."},
            {nil, "metal-translator", "kv", "revenant@air2es", "The requirement of the Metal translator, written as the alias metal-translator; it is required only when REVENANT_METAL_TOOLCHAIN_DMG names the Metal toolchain image."},
            {nil, "directory", "v", nil, "Where the repository, the rc file and the projects they are read from are written."},
            {nil, "workspace", "v", nil, "The application's Bazel workspace, which is read and not changed."}
        }
    }
