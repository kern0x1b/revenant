import("bundle")
import("byteorder", {rootdir = path.join(os.scriptdir(), ".."), anonymous = true})
import("shared_runtime")

-- The key of a shared package: its own build hash and the build hash of each dependency, in package:deps(). A
-- dependency's configuration reaches the package's name through the dependency's build hash, so a changed
-- dependency gives a new name. xmake 3.1.3 does not fold the dependencies into a package's own build hash.
function key_of(package)
    local parts = {}
    for name, dependency in pairs(package:deps() or {}) do
        table.insert(parts, name .. "=" .. dependency:buildhash())
    end
    byteorder.sort(parts)
    return hash.strhash128(table.concat(table.join({package:buildhash()}, parts), ";"))
end

function publish(package, opt)
    local key = key_of(package)
    local name = shared_runtime.package_name(opt.kind, key)
    local folder = shared_runtime.folder_of(name)
    local leaf = path.filename(opt.library)
    bundle.retarget({opt.library}, {[opt.library] = folder .. "/" .. leaf}, {home = folder .. "/"})
    local needed_key = key_of(opt.needs.package)
    local needed = shared_runtime.package_name(opt.needs.kind, needed_key)
    shared_runtime.stage({packages = {{name = name, version = shared_runtime.package_version(key),
                                       title = opt.title .. " " .. key:sub(1, 8), description = opt.description,
                                       depends = {string.format("%s (= %s)", needed, shared_runtime.package_version(needed_key))},
                                       libraries = {}, extra = {{source = opt.library, leaf = leaf}}}},
                          root = path.join(package:installdir("share"), "root"),
                          metadata = path.join(package:installdir("share"), "shared-packages"), strip = {"-x"}})
    package:setenv("REVENANT_SHARED_PACKAGE", name .. "=" .. needed)
end
