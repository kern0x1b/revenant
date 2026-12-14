import("core.base.json")
import("core.project.config")
import("core.project.depend")
import("core.project.project")
import("objc")
import("dyld")
import("firmware_pins")

function rootfs(package)
    local folder = path.join(package:installdir(), "rootfs")
    if not os.isfile(path.join(folder, "System", "Library", "CoreServices", "SystemVersion.plist")) then
        raise("the %s %s package holds no root filesystem at %s; configure again and xmake installs it", package:name(), package:version_str(), folder)
    end
    return folder
end

function required(architecture, release)
    local alias = firmware_pins.firmware_alias(architecture, release)
    local package = project.required_package(alias)
    if not package then
        if not firmware_pins.pinned_firmware(architecture, release) then
            raise("no %s firmware of iOS %s is pinned in toolchain/modules/revenant/apple/firmware_pins.lua; add one there and in packages/i/iphoneos-firmware", architecture, release)
        end
        raise("the project requires no %s; require_firmware(\"%s\", \"%s\") from toolchain/modules/revenant/apple/firmware_pins.lua requires it", alias, architecture, release)
    end
    return package
end

function cache_of(architecture, release)
    return shared_cache(rootfs(required(architecture, release)), architecture)
end

function system_version(folder, key)
    return os.iorunv("plutil", {"-extract", key, "raw", "-o", "-", path.join(folder, "System", "Library", "CoreServices", "SystemVersion.plist")}):trim()
end

function shared_cache(folder, architecture)
    local file = path.join(dyld.caches_folder(folder), "dyld_shared_cache_" .. architecture)
    if not os.isfile(file) then
        raise("the root filesystem at %s holds no %s shared cache at %s", folder, architecture, file)
    end
    return file
end

function kernelcache(package)
    local file = path.join(package:installdir(), "kernelcache")
    if not os.isfile(file) then
        raise("the %s %s package holds no kernelcache at %s", package:name(), package:version_str(), file)
    end
    return file
end

function classes(folder, architecture)
    local cachefile = shared_cache(folder, architecture)
    local output = path.join(config.builddir({absolute = true}), "firmware", hash.strhash128(folder), "classes_" .. architecture .. ".json")
    local readers = {path.join(os.scriptdir(), "objc.lua"), path.join(os.scriptdir(), "dyld.lua"), path.join(os.scriptdir(), "macho.lua")}
    depend.on_changed(function ()
        local found = {}
        for name, class in pairs(objc.inventory(cachefile).classes) do
            local function selectors(set)
                local names = {}
                for key in pairs(set) do
                    table.insert(names, key:sub(2))
                end
                table.sort(names)
                return names
            end
            found[name] = {superclass = class.superclass, image = class.image, instance = selectors(class.instance),
                           class = selectors(class.class), protocols = table.orderkeys(class.protocols)}
        end
        os.mkdir(path.directory(output))
        json.savefile(output, {release = system_version(folder, "ProductVersion"), architecture = architecture, classes = found})
    end, {dependfile = output .. ".d", files = table.join(cachefile, readers), values = {architecture}, changed = not os.isfile(output)})
    return output
end
