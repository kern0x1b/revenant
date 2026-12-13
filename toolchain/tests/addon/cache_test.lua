import("fixtures")

local ROOT_VARIABLE = "REVENANT_CACHE"

local function with_env(name, value, action)
    local saved = os.getenv(name)
    os.setenv(name, value)
    local result
    local message = fixtures.refusal(function () result = action() end)
    os.setenv(name, saved or "")
    if message then
        raise(message)
    end
    return result
end

local function real(folder)
    return os.iorunv("sh", {"-c", "cd \"$1\" && pwd -P", "sh", folder}):trim()
end

local function folder_of(folder)
    os.mkdir(folder)
    io.writefile(path.join(folder, "data"), "x")
    return folder
end

local function file_of(file)
    os.mkdir(path.directory(file))
    io.writefile(file, "x")
    return file
end

local function exists(folder)
    return os.isdir(folder) or os.isfile(folder) or os.islink(folder)
end

function failures(arguments)
    local found = {}
    local cache = import("cache", {rootdir = arguments.modules, anonymous = true})
    local folder = fixtures.scratch()

    local repository = fixtures.empty_repository(folder)
    local linked = path.join(folder, "linked")
    os.vrunv("git", {"-C", repository, "worktree", "add", "-q", linked, "-b", "linked"})
    if real(cache.checkout(linked)) ~= real(repository) then
        table.insert(found, "a worktree finds the main checkout's cache: " .. cache.checkout(linked) .. " against " .. repository)
    end

    local named = path.join(folder, "named-cache")
    local root = with_env(ROOT_VARIABLE, named, function () return cache.root() end)
    if root ~= named then
        table.insert(found, "REVENANT_CACHE names the cache root: " .. tostring(root))
    end
    -- ./xmakew gives a linked worktree its own cache, and without it a checkout still has its own .cache:
    -- the cache is never the main checkout's, so a worktree's scratch and its own downloads stay apart.
    root = with_env(ROOT_VARIABLE, "", function () return cache.root_of(linked) end)
    if root ~= path.join(real(linked), ".cache") then
        table.insert(found, "without REVENANT_CACHE a linked worktree's cache is its own .cache: " .. tostring(root))
    end
    root = with_env(ROOT_VARIABLE, "", function () return cache.root_of(repository) end)
    if root ~= path.join(real(repository), ".cache") then
        table.insert(found, "without REVENANT_CACHE the main checkout's cache is its own .cache: " .. tostring(root))
    end
    local repo = path.directory(path.directory(path.absolute(arguments.modules)))
    if os.execv("git", {"-C", repo, "check-ignore", "-q", ".cache/probe"}, {try = true}) ~= 0 then
        table.insert(found, ".cache is git-ignored")
    end

    local named_store = path.join(folder, "named-store")
    local shared_root = with_env("REVENANT_STORE", named_store, function () return cache.store() end)
    if shared_root ~= named_store then
        table.insert(found, "REVENANT_STORE names the shared store: " .. tostring(shared_root))
    end
    shared_root = with_env("REVENANT_STORE", "", function () return cache.store() end)
    if shared_root ~= path.join(os.getenv("HOME"), ".revenant", "store") then
        table.insert(found, "without REVENANT_STORE the shared store is ~/.revenant/store: " .. tostring(shared_root))
    end
    local relative = fixtures.refusal(function () with_env("REVENANT_STORE", "relative/store", function () return cache.store() end) end)
    if not relative or not relative:find("REVENANT_STORE", 1, true) then
        table.insert(found, "a relative REVENANT_STORE is refused by name: " .. tostring(relative))
    end

    local firmware = path.join(folder, "firmware-cache")
    local old_release = path.join(firmware, "dyld", "5.1")
    file_of(path.join(old_release, "dyld_shared_cache_armv7"))
    local other_architecture = file_of(path.join(firmware, "dyld", "6.0", "dyld_shared_cache_arm64"))
    local kept_cache = file_of(path.join(firmware, "dyld", "6.0", "dyld_shared_cache_armv7"))
    local kept_libraries = folder_of(path.join(firmware, "dyld", "6.1.3", "libraries_armv7"))
    local old_rootfs = folder_of(path.join(firmware, "firmware", "rootfs", "iPhone4,1", "5.1_9B176"))
    local kept_rootfs = folder_of(path.join(firmware, "firmware", "rootfs", "iPhone4,1", "6.1.3_10B329"))
    local work = folder_of(path.join(firmware, "firmware", "work", "iPhone4,1_10B329"))
    local locked = folder_of(path.join(firmware, "firmware", "work", "iPhone4,1_9B176"))
    local opened = folder_of(path.join(firmware, "firmware", "work", "iPhone4,1_9A334"))
    os.vrunv("chmod", {"-R", "a-w", old_rootfs})
    local lock = io.openlock(file_of(locked .. ".lock"))
    lock:lock()
    local retention = import("retention", {rootdir = arguments.modules, anonymous = true})
    local linked_firmware = path.join(folder, "firmware-link")
    os.vrunv("ln", {"-s", firmware, linked_firmware})
    local in_use = {path.join(retention.real_path(opened), "data")}
    local function prune(opt)
        return cache.prune_firmware(linked_firmware, table.join({open_paths = function () return in_use end}, opt or {}))
    end

    local planned = prune({dry = true})
    if #planned == 0 or not exists(old_release) or not exists(work) then
        table.insert(found, "a dry run of the firmware prune lists what it would remove and removes nothing: " .. #planned)
    end
    cache.prune_firmware(firmware, {open_paths = function () return nil end})
    if not exists(old_release) or not exists(work) then
        table.insert(found, "without a list of the open files nothing is removed")
    end
    prune()
    if exists(old_release) or exists(other_architecture) or exists(old_rootfs) or exists(work)
       or not exists(kept_cache) or not exists(kept_libraries) or not exists(kept_rootfs) then
        table.insert(found, "the firmware keeps the configured releases for armv7 only")
    end
    if not exists(locked) then
        table.insert(found, "firmware whose lock is held is not removed")
    end
    if not exists(opened) then
        table.insert(found, "firmware that a process has open is not removed")
    end
    in_use = {}
    lock:unlock()
    lock:close()
    prune()
    if exists(locked) or exists(locked .. ".lock") or exists(opened) then
        table.insert(found, "firmware that nobody holds any more is removed, with its lock")
    end

    local outputs = fixtures.empty_repository(path.join(folder, "outputs"))
    io.writefile(path.join(outputs, ".gitignore"), "build/\n.xmake/\n")
    os.vrunv("git", {"-C", outputs, "add", ".gitignore"})
    os.vrunv("git", {"-C", outputs, "-c", "user.name=revenant", "-c", "user.email=revenant@example.invalid", "commit", "-q", "-m", "ignore build outputs"})
    local side = path.join(folder, "side-of-outputs")
    os.vrunv("git", {"-C", outputs, "worktree", "add", "-q", side, "-b", "side"})
    local main_build = path.join(outputs, "build")
    local side_build = path.join(side, "build")
    os.mkdir(main_build)
    os.mkdir(side_build)
    local found_builds = {}
    for _, build in ipairs(cache.build_outputs(outputs)) do
        found_builds[real(build.folder)] = real(build.worktree)
    end
    if found_builds[real(main_build)] ~= real(outputs) or found_builds[real(side_build)] ~= real(side) then
        table.insert(found, "build outputs are listed per worktree, and only the ignored ones: " .. tostring(found_builds[real(side_build)]))
    end

    local asked
    local function one_megabyte(base)
        asked = base
        return 1024
    end
    local room = path.join(folder, "room")
    local fits = fixtures.refusal(function () cache.reserve(1024 * 1024, "a write that fits", {root = room, free_kib = one_megabyte}) end)
    if fits or asked ~= room then
        table.insert(found, "a write that the free space holds is let through, by the free space of the cache's volume: " .. tostring(fits))
    end
    local short = fixtures.refusal(function () cache.reserve(1024 * 1024 + 1, "an oversized write", {root = room, free_kib = one_megabyte}) end)
    if not short or not short:find("an oversized write", 1, true) or not short:find(room, 1, true) then
        table.insert(found, "a write past the free space fails naming the write and the cache: " .. tostring(short))
    end

    local clean = import("clean", {rootdir = path.join(repo, "tools"), anonymous = true})
    local home = folder_of(path.join(folder, "home"))
    local vault = folder_of(path.join(home, "store"))
    local alias = path.join(folder, "alias")
    os.vrunv("ln", {"-s", home, alias})
    local cases = {
        {"is the store", path.join(alias, "store"), true},
        {"lies inside the store, in a folder that does not exist yet", path.join(alias, "store", "new", "cache"), true},
        {"contains the store", alias, true},
        {"stands beside the store, with a name that starts with the store's", path.join(home, "store-cache"), false},
    }
    for _, case in ipairs(cases) do
        if clean.overlaps(case[2], vault, retention.real_path) ~= case[3] then
            table.insert(found, "clean --all tells a cache that " .. case[1])
        end
    end

    os.tryrm(folder)
    return found
end
