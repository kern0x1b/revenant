-- Refuses a checkout or a worktree that holds a build folder or a cache of its own. Every build result and every
-- cache lives once: the cache is REVENANT_CACHE (by default ~/.revenant/cache, shared by every checkout), and the
-- build output of the repository's targets is that cache's build folder. A checkout keeps only .cache/scratch/, the
-- temporary files of its task.

local USAGE = [=[usage: ./xmakew l -P . tools/own_folders.lua [check | test]
check  (the default) lists what the checkout holds of its own and exits with an error when it holds a build folder
       or a cache: remove them, the shared cache and build folder already hold their results
test   runs the checks on fixtures]=]

local function present(folder, name)
    return os.isdir(path.join(folder, name)) or os.islink(path.join(folder, name))
end

-- The folders a checkout holds of its own that the shared cache should hold instead.
function violations(folder)
    local found = {}
    if present(folder, "build") then
        table.insert(found, "build")
    end
    if present(folder, ".cache") then
        local link = path.join(folder, ".cache")
        if os.islink(link) then
            table.insert(found, ".cache")
        else
            for _, entry in ipairs(os.filedirs(path.join(folder, ".cache", "*"))) do
                local name = path.filename(entry)
                if name ~= "scratch" then
                    table.insert(found, path.join(".cache", name))
                end
            end
        end
    end
    import("@addon.revenant.byteorder", {anonymous = true}).sort(found)
    return found
end

local function report(folder, found)
    if #found == 0 then
        print("own folders: the checkout holds no build folder and no cache of its own")
        return true
    end
    print(string.format("own folders: %s holds %s of its own; the build output and the caches live once in the shared cache (REVENANT_CACHE, by default ~/.revenant/cache), so remove them here", folder, table.concat(found, ", ")))
    return false
end

local function test_suite()
    local count = 0
    local function check(name, got, want)
        count = count + 1
        assert(got == want, string.format("test %s: got %s, want %s", name, tostring(got), tostring(want)))
    end
    local base = path.join(os.projectdir(), ".cache", "scratch", "own-folders")
    os.tryrm(base)
    os.mkdir(base)
    local function folder(name)
        local found = path.join(base, name)
        os.mkdir(found)
        return found
    end

    check("a checkout with no build folder and no cache has nothing of its own", #violations(folder("clean")), 0)

    local with_build = folder("build")
    os.mkdir(path.join(with_build, "build", "iphoneos"))
    check("a checkout with its own build folder is refused", table.concat(violations(with_build), ","), "build")

    local with_cache = folder("cache")
    os.mkdir(path.join(with_cache, ".cache", "dyld"))
    check("a checkout with its own cache is refused", table.concat(violations(with_cache), ","), path.join(".cache", "dyld"))

    local with_scratch = folder("scratch")
    os.mkdir(path.join(with_scratch, ".cache", "scratch", "task"))
    check("the scratch folder of a task is allowed in a checkout", #violations(with_scratch), 0)

    local mixed = folder("mixed")
    os.mkdir(path.join(mixed, ".cache", "scratch", "task"))
    os.mkdir(path.join(mixed, ".cache", "backports"))
    check("a scratch folder beside a cache of its own is still refused for the cache", table.concat(violations(mixed), ","), path.join(".cache", "backports"))

    local linked = folder("linked")
    os.vrunv("ln", {"-s", path.join(base, "elsewhere"), path.join(linked, "build")})
    check("a build folder that is a link is refused too", table.concat(violations(linked), ","), "build")

    local cache_link = folder("cache-link")
    os.vrunv("ln", {"-s", path.join(base, "shared"), path.join(cache_link, ".cache")})
    check("a cache that is a link into another folder is refused", table.concat(violations(cache_link), ","), ".cache")

    local removed = folder("removed")
    os.mkdir(path.join(removed, "build"))
    os.tryrm(path.join(removed, "build"))
    check("the check passes once the build folder is removed", #violations(removed), 0)

    os.tryrm(base)
    print("own_folders: %d tests passed", count)
end

function main(command)
    if command == "test" then
        test_suite()
        return
    end
    if command and command ~= "check" then
        raise("%s", USAGE)
    end
    local ok = report(os.projectdir(), violations(os.projectdir()))
    -- A build folder under the shared cache whose checkout is gone, or that names none, is refused too, with its name.
    for _, stale in ipairs(import("@addon.revenant.cache", {anonymous = true}).stale_builds()) do
        print("own folders: the build folder %s belongs to %s, which is gone or names no checkout: remove it (./xmakew l tools/clean.lua)", stale.folder, stale.owner or "no checkout")
        ok = false
    end
    if not ok then
        raise("the checkout holds a build folder or a cache of its own, or the shared cache holds a build folder of a gone checkout")
    end
end
