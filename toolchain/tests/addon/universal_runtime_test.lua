import("fixtures")

-- A universal app ships each runtime package once, with fat libraries under one install name. The package's identity
-- (shared_runtime.identity) is therefore the same on every architecture of one build, and its deb is written from the
-- package's folder of every slice, merged (packaging.universal_package).

local function package_of(name, version, configs, deps)
    return {name = function () return name end, version_str = function () return version end, configs = function () return configs end,
            deps = function () return deps or {} end}
end

local function toolchains(minimum)
    return "apple-ios[minimum=" .. minimum .. ",sdk=26.2,ld64=956.6,llvm=23.1.3,optimize=packages,flags=c8311ffa]"
end

local function library(folder, architecture, triple, install)
    os.mkdir(folder)
    local source = path.join(folder, "value.c")
    io.writefile(source, "int value(void) { return 1; }\n")
    local stub = path.join(folder, "libSystem.tbd")
    io.writefile(stub, fixtures.system_stub())
    local output = path.join(folder, "libvalue.dylib")
    fixtures.run(folder, "xcrun", {"clang", "-target", triple, "-Wno-incompatible-sysroot", "-nostdlib", "-dynamiclib",
                                   "-install_name", install, "-L.", "-lSystem", "-o", output, source})
    os.rm(source)
    os.rm(stub)
    return output
end

function failures(opt)
    local shared_runtime = import("apple.shared_runtime", {rootdir = opt.modules, anonymous = true})
    local packaging = import("packaging", {rootdir = opt.modules, anonymous = true})
    local found = {}

    local configs = {packaged = true, shared = true, recipe = "b52ce8ce", toolchains = toolchains("6.0")}
    local armv7 = shared_runtime.identity(package_of("libcxx", "23.1.1", configs))
    local arm64 = shared_runtime.identity(package_of("libcxx", "23.1.1", table.join(configs, {toolchains = toolchains("7.0")})))
    if armv7 ~= arm64 then
        table.insert(found, "one build of a runtime has one identity on every architecture, whose deployment minimum differs: " .. armv7 .. " and " .. arm64)
    end
    for _, case in ipairs({{"a changed recipe digest", {recipe = "00000000"}}, {"another SDK", {toolchains = toolchains("6.0"):gsub("sdk=26.2", "sdk=26.1")}},
                           {"another config", {packaged = false}}}) do
        if shared_runtime.identity(package_of("libcxx", "23.1.1", table.join(configs, case[2]))) == armv7 then
            table.insert(found, case[1] .. " must give another identity")
        end
    end
    if shared_runtime.identity(package_of("libcxx", "23.1.2", configs)) == armv7 then
        table.insert(found, "another version must give another identity")
    end

    -- a dependency's identity is part of the package's: a dependent built over another dependency is another package
    local dependency = package_of("zlib", "1.3", {shared = false, toolchains = toolchains("6.0")})
    local dependency_arm64 = package_of("zlib", "1.3", {shared = false, toolchains = toolchains("7.0")})
    local dependent = package_of("tool", "2.0", {toolchains = toolchains("6.0")}, {zlib = dependency})
    local dependent_arm64 = package_of("tool", "2.0", {toolchains = toolchains("7.0")}, {zlib = dependency_arm64})
    if shared_runtime.identity(dependent) ~= shared_runtime.identity(dependent_arm64) then
        table.insert(found, "one dependency of one build has one identity on every architecture, whatever its minimum")
    end
    local other = package_of("zlib", "1.3", {shared = true, toolchains = toolchains("6.0")})
    if shared_runtime.identity(package_of("tool", "2.0", {toolchains = toolchains("6.0")}, {zlib = other})) == shared_runtime.identity(dependent) then
        table.insert(found, "a dependency config that differs must give another identity")
    end
    if shared_runtime.identity(package_of("tool", "2.0", {toolchains = toolchains("6.0")}, {})) == shared_runtime.identity(dependent) then
        table.insert(found, "a dropped dependency must give another identity")
    end

    local folder = fixtures.scratch()
    local name = "org.revenant.value-" .. armv7:sub(1, 8)
    local within = shared_runtime.folder_of(name)
    local roots = {}
    for _, slice in ipairs({{"armv7", "armv7-apple-ios6.0"}, {"arm64", "arm64-apple-ios7.0"}}) do
        local root = path.join(folder, slice[1], "root")
        library(path.join(root, within), slice[1], slice[2], within .. "/libvalue.dylib")
        io.writefile(path.join(root, within, "notice.txt"), "the same on every architecture\n")
        roots[slice[1]] = root
    end
    local documents = path.join(roots.armv7, "usr", "share", "doc", name)
    os.mkdir(documents)
    io.writefile(path.join(documents, "LICENSE"), "licence\n")
    local dependency = {name = name, relation = "=", version = "0.8.18+" .. armv7:sub(1, 8), root = roots.armv7,
                        meta = {name = name, folder = within, version = "0.8.18+" .. armv7:sub(1, 8)}}
    local architectures = {"armv7", "arm64"}
    local function slices(version)
        return {arm64 = {architecture = "arm64", runtimes = {{name = name, version = version, root = roots.arm64}}}}
    end

    local fat = packaging.universal_package(dependency, architectures, slices(dependency.version), path.join(folder, "merged-same"))
    local merged = path.join(fat.root, within, "libvalue.dylib")
    local archs = os.isfile(merged) and os.iorunv("xcrun", {"lipo", "-archs", merged}):trim() or "(no library)"
    if archs ~= "armv7 arm64" then
        table.insert(found, "the package's library must be fat with both slices, and it holds: " .. archs)
    end
    if not os.isfile(path.join(fat.root, within, "notice.txt")) or not os.isfile(path.join(fat.root, "usr", "share", "doc", name, "LICENSE")) then
        table.insert(found, "the merged package must keep its other files and its documents")
    end
    if fat.version ~= dependency.version or fat.meta.version ~= dependency.version then
        table.insert(found, "a runtime with one version on every slice keeps that version, and has " .. tostring(fat.version))
    end

    local combined = packaging.universal_package(dependency, architectures, slices("0.8.18+ffffffff"), path.join(folder, "merged-differ"))
    if combined.version == dependency.version or combined.version == "0.8.18+ffffffff" or combined.meta.version ~= combined.version then
        table.insert(found, "a package whose slices have different versions gets a version of its own, written in its control, and has " .. tostring(combined.version))
    end
    local again = packaging.universal_package(dependency, architectures, slices("0.8.18+ffffffff"), path.join(folder, "merged-again"))
    if again.version ~= combined.version then
        table.insert(found, "the combined version must be the same for the same slices: " .. combined.version .. " and " .. again.version)
    end

    local missing = fixtures.refusal(function ()
        packaging.universal_package(dependency, architectures, {arm64 = {architecture = "arm64", runtimes = {}}}, path.join(folder, "merged-missing"))
    end) or ""
    if not missing:find("the arm64 slice carries no " .. name, 1, true) then
        table.insert(found, "a slice that does not carry the package must be refused, naming it: " .. missing)
    end
    if #found == 0 then
        os.tryrm(folder)
    end
    return found
end
