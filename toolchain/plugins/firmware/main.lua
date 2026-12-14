import("core.base.option")
import("core.project.config")

function main()
    local firmware = import("revenant.apple.firmware", {anonymous = true})
    local dyld = import("revenant.apple.dyld", {anonymous = true})
    local action = option.get("action")
    if action ~= "classes" and action ~= "extract" then
        raise("xmake firmware takes classes or extract, not %s", tostring(action))
    end
    config.load()
    local release = option.get("release") or raise("xmake firmware %s needs the release", action)
    local architecture = option.get("arch") or config.get("arch") or raise("xmake firmware %s needs --arch or a configured architecture", action)
    local rootfs = firmware.rootfs(firmware.required(architecture, release))
    if action == "classes" then
        cprint("${bright}%s${clear}: the Objective-C classes of iOS %s for %s", firmware.classes(rootfs, architecture), release, architecture)
        return
    end
    local cachefile = firmware.shared_cache(rootfs, architecture)
    local library = option.get("library") or raise("xmake firmware extract needs --library=INSTALL, e.g. --library=UIKit")
    local output = option.get("output") or path.join(config.builddir({absolute = true}), "firmware", path.filename(library))
    local taken = dyld.extract(cachefile, library, output)
    cprint("${bright}%s${clear}: %s of iOS %s, %d segments, %d symbols of which %d are its own, %d pointers to rebase, %.1f MB",
           output, taken.install, release, #taken.segments, taken.symbols, taken.locals, taken.pointers, taken.size / 1048576)
    if taken.slide_info then
        cprint("${color.warning}note:${clear} the cache says where its pointers are in slide info version %d, which this extraction does not read, so the library carries no rebase opcodes: it is for reading, not for loading", taken.slide_info)
    end
end
