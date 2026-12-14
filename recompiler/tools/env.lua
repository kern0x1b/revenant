import("core.project.config")
import("core.project.project")

local function installdir(name)
    local instance = project.required_package(name)
    local dir = instance and instance:installdir()
    if not dir or not os.isdir(dir) then
        raise("the package %s is not installed for this configuration: configure the host first (xmake f -y)", name)
    end
    return dir, instance
end

local function targetfile(name)
    local target = project.target(name)
    if not target then
        raise("no target %s: configure revenant for the host (xmake f -y), not for iphoneos", name)
    end
    local file = path.absolute(target:targetfile(), os.projectdir())
    if not os.isfile(file) then
        raise("%s is not built: xmake build xlate xlgen", file)
    end
    local sources = {}
    for _, source in ipairs(target:sourcefiles()) do
        table.insert(sources, path.absolute(source, os.projectdir()))
    end
    if name == "xlate" then
        table.join2(sources, os.files(path.join(os.projectdir(), "recompiler", "src", "xlate", "*.h")))
    end
    local newer = import("fresh", {rootdir = os.scriptdir(), anonymous = true}).newer_source(file, sources)
    if newer then
        raise("%s is older than %s: xmake build xlate xlgen, the translation would run with a tool that lacks the change", file, newer)
    end
    return file
end

-- The oldest iOS the armv7 guest binaries are built for and the version they declare: the one place it is named.
local ARMV7_MINIMUM = "6.0"

function armv7_minimum()
    return ARMV7_MINIMUM
end

function armv7_triple()
    return "armv7-apple-ios" .. ARMV7_MINIMUM
end

local LIFTED_MODES = {
    arm = {"-marm"},
    thumb = {"-mthumb"},
}

function lifted_mode(requested)
    local mode = requested
    if mode == nil or mode == "" then
        mode = "thumb"
    end
    if not LIFTED_MODES[mode] then
        raise("XL_LIFTED_MODE is %s, it must be arm or thumb", mode)
    end
    return mode
end

function lifted_flags(mode, flags)
    local result = {}
    for _, flag in ipairs(flags or {}) do
        if flag ~= "-marm" and flag ~= "-mthumb" then
            table.insert(result, flag)
        end
    end
    for _, flag in ipairs(LIFTED_MODES[lifted_mode(mode)]) do
        table.insert(result, flag)
    end
    return result
end

function sorted(list)
    import("revenant.byteorder", {anonymous = true}).sort(list)
    return list
end

function main()
    if _g.env then
        return _g.env
    end
    if not config.get("plat") then
        config.load()
    end
    local root = os.projectdir()
    local firmware = import("revenant.apple.firmware", {anonymous = true})
    local llvm = installdir("llvm")
    local resources = os.dirs(path.join(llvm, "lib", "clang", "*"))
    if #resources ~= 1 then
        raise("the llvm package holds %d clang resource directories under %s, not one", #resources, path.join(llvm, "lib", "clang"))
    end
    local sdks = os.dirs(path.join(installdir("iphoneos-sdk"), "Developer.app", "Contents", "Developer", "Platforms", "iPhoneOS.platform", "Developer", "SDKs", "iPhoneOS*.sdk"))
    if #sdks ~= 1 then
        raise("the iphoneos-sdk package holds %d SDKs, not one", #sdks)
    end
    local env = {
        root = root,
        recompiler = path.join(root, "recompiler"),
        builddir = path.absolute(config.builddir(), root),
        xlate = targetfile("xlate"),
        xlgen = targetfile("xlgen"),
        llvm = llvm,
        farmdec = installdir("farmdec"),
        llvmbin = path.join(llvm, "bin"),
        resourcedir = resources[1],
        sdk = sdks[1],
        ld = path.join(installdir("ld64"), "bin", "ld"),
        ldid = path.join(installdir("ldid"), "bin", "ldid"),
        blocks = path.join(installdir("blocksruntime"), "src"),
        cache = firmware.cache_of("armv7", "6.0"),
        classes = firmware.classes(firmware.rootfs(firmware.required("armv7", "6.0")), "armv7")
    }
    _g.env = env
    return env
end
