local layout = import("@addon.revenant.apple.device_layout", {anonymous = true})
-- The arm64 slice of an alias class, and of a class that subclasses it, must link with the pinned ld64.
-- REVENANT_ALIAS_LINKAGE sets _OBJC_CLASS_$_X and _OBJC_METACLASS_$_X to the Revenant classes. A subclass names
-- _OBJC_METACLASS_$_X as its metaclass's superclass, so without the metaclass alias it does not link; with it,
-- ld64 956.6 without objc-alias-atom.patch asserts (classROAtom != NULL) in its objc pass, which read the fields of
-- the zero-size alias atom instead of the atom it names.
-- This links the real NSUnit, NSDimension (both alias classes) and NSUnitTemperature (a subclass of NSDimension),
-- and RevenantDispatchClasses.m, the object that asserted first, with the ld64 that the current recipe builds.
local backports = path.absolute(path.join(os.scriptdir(), ".."))
local repository = path.absolute(path.join(backports, "..", ".."))
local workspace = import("@addon.revenant.workspace", {anonymous = true})

-- The folder this run writes its objects into: a folder of its own, so two runs in one worktree never
-- remove each other's objects. Made by workspace.fresh, which gives a new name on every call.
function scratch_folder()
    return workspace.fresh("backports-alias-metaclass")
end
local SOURCES = {"src/Foundation/NSUnit.m", "src/Foundation/NSDimension.m", "src/Foundation/NSUnitTemperature.m",
                 "src/libSystem/RevenantDispatchClasses.m"}
local SUBCLASS_NEEDS = {"_OBJC_METACLASS_$_NSDimension", "_OBJC_METACLASS_$_NSUnit"}

local function first(pattern)
    local values = os.files(pattern)
    return values[1] or raise("no file matches %s", pattern)
end

-- The ld64 recipe names its build by the digest of its recipe and patches (its "recipe" config); the install of
-- this checkout is the one whose manifest records that digest.
local function recipe_digest(recipe)
    local digests = {"xmake.lua=" .. hash.sha256(path.join(recipe, "xmake.lua"))}
    for _, file in ipairs(os.files(path.join(recipe, "patches", "*.patch"))) do
        table.insert(digests, path.filename(file) .. "=" .. hash.sha256(file))
    end
    table.sort(digests)
    return hash.strhash128(table.concat(digests, ";"))
end

local function current_ld64(packages)
    local digest = recipe_digest(path.join(repository, "packages", "l", "ld64"))
    for _, folder in ipairs(os.dirs(path.join(packages, "l", "ld64", "*", "*"))) do
        local manifest = path.join(folder, "manifest.txt")
        if os.isfile(manifest) and io.readfile(manifest):find("recipe = \"" .. digest .. "\"", 1, true) and os.isfile(path.join(folder, "bin", "ld")) then
            return path.join(folder, "bin", "ld")
        end
    end
    raise("no ld64 install has recipe %s, the digest of packages/l/ld64: configure, so xmake installs it", digest)
end

function main()
    local cache = os.getenv("REVENANT_CACHE") or raise("REVENANT_CACHE is unset")
    local packages = path.join(cache, "xmake-global", ".xmake", "packages")
    local ld64 = current_ld64(packages)
    local clang = first(path.join(packages, "l", "llvm", "23.1.3", "**", "bin", "clang"))
    local sdk = os.dirs(path.join(packages, "i", "iphoneos-sdk", "26.2", "**", "Developer.app", "Contents", "Developer",
                                  "Platforms", "iPhoneOS.platform", "Developer", "SDKs", "iPhoneOS*.sdk"))[1]
                or raise("the iphoneos-sdk 26.2 package has no iPhoneOS SDK")
    local folder = scratch_folder()

    local objects, defined = {}, {}
    for _, source in ipairs(SOURCES) do
        local object = path.join(folder, path.basename(source) .. ".o")
        os.vrunv(clang, {"-target", "arm64-apple-ios7.0", "-miphoneos-version-min=7.0", "-isysroot", sdk, "-fobjc-arc",
                         "-Wno-incompatible-sysroot", "-c", path.join(backports, source), "-o", object})
        table.insert(objects, object)
        for _, line in ipairs(os.iorunv("nm", {"-g", "-U", object}):split("\n", {plain = true})) do
            local name = line:match("%s(_%S+)$")
            if name then
                defined[name] = true
            end
        end
    end
    for _, name in ipairs(SUBCLASS_NEEDS) do
        assert(defined[name], "the arm64 objects do not define " .. name .. ", which NSUnitTemperature's metaclass needs: the metaclass alias is missing")
    end

    -- What the rest of libSystemBackports and Foundation define stays undefined here, so the objc pass runs on these
    -- objects alone; the metaclasses these objects define as aliases are never left undefined.
    local undefined = {}
    for _, object in ipairs(objects) do
        for _, name in ipairs(os.iorunv("nm", {"-u", object}):split("\n", {plain = true})) do
            if not defined[name] and (name:find("^_OBJC_CLASS_%$_") or name:find("^_objc_msgSendClass%$")) then
                table.insert(undefined, "-U")
                table.insert(undefined, name)
            end
        end
    end
    local library = path.join(folder, "libalias.dylib")
    local log = path.join(folder, "ld.log")
    local status = os.execv(ld64, table.join({"-dynamic", "-dylib", "-arch", "arm64", "-syslibroot", sdk,
                                              "-platform_version", "ios", "7.0.0", "26.2",
                                              "-install_name", layout.lib_root() .. "/alias-metaclass.dylib",
                                              "-lSystem", "-lobjc", "-framework", "Foundation"},
                                             undefined, {"-o", library}, objects), {try = true, stdout = log, stderr = log})
    assert(status == 0 and os.isfile(library), "ld64 did not link the arm64 alias classes and their subclass (exit " .. tostring(status) .. "):\n" .. (io.readfile(log) or ""))
    local exported = os.iorunv("nm", {"-g", "-U", library})
    for _, name in ipairs(SUBCLASS_NEEDS) do
        assert(exported:find(name, 1, true), "the linked library does not export " .. name)
    end
    os.tryrm(folder)
    print("alias metaclass arm64: NSUnit and NSDimension link with their metaclass aliases, and their subclass NSUnitTemperature links with them")
end
