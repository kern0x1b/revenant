includes(path.join(os.scriptdir(), "..", "..", "modules", "revenant", "apple", "sdk.lua"))
local named = get_config("apple_sdk") or ""
local sdk = {name = "iphoneos-sdk", version = named ~= "" and named or apple_sdk_release()}
for _, name in ipairs({"apple-compat", "activitykit", "appintents", "authenticationservices", "backports", "cloudkit", "createml", "cryptokit", "iosurface", "musickit", "network", "realityfoundation", "realitykit", "spatial", "storekit", "swift-crypto", "swift-data", "swift-embedded", "swiftui", "tipkit", "translation", "uniformtypeidentifiers", "weatherkit", "widgetkit"}) do
    add_requireconfs(name, {configs = {apple_sdk = sdk.version}})
    add_requireconfs("**." .. name, {configs = {apple_sdk = sdk.version}})
end
local ld64 = {name = "ld64", version = "956.6"}
local ldid = {name = "ldid", version = "2.1.5-procursus7+23.gaf86971"}
local llvm = {name = "llvm", version = "23.1.3"}

local compat_only = get_config("apple_compat_only")
for _, tool in ipairs(compat_only and {sdk, ld64, llvm} or {sdk, ld64, ldid, llvm}) do
    add_requires("revenant@" .. tool.name .. " " .. tool.version, {alias = tool.name, host = tool == ldid})
end

add_requireconfs("**.iphoneos-sdk", {override = true, version = sdk.version})

includes(path.join(os.scriptdir(), "..", "..", "modules", "revenant", "apple", "requirements.lua"))
-- strip runs on this machine, as ldid does, and strips every image of the build. The apple-ios toolchain names it as its strip
-- tool when it loads, so every project with this toolchain requires it, the nested apple-compat project included.
add_requires("revenant@cctools-strip 1030.6.3", {alias = "strip", host = true, system = false})
if not compat_only then
    if backports_package_required(get_config("component"), os.getenv("REVENANT_BACKPORTS_LIBRARIES")) then
        add_requires("revenant@backports", {alias = "backports"})
    end
end

add_requireconfs("**.m4", {system = false})
add_requireconfs("**.pkgconf", {system = false})

local minimum = get_config("apple_minimum")

includes(path.join(os.scriptdir(), "..", "..", "modules", "revenant", "apple", "slices.lua"))
if minimum then
    local declared = minimum
    local other
    minimum, other = slice_minimum(get_config("arch"), declared, os.getenv("REVENANT_SLICES"))
    if minimum ~= declared then
        print("note: the %s slice is built for iOS %s, the first release an %s device runs; apple_minimum %s holds for the %s slice", get_config("arch"), minimum, get_config("arch"), declared, other)
    end
end

includes(path.join(os.scriptdir(), "..", "..", "modules", "revenant", "apple", "firmware_pins.lua"))
if minimum and not compat_only then
    require_firmware(get_config("arch"), minimum)
end

if minimum then
    local toolchain = string.format("revenant::apple-ios[minimum=%s,sdk=%s,ld64=%s,llvm=%s,optimize=packages]", minimum, sdk.version, ld64.version, llvm.version)
    add_requireconfs("*|" .. sdk.name .. "|" .. ld64.name .. "|" .. ldid.name .. "|" .. llvm.name .. "|firmware-tools|iphoneos-firmware|emulator|swiftshader|libplist|openssl-host", {configs = {toolchains = toolchain}})
end
