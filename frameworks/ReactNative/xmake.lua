local component = get_config("component") or ""
if component ~= "" and component ~= "ReactNative" then
    return
end

namespace("react-native", function ()
    includes(path.join(os.scriptdir(), "rules", "*", "xmake.lua"))
end)

if not is_plat("iphoneos") then
    if component == "" then
        add_requires("toolchain@ldid 2.1.5-procursus7+23.gaf86971", {alias = "ldid"})
        includes("tests/codegen")
    end
    return
end

includes("tests/packages")

local inputs = os.getenv("RN_INPUTS") or path.join(os.projectdir(), "build")
if component == "ReactNative" or os.isdir(os.getenv("RN_SRC") or path.join(inputs, "rn-src")) then
    if os.getenv("RN_DEPS_REPO") then
        add_requires("revenant@folly 2024.11.18.00", {alias = "folly"})
        add_requires("revenant@socketrocket 0.7.1", {alias = "socketrocket"})
    end
    if not (os.getenv("RN_DEPS_REPO") and os.getenv("RN_BACKPORTS")) then
        add_requires("revenant@backports", {alias = "backports"})
    end
    includes("src/core")
    includes("src/expo")
    includes("tests")
end
