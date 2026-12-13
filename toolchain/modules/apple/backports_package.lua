import("core.base.task")
import("bundle")
import("located")
import("macho")
import("signing")
local debian = import("debian", {rootdir = path.join(os.scriptdir(), ".."), anonymous = true})
import("byteorder", {rootdir = path.join(os.scriptdir(), "..")})
local data = import("@addon.revenant.data", {anonymous = true})
import("shared_runtime", {alias = "staged"})
local layout = import("device_layout", {anonymous = true})

local NAME = "org.revenant.backports"
local FOLDER = layout.lib(NAME)
local FIELDS = {
    "Package: " .. NAME,
    "Name: Revenant Backports",
    "Architecture: iphoneos-arm",
    "Section: System",
    "Maintainer: kern0x1b",
    "Author: kern0x1b",
    "Depiction: https://kern0x1b.github.io/cydia/depictions/revenant.html",
}
local VISION = "with the Vision text models in /" .. import("vision_text", {anonymous = true}).folder()
local CLOSING = "an application that links one of them depends on this package, and only an application that links a library loads it"
local REVENANT = "revenant"

-- the Description names what the package holds: the Vision models only when they are carried, and the notes
-- the caller adds for the rest (the FFmpeg decoder the package depends on, when a library links one)
function description(models, notes)
    local parts = {"the Backports libraries of revenant, the iOS SDK's public APIs that the device's release lacks, in " .. FOLDER}
    if #models > 0 then
        table.insert(parts, VISION)
    end
    table.join2(parts, notes or {})
    table.insert(parts, CLOSING)
    return "Description: " .. table.concat(parts, "; ")
end

local written

function name()
    return NAME
end

function folder()
    return FOLDER
end

local RUNTIME = {"libc++.1.dylib", "libc++abi.1.dylib"}

function carried_runtime(package)
    local found = {}
    for _, leaf in ipairs(RUNTIME) do
        local file
        for _, candidate in ipairs(os.files(path.join(package:installdir(), "lib", "*.dylib"))) do
            if not os.islink(candidate) and path.filename(macho.images(macho.read(candidate))[1].identity or candidate) == leaf then
                file = candidate
            end
        end
        if not file then
            raise("the C++ runtime at %s installs no %s, which the Backports package carries", package:installdir(), leaf)
        end
        table.insert(found, {leaf = leaf, file = file})
    end
    return found
end

function libraries(targets, carried)
    local found, leaves = {}, {}
    for _, target in ipairs(targets) do
        if not os.isfile(target:targetfile()) then
            raise("%s is not built, so the package holding the Backports libraries cannot take it", target:name())
        end
        local leaf = path.filename(target:targetfile())
        found[leaf] = {leaf = leaf, file = target:targetfile()}
        table.insert(leaves, leaf)
    end
    for _, library in ipairs(carried or {}) do
        if found[library.leaf] then
            raise("the libraries the package carries name %s, which a Backports library already is", library.leaf)
        end
        found[library.leaf] = library
        table.insert(leaves, library.leaf)
    end
    byteorder.sort(leaves)
    local ordered = {}
    for _, leaf in ipairs(leaves) do
        table.insert(ordered, found[leaf])
    end
    return ordered
end

function release(libs, depends, models)
    local digests = {}
    for _, library in ipairs(libs) do
        table.insert(digests, library.leaf .. "=" .. hash.sha256(library.file))
    end
    for _, model in ipairs(models) do
        table.insert(digests, model.destination .. "=" .. hash.sha256(model.source))
    end
    table.insert(digests, "depends=" .. table.concat(depends, ","))
    return staged.package_version(hash.strhash128(table.concat(digests, ";")))
end

function needs(files, packages)
    local depends, owners = {}, {}
    for _, file in ipairs(files) do
        for _, reference in ipairs(macho.images(macho.read(file))[1].libraries) do
            if reference:startswith("@") then
                raise("%s names %s by a relative install name, which no package can resolve", path.filename(file), reference)
            end
            if reference:startswith(layout.lib_root() .. "/") and not reference:startswith(FOLDER .. "/") then
                local owner
                for _, package in ipairs(packages) do
                    if package.held[reference] then
                        owner = package
                    end
                end
                if not owner then
                    raise("%s names %s, which no package of the platform holds", path.filename(file), reference)
                end
                owners[owner.name] = owner
            end
        end
    end
    local shared = {}
    for _, label in ipairs(byteorder.keys(owners)) do
        table.insert(depends, string.format("%s (= %s)", label, owners[label].version))
        table.insert(shared, owners[label])
    end
    return depends, shared
end

function stage(libs, root, provided)
    local destination = path.join(root, FOLDER)
    os.mkdir(destination)
    local identities, binaries = {}, {}
    for _, library in ipairs(libs) do
        local copied = path.join(destination, library.leaf)
        os.vcp(library.file, copied)
        identities[copied] = FOLDER .. "/" .. library.leaf
        table.insert(binaries, copied)
    end
    bundle.retarget(binaries, identities, {home = FOLDER .. "/", provided = provided})
    for _, binary in ipairs(binaries) do
        os.vrunv(located.strip_program(), {"-x", binary})
    end
    return binaries
end

function place(root, models, licenses)
    for _, model in ipairs(models) do
        local destination = path.join(root, model.destination)
        os.mkdir(path.directory(destination))
        os.vcp(model.source, destination)
    end
    for _, license in ipairs(licenses) do
        local destination = path.join(root, "usr", "share", "doc", NAME, "licenses", license.component, license.name or path.filename(license.file))
        os.mkdir(path.directory(destination))
        os.vcp(license.file, destination)
    end
end

-- every third-party package built into a library keeps its licence; a package that installs none is a defect of its recipe
function licensed(notices)
    local found = {}
    for _, notice in ipairs(notices or {}) do
        if #notice.files == 0 then
            raise("%s is built into the Backports libraries and installs no licence: its recipe must install its licence file under its licenses folder", notice.component)
        end
        for _, file in ipairs(notice.files) do
            table.insert(found, {component = notice.component, file = file.file, name = file.name})
        end
    end
    return found
end

-- the third-party packages built into the libraries: the ones the targets hold and the library dependencies those need,
-- transitively, each with the files its recipe installs under its licenses folder. xmake resolves a package's
-- dependencies to instances (plaindeps: the alias applied, the kind of each one known). A build tool (kind binary,
-- such as cmake or ninja) is not built into a library and is not visited; a library dependency is visited and must
-- carry its licence, which licensed refuses by name when it does not. A dependency xmake did not resolve is refused by name.
function built_in_notices(known, skipped)
    local names = byteorder.keys(known)
    local seen, found = {}, {}
    local function visit(package)
        local name = package:name()
        if seen[name] or table.contains(skipped, name) or not package:is_library() then
            return
        end
        seen[name] = true
        table.insert(found, package)
        local dependencies = package:plaindeps()
        if not dependencies and #table.wrap(package:get("deps")) > 0 then
            raise("%s declares dependencies that xmake has not resolved, so its licences cannot be packaged", name)
        end
        for _, dependency in ipairs(dependencies or {}) do
            visit(dependency)
        end
    end
    for _, name in ipairs(names) do
        visit(known[name])
    end
    local notices = {}
    for _, package in ipairs(found) do
        local licenses = path.join(package:installdir(), "licenses")
        local files = {}
        for _, file in ipairs(os.files(path.join(licenses, "**"))) do
            table.insert(files, {file = file, name = path.relative(file, licenses)})
        end
        table.insert(notices, {component = package:name(), files = files})
    end
    return notices
end

function write(opt)
    local libs = libraries(opt.targets, opt.carried)
    local models = opt.models or {}
    local licenses = {{component = REVENANT, file = data.licence()}}
    table.join2(licenses, licensed(opt.notices))
    table.join2(licenses, opt.licenses or {})
    local root = path.join(opt.workdir, "root")
    os.tryrm(opt.workdir)
    local binaries = stage(libs, root, opt.provided)
    local depends, shared = needs(binaries, opt.packages)
    table.join2(depends, opt.depends or {})
    local version = release(libs, depends, models)
    place(root, models, licenses)
    for _, binary in ipairs(binaries) do
        signing.sign(opt.ldid, binary)
    end
    local control = path.join(opt.workdir, NAME .. ".control")
    io.writefile(control, table.concat(FIELDS, "\n") .. "\n" .. description(models, opt.notes) .. "\n")
    local deb = debian.write({control = control, version = version, root = root, depends = depends, outputdir = opt.outputdir})
    local leaves = {}
    for _, library in ipairs(libs) do
        table.insert(leaves, library.leaf)
    end
    os.tryrm(opt.workdir)
    return {name = NAME, relation = "=", version = version, deb = deb, depends = depends, libraries = leaves, shared = shared}
end

function ensure(opt)
    if written then
        return written
    end
    local targets = {}
    for _, target in ipairs(opt.targets) do
        task.run("build", {target = target:name()})
        table.insert(targets, target)
    end
    written = write({targets = targets, ldid = opt.ldid, packages = opt.packages, provided = opt.provided, carried = opt.carried,
                     models = opt.models, licenses = opt.licenses, notices = opt.notices, notes = opt.notes, depends = opt.depends,
                     workdir = path.join(opt.builddir, "work"), outputdir = opt.builddir})
    return written
end
