includes("../../../packages/e/emulator/port/sources.lua")

add_requires("revenant@emulator", {alias = "emulator", configs = requirement_configs(path.join(os.scriptdir(), "../../.."))})
add_requires("revenant@swiftshader", {alias = "swiftshader"})
add_requires("revenant@emulator-guest", {alias = "emulator-guest"})

option("emulate_firmware", {showmenu = true, description = "The iphoneos-firmware package the emulator boots, as release+device, e.g. 6.1.3+iPhone4.1 (default: the firmware pinned for the architecture and apple_minimum)."})
includes(path.join(os.scriptdir(), "..", "..", "modules", "revenant", "apple", "firmware_pins.lua"))
local emulated = get_config("emulate_firmware") or (get_config("arch") and get_config("apple_minimum") and pinned_firmware(get_config("arch"), get_config("apple_minimum")))
if emulated then
    add_requires("revenant@iphoneos-firmware " .. emulated, {alias = "emulated-firmware", host = true})
end
