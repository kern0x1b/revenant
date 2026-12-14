import("core.base.task")
import("core.project.config")
import("core.project.project")
import("debian")

local function copied(value)
    if type(value) ~= "table" then
        return value
    end
    local found = {}
    for key, item in pairs(value) do
        found[key] = copied(item)
    end
    return found
end

-- A project that locks its packages (package.requires_lock) has one section of xmake-requires.lock per plat|arch.
-- A slice configures in a config folder of its own, where xmake finds no section for its architecture and loads the
-- revenant recipes from the moving branch. So before any slice configures, the slice's section becomes a copy of the
-- main architecture's section, every time: the repository, the commit and the entries, so that when the pin moves,
-- the slices move with the main architecture. A project that locks its packages but has no section for the main
-- architecture is refused here, before any slice is configured.
function sync_slice_locks(opt)
    local slices = {}
    for _, architecture in ipairs(opt.architectures) do
        if architecture ~= opt.arch then
            table.insert(slices, architecture)
        end
    end
    if #slices == 0 or not opt.requires_lock then
        return
    end
    local main = opt.plat .. "|" .. opt.arch
    local current = os.isfile(opt.lockfile) and io.readfile(opt.lockfile) or nil
    local lock = current and io.load(opt.lockfile) or {}
    local section = lock[main]
    if not section then
        raise("%s has no [\"%s\"] section, and the project locks its packages (package.requires_lock): the slices %s cannot be configured from the pinned recipes. Build the project for %s once so that xmake writes the section, then build again",
              opt.lockfile, main, table.concat(slices, ", "), main)
    end
    for _, architecture in ipairs(slices) do
        lock[opt.plat .. "|" .. architecture] = copied(section)
    end
    local content = string.serialize(lock, {orderkeys = true})
    if content == current then
        return
    end
    -- staged beside the lock, not in the system temporary folder: a test may not use that folder
    local staged = opt.lockfile .. ".staged"
    io.writefile(staged, content, {encoding = "binary"})
    os.cp(staged, opt.lockfile, {copy_if_different = true})
    os.rm(staged)
end

function universal(target, architectures, stage)
    import("apple.merge")
    import("apple.platform")
    import("apple.macho")
    import("apple.compat")
    import("apple.dyld")
    local bundles, slices = {}, {}
    sync_slice_locks({lockfile = project.requireslock(), requires_lock = project.policy("package.requires_lock") and true or false,
                      plat = config.plat(), arch = config.arch(), architectures = architectures})
    for _, architecture in ipairs(architectures) do
        local built
        if architecture == config.arch() then
            built = path.join(target:targetdir(), target:basename() .. ".app")
        else
            local builddir = path.join(config.builddir(), ".revenant", "slices", architecture)
            local envs = {XMAKE_CONFIGDIR = path.join(builddir, "config"), REVENANT_SLICE = architecture, REVENANT_SLICES = table.concat(architectures, ",")}
            os.vexecv(os.programfile(), {"f", "-P", os.projectdir(), "-p", config.plat(), "-a", architecture, "-m", config.mode() or "release", "-o", builddir, "-y"}, {envs = envs})
            os.vexecv(os.programfile(), {"build", "-P", os.projectdir(), "-y", target:name()}, {envs = envs})
            built = path.join(builddir, config.plat(), architecture, config.mode() or "release", target:basename() .. ".app")
            slices[architecture] = platform.read_slice(builddir, target)
        end
        if not os.isdir(built) then
            raise("the %s slice of %s built no %s", architecture, target:name(), built)
        end
        table.insert(bundles, built)
    end
    local installed = os.dirs(path.join(stage, "**", target:basename() .. ".app"))[1]
    if not installed then
        raise("%s installed no %s.app into %s to replace with the merged bundle", target:name(), target:basename(), stage)
    end
    local merged = merge.merge(bundles, architectures, installed)
    local executable = path.join(installed, target:basename())
    for _, binary in ipairs(merged) do
        macho.verify(binary, {waived = platform.waivers(target), arrived = compat.arrived("iOS"), process_wide = compat.process_wide(), stripped = true})
    end
    table.sort(merged, function (a, b) return a ~= executable and b == executable end)
    for _, binary in ipairs(merged) do
        platform.sign(target, binary, binary == executable and target:values("revenant.entitlements") or nil)
    end
    -- each architecture is checked against the libraries its own build provides: a slice's come from its own packages
    for _, architecture in ipairs(architectures) do
        local source = slices[architecture] and slices[architecture].imports or platform.imports_source(target)
        local provided = slices[architecture] and slices[architecture].provided or platform.provided_libraries(target)
        dyld.check(source, table.join(merged, provided), installed, platform.import_options(target, provided))
        platform.report_selectors(source, merged, architecture, installed, provided)
    end
    return slices
end

-- The package a runtime package becomes when the app is universal: its folder with each library made fat from the same
-- package of every slice. A runtime named by its identity (org.revenant.libcxx-<identity>) has one version on every
-- architecture; a package of a fixed name whose version is a digest of its libraries (org.revenant.backports) has one
-- per architecture, and the fat package's version is the digest of those, so it changes when any slice changes.
function universal_package(dependency, architectures, slices, workdir)
    import("apple.merge")
    import("apple.shared_runtime")
    local folder = dependency.meta.folder
    local roots, versions, differ = {}, {}, false
    for _, architecture in ipairs(architectures) do
        local slice = slices[architecture]
        if not slice then
            table.insert(roots, path.join(dependency.root, folder))
            table.insert(versions, architecture .. "=" .. dependency.version)
        else
            local found
            for _, runtime in ipairs(slice.runtimes or {}) do
                if runtime.name == dependency.name then
                    found = runtime
                end
            end
            if not found then
                raise("the %s slice carries no %s, which the main architecture carries: the slices of a universal app must link the same runtime packages", architecture, dependency.name)
            end
            table.insert(roots, path.join(found.root, folder))
            table.insert(versions, architecture .. "=" .. found.version)
            differ = differ or found.version ~= dependency.version
        end
    end
    local root = path.join(workdir, "root")
    os.tryrm(workdir)
    merge.merge(roots, architectures, path.join(root, folder))
    local documents = path.join(dependency.root, "usr", "share", "doc", dependency.name)
    if os.isdir(documents) then
        os.mkdir(path.join(root, "usr", "share", "doc"))
        os.vcp(documents, path.join(root, "usr", "share", "doc") .. "/")
    end
    local version = differ and shared_runtime.package_version(hash.strhash128(table.concat(versions, ";"))) or dependency.version
    local meta = table.copy(dependency.meta)
    meta.version = version
    return {name = dependency.name, meta = meta, root = root, relation = dependency.relation, version = version}
end

function packages()
    local grouped = {}
    for _, target in ipairs(project.ordertargets()) do
        local control = target:values("revenant.control")
        if control then
            control = path.absolute(control, target:scriptdir())
            grouped[control] = grouped[control] or {targets = {}, scripts = nil, licenses = {}, restart = nil}
            local declared = target:values("revenant.version")
            if declared then
                if grouped[control].version and grouped[control].version ~= declared then
                    raise("%s is packaged at versions %s and %s by different targets", control, grouped[control].version, declared)
                end
                grouped[control].version = declared
            end
            local restart = table.wrap(target:values("revenant.restart"))
            if #restart > 0 then
                local list = table.concat(restart, ",")
                if grouped[control].restart and table.concat(grouped[control].restart, ",") ~= list then
                    raise("%s restarts different processes in different targets", control)
                end
                grouped[control].restart = restart
            end
            table.insert(grouped[control].targets, target)
            for _, license in ipairs(table.wrap(target:values("revenant.licenses"))) do
                table.insert(grouped[control].licenses, path.absolute(license, target:scriptdir()))
            end
            local scripts = target:values("revenant.maintainer-scripts")
            if scripts then
                grouped[control].scripts = path.absolute(scripts, target:scriptdir())
            end
        end
    end
    return grouped
end

-- the control files a write takes, and the targets its Backports package is selected from. A checkout
-- takes every package and selects from the whole project (nil). Another project takes the packages
-- whose control lies under its own folder, and selects the libraries those packages' targets link.
-- A named target takes its own package only.
function selection(grouped, opt, whole, root)
    import("apple.platform")
    local wanted, applications = {}, {}
    for _, control in ipairs(table.orderkeys(grouped)) do
        local described = grouped[control]
        local named = false
        for _, target in ipairs(described.targets) do
            named = named or target:name() == opt.target
        end
        local take
        if opt.target then
            take = named
        else
            take = whole or platform.under(control, root)
        end
        if take then
            wanted[control] = true
            table.join2(applications, described.targets)
        end
    end
    return wanted, not whole and applications or nil
end

function write(opt)
    opt = opt or {}
    task.run("config", {}, {disable_dump = true})
    import("apple.platform")
    local written, carried = {}, {}
    local function carry(dependency, signer, universal_of)
        if carried[dependency.name] then
            return
        end
        carried[dependency.name] = true
        local outputdir = opt.outputdir or config.builddir()
        local copied
        if dependency.meta then
            copied = import("apple.shared_runtime").deb(dependency.meta, dependency.root, platform.ldid(signer),
                                                        path.join(config.builddir(), ".revenant", "shared", dependency.name), outputdir)
        elseif universal_of then
            raise("%s is a package the build writes for one architecture, and target(%s) is universal (%s): building the Backports libraries as targets of a universal project is not supported, so take them from the revenant@backports package",
                  dependency.name, signer:name(), table.concat(universal_of.architectures, ", "))
        else
            copied = platform.copy_program(dependency.deb, path.join(outputdir, path.filename(dependency.deb)), dependency.name)
        end
        cprint("${bright green}deb${clear} %s", copied)
        table.insert(written, {deb = copied})
    end
    local grouped = packages()
    local whole = platform.checkout(platform.project_backports())
    local wanted, applications = selection(grouped, opt, whole, os.projectdir())
    for _, control in ipairs(table.orderkeys(grouped)) do
        local described = grouped[control]
        local version = described.version or project.version()
        if wanted[control] and not version then
            raise("%s has no revenant.version on its targets and the project no set_version(), and a Debian package cannot be written without one", control)
        end
        if wanted[control] then
            import("apple.platform")
            os.setenv("REVENANT_RELEASE", "1")
            local stage = path.join(config.builddir(), ".revenant", "stage", path.basename(control))
            os.tryrm(stage)
            local depends = {}
            for _, target in ipairs(described.targets) do
                task.run("build", {target = target:name()})
                local dependencies = {}
                local backports, shared = platform.backport_package(target, applications), platform.shared_runtime(target)
                if backports then
                    table.insert(dependencies, backports)
                end
                table.join2(dependencies, shared and shared.packages or {})
                task.run("install", {target = target:name(), installdir = stage})
                -- a universal app is merged before its packages are carried, so each carried library is fat too
                local policy = import("apple.architectures")
                local listed = table.wrap(target:values("apple.architectures"))
                if #listed == 0 then
                    listed = {config.arch()}
                end
                local declared, release = config.get("apple_minimum"), project.required_package("iphoneos-sdk"):requirestr():match("%s(%S+)$")
                local architectures, skipped = policy.architectures_of(listed, declared, release)
                if #skipped > 0 then
                    print("note: the %s slice is not built: apple_minimum %s is newer than the revenant version %s, the release its armv7 device runs; the application is built for %s",
                          table.concat(skipped, ", "), declared, release, table.concat(architectures, ", "))
                end
                local universal_of
                if #architectures > 1 or architectures[1] ~= config.arch() then
                    universal_of = {architectures = architectures, slices = universal(target, architectures, stage)}
                end
                for _, dependency in ipairs(dependencies) do
                    if universal_of and dependency.meta then
                        dependency = universal_package(dependency, universal_of.architectures, universal_of.slices,
                                                       path.join(config.builddir(), ".revenant", "universal", dependency.name))
                    end
                    table.insert(depends, string.format("%s (%s %s)", dependency.name, dependency.relation, dependency.version))
                    carry(dependency, target, universal_of)
                end
                for _, owned in ipairs(backports and backports.shared or {}) do
                    carry(owned, target, universal_of)
                end
            end
            if #described.licenses > 0 then
                local fields = debian.control_text(control, version, stage)
                local documents = path.join(stage, "usr", "share", "doc", fields.Package)
                os.mkdir(documents)
                for _, license in ipairs(table.unique(described.licenses)) do
                    if not os.isfile(license) then
                        raise("%s names license file %s, and there is no such file", control, license)
                    end
                    os.vcp(license, documents .. "/")
                end
            end
            local output = debian.write({control = control, version = version, root = stage,
                                         scripts = described.scripts, restart = described.restart,
                                         depends = table.unique(depends),
                                         outputdir = opt.outputdir or config.builddir()})
            cprint("${bright green}deb${clear} %s", output)
            table.insert(written, {deb = output, stage = stage})
        end
    end
    if not opt.target and #platform.selected_backports(applications) > 0 then
        local signer
        for _, target in ipairs(project.ordertargets()) do
            if target:pkg("ldid") then
                signer = target
                break
            end
        end
        if not signer then
            raise("the project builds Backports libraries, and no target carries ldid to sign their package with")
        end
        local described = platform.backports_deb(signer, applications)
        carry(described, signer)
        for _, owned in ipairs(described.shared) do
            carry(owned, signer)
        end
        if platform.links_webkit(platform.selected_backports(applications)) then
            local engine = platform.webkit_engine_deb(signer)
            carry(engine, signer)
            for _, owned in ipairs(engine.shared) do
                carry(owned, signer)
            end
        end
    end
    if #written == 0 then
        raise("no target names a control file with set_values(\"revenant.control\", ...), so there is no package to write")
    end
    return written
end
