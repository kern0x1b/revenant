import("byteorder", {rootdir = os.scriptdir()})

function dependency_flags(dep)
    local fetched = dep:fetch()
    local root = dep:installdir()
    return {
        includedirs = table.wrap(fetched and (fetched.includedirs or fetched.sysincludedirs) or path.join(root, "include")),
        defines = table.wrap(fetched and fetched.defines or dep:get("defines")),
        linkdirs = table.wrap(fetched and fetched.linkdirs or path.join(root, "lib")),
        links = table.wrap(fetched and fetched.links or dep:get("links"))
    }
end

-- The folder a recipe without a download generates and builds in. xmake removes it when the install succeeds
-- (cleanable_sourcedir). A failed install keeps it, and the folder is named by the build hash, so the next attempt of
-- the same build works in it again and failed attempts do not pile up; the install lock of the build hash keeps two
-- processes out of it.
function build_folder(package)
    local folder = path.absolute("build_" .. package:buildhash())
    package:data_set("cleanable_sourcedir", folder)
    return folder
end

-- xmake unpacks a resource beside its archive in the cache folder, where it
-- stays; moved into the build tree it goes when xmake removes that tree, and
-- the next install unpacks it from the archive again
function take_resource(package, name)
    local folder = path.absolute(path.join(package:builddir(), name))
    os.mkdir(path.directory(folder))
    os.mv(package:resourcedir(name), folder)
    return folder
end

-- Moves the one root folder of a resource's archive to `folder`, where a build
-- looks for that source tree
function place_resource(package, name, folder)
    local roots = os.dirs(path.join(package:resourcedir(name), "*"))
    assert(#roots == 1, "the archive of the resource %s does not unpack into one folder", name)
    os.tryrm(folder)
    os.mkdir(path.directory(folder))
    os.mv(roots[1], folder)
end

-- xmake unpacks the archive of a package into one `source` folder per name and
-- version, while its install lock names the build hash: installs of two builds
-- of one version unpack over each other. Called from on_source, this gives each
-- request of a recipe a cache folder of its own. It runs before the version is
-- selected and may run again, so it reads only what the request already holds;
-- two requests that differ only in the version of a dependency still share one
function own_cache(package)
    local requireinfo = package:requireinfo()
    if not requireinfo then
        return
    end
    local lines = {package:plat(), package:arch(), tostring(requireinfo.version)}
    for name, value in table.orderpairs(requireinfo.configs or {}) do
        table.insert(lines, name .. "=" .. string.serialize(value, {indent = false, orderkeys = true}))
    end
    local files = os.files(path.join(package:scriptdir(), "**"))
    byteorder.sort(files)
    for _, file in ipairs(files) do
        table.insert(lines, path.unix(path.relative(file, package:scriptdir())) .. "=" .. hash.sha256(file))
    end
    local core_package = import("core.package.package", {alias = "core_package"})
    local name = package:name():lower()
    package:set("cachedir", path.join(core_package.cachedir(), name:sub(1, 1), name, hash.strhash128(table.concat(lines, "\n"))))
end

function compat_project(package)
    return path.join(build_folder(package), "compat")
end

function missing_inventory_error(release, file)
    return string.format("the iOS %s class inventory %s is missing: fill it with ./xmakew firmware --arch=armv7 classes %s, or clone a cache that holds it (docs/guides/machine.md, \"Which cache to clone\"); the generator decides which SDK classes get a proxy from exactly that release's inventory and does not fall back to another one", release, file, release)
end
