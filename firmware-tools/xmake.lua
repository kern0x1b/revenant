set_project("firmware-tools")
set_xmakever("3.1.3")
add_rules("mode.release", "mode.debug")
set_defaultmode("release")

target("revenant-firmware")
    set_kind("binary")
    add_files("src/revenant-firmware.swift")
