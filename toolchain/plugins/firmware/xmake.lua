task("firmware")
    set_category("plugin")
    on_run("main")
    set_menu {
        usage = "xmake firmware [--arch=ARCH] classes RELEASE | xmake firmware [--arch=ARCH] --library=INSTALL extract RELEASE",
        description = "Read the iphoneos-firmware package the project pins for an architecture and release: write its Objective-C class inventory, or take one library out of its shared cache to read.",
        options = {
            {"a", "arch", "kv", nil, "The architecture of the shared cache: armv7, armv7s or arm64 (default: the configured one)."},
            {"o", "output", "kv", nil, "Where extract writes the library (default: the firmware folder of the build directory)."},
            {"l", "library", "kv", nil, "The library extract takes out of the shared cache, by install name or by file name, e.g. /System/Library/Frameworks/UIKit.framework/UIKit or UIKit."},
            {nil, "action", "v", nil, "classes or extract."},
            {nil, "release", "v", nil, "The release; the earliest pinned firmware of the architecture not older than it is read."}
        }
    }
