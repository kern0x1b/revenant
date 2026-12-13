includes(path.join(os.scriptdir(), "..", "..", "modules", "launch.lua"))
local problem = launch_problem({checkout = path.normalize(path.absolute(path.join(os.scriptdir(), "..", "..", ".."))), store = os.getenv("REVENANT_STORE"),
                                globaldir = os.getenv("XMAKE_GLOBALDIR"), ceilings = os.getenv("GIT_CEILING_DIRECTORIES")})
if problem then
    printf("error: %s\n", problem)
    start_the_build_with_the_xmakew_of_the_revenant_checkout_named_above()
end
includes(path.join(os.scriptdir(), "..", "..", "modules", "apple", "sdk.lua"))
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

includes(path.join(os.scriptdir(), "..", "..", "modules", "apple", "requirements.lua"))
if not compat_only then
    -- strip runs on this machine, as ldid does, and strips every image of the build.
    add_requires("revenant@cctools-strip 1030.6.3", {alias = "strip", host = true, system = false})
    add_requires("revenant@firmware-tools", {alias = "firmware-tools"})
    if backports_package_required(get_config("component"), os.getenv("REVENANT_BACKPORTS_LIBRARIES")) then
        add_requires("revenant@backports", {alias = "backports"})
    end
end

-- How the Swift runtime and libc++ ship is the platform's decision, as it is for libSystem: every iphoneos project that
-- loads this include gets the same packages, so a dependent never sees two configurations of one of them in one store folder.
add_requireconfs("swift-runtime", {configs = {shared = true}})
add_requireconfs("**.swift-runtime", {configs = {shared = true}})
add_requireconfs("libcxx", {configs = {packaged = true}})
add_requireconfs("**.libcxx", {configs = {packaged = true}})

add_requireconfs("**.m4", {system = false})
add_requireconfs("**.pkgconf", {system = false})

local minimum = get_config("apple_minimum")

includes(path.join(os.scriptdir(), "..", "..", "modules", "apple", "slices.lua"))
if minimum then
    local declared = minimum
    local other
    minimum, other = slice_minimum(get_config("arch"), declared, os.getenv("REVENANT_SLICES"))
    if minimum ~= declared then
        print("note: the %s slice is built for iOS %s, the first release an %s device runs; apple_minimum %s holds for the %s slice", get_config("arch"), minimum, get_config("arch"), declared, other)
    end
end

if minimum then
    local root = path.join(os.scriptdir(), "..", "..")
    local digests = {}
    for _, file in ipairs({"toolchains/apple-ios/xmake.lua", "modules/apple/architectures.lua", "modules/apple/cmake.lua", "modules/apple/sources.lua", "modules/apple/deps.lua", "modules/apple/swift.lua"}) do
        table.insert(digests, file .. "=" .. hash.sha256(path.join(root, file)))
    end
    local toolchain = string.format("apple-ios[minimum=%s,sdk=%s,ld64=%s,llvm=%s,optimize=packages,flags=%s]", minimum, sdk.version, ld64.version, llvm.version, hash.strhash128(table.concat(digests, ";")))
    -- The packages that build for the device are built with this toolchain. A host project (the macosx test
    -- project) uses the same tools as plain packages: a toolchains config on them makes xmake load this toolchain
    -- for each one (package:toolchains()), and configure then installs none of them. So the config goes to iphoneos only.
    if is_plat("iphoneos") then
        add_requireconfs("*|" .. sdk.name .. "|" .. ld64.name .. "|" .. ldid.name .. "|" .. llvm.name .. "|firmware-tools|emulator|swiftshader|libplist|openssl-host", {configs = {toolchains = toolchain}})
    end
end
