local DEVICE = os.scriptdir()

target("revenant-unlock")
    add_rules("revenant::daemon")
    add_files(path.join(DEVICE, "revenant-unlock.m"), path.join(DEVICE, "hid.m"))
    add_includedirs(DEVICE)
    add_frameworks("CoreFoundation", "CoreGraphics", "Foundation", "UIKit")
    add_syslinks("objc")
