import("fixtures")
import("core.base.bytes")

-- The xmake of a store is a stub under the key xmakew derives from the pinned bundle line and its own text.
-- The recipe pins the official release bundles by url and sha256 (its bundles table), as xmakew reads them.
local BUNDLE_URL = "file:///nonexistent/xmake-bundle"
local BUNDLE_SHA = string.rep("ab", 32)
local RECIPE = "package(\"xmake\")\n    local bundles = {\n" ..
    "        [\"macos-arm64\"] = {\"" .. BUNDLE_URL .. "\", \"" .. BUNDLE_SHA .. "\"},\n" ..
    "        [\"macos-x86_64\"] = {\"" .. BUNDLE_URL .. "\", \"" .. BUNDLE_SHA .. "\"},\n" ..
    "    }\n"
local STUB = "#!/bin/sh\necho \"globaldir=$XMAKE_GLOBALDIR store=$REVENANT_STORE cache=$REVENANT_CACHE\" >> \"$STUB_LOG\"\n"

local function git(folder, arguments)
    os.vrunv("git", table.join({"-C", folder, "-c", "user.name=revenant", "-c", "user.email=revenant@example.invalid"}, arguments))
end

local function checkout_of(folder, repository)
    local root = path.join(folder, "checkout")
    os.mkdir(path.join(root, "packages", "x", "xmake"))
    local script = path.join(root, "xmakew")
    os.cp(path.join(repository, "xmakew"), script)
    os.vrunv("chmod", {"755", script})
    io.writefile(path.join(root, "packages", "x", "xmake", "xmake.lua"), RECIPE)
    git(root, {"init", "-q"})
    git(root, {"symbolic-ref", "HEAD", "refs/heads/master"})
    git(root, {"add", "-A"})
    git(root, {"commit", "-q", "-m", "launcher"})
    return root
end

local function stub_into(store, launcher)
    -- xmakew hashes "<url> <sha256>" followed by its own text (printf in xmakew, then cat)
    local key = hash.sha256(bytes(BUNDLE_URL .. " " .. BUNDLE_SHA .. "\n" .. io.readfile(launcher))):sub(1, 16)
    local binary = path.join(store, "xmake", key, "bin", "xmake")
    os.mkdir(path.directory(binary))
    io.writefile(binary, STUB)
    os.vrunv("chmod", {"755", binary})
    return store
end

local function launch(root, envs, log)
    return os.execv(path.join(root, "xmakew"), {"l", "-P", root, "probe.lua"},
                    {try = true, curdir = root, stdout = log, stderr = log, envs = envs})
end

local function exists(file)
    return os.isdir(file) or os.isfile(file) or os.islink(file)
end

local function target(link)
    return os.islink(link) and os.iorunv("readlink", {link}):trim() or nil
end

function failures(opt)
    local found = {}
    local repository = path.directory(path.directory(path.absolute(opt.modules)))
    local launcher = path.join(repository, "xmakew")

    -- An unset variable is passed as an empty string, which xmakew reads as unset and which overrides any inherited value.
    local function run(folder, root, envs)
        local log = path.join(folder, "launch.log")
        local status = launch(root, envs, log)
        return status, io.readfile(log) or ""
    end

    local function trail_of(folder)
        local file = path.join(folder, "trail.txt")
        return os.isfile(file) and io.readfile(file) or ""
    end

    -- Both named, in separate scratch folders: the caller's store is used, the shared one and the cache stay untouched.
    do
        local folder = fixtures.scratch()
        local root = checkout_of(folder, repository)
        local home = path.join(folder, "home")
        local shared = path.join(home, ".revenant", "store")
        local store = stub_into(path.join(folder, "own-store"), launcher)
        local cache = path.join(folder, "own-cache")
        os.mkdir(cache)
        local status, output = run(folder, root, {HOME = home, REVENANT_STORE = store, REVENANT_CACHE = cache,
                                                  STUB_LOG = path.join(folder, "trail.txt")})
        if status ~= 0 then
            table.insert(found, "a caller that names its store and its cache starts: " .. tostring(status) .. "\n" .. output)
        end
        if not trail_of(folder):find("globaldir=" .. store .. "/xmake-global ", 1, true) then
            table.insert(found, "xmake runs with the caller's store: " .. trail_of(folder))
        end
        if exists(shared) then
            table.insert(found, "nothing is written to the shared store when the caller names its own: " .. shared)
        end
        for _, part in ipairs({"xmake", "xmake-global"}) do
            if exists(path.join(cache, part)) then
                table.insert(found, "the cache the caller names gets no link for " .. part .. ": " .. tostring(target(path.join(cache, part))))
            end
        end
    end

    -- Neither named: the shared default is used and the checkout's cache links to it.
    do
        local folder = fixtures.scratch()
        local root = checkout_of(folder, repository)
        local home = path.join(folder, "home")
        local shared = stub_into(path.join(home, ".revenant", "store"), launcher)
        local status, output = run(folder, root, {HOME = home, REVENANT_STORE = "", REVENANT_CACHE = "",
                                                  STUB_LOG = path.join(folder, "trail.txt")})
        if status ~= 0 then
            table.insert(found, "with neither REVENANT_STORE nor REVENANT_CACHE named, xmakew starts: " .. tostring(status) .. "\n" .. output)
        end
        if not trail_of(folder):find("globaldir=" .. shared .. "/xmake-global ", 1, true) then
            table.insert(found, "with neither named, xmake runs with the shared store: " .. trail_of(folder))
        end
        if target(path.join(root, ".cache", "xmake-global")) ~= path.join(shared, "xmake-global") then
            table.insert(found, "with neither named, the checkout's cache links to the shared store: " .. tostring(target(path.join(root, ".cache", "xmake-global"))))
        end
    end

    -- REVENANT_CACHE alone keeps the shared default store, and its cache is linked to that store as before.
    do
        local folder = fixtures.scratch()
        local root = checkout_of(folder, repository)
        local home = path.join(folder, "home")
        local shared = stub_into(path.join(home, ".revenant", "store"), launcher)
        local cache = path.join(folder, "cache-only")
        os.mkdir(cache)
        local status, output = run(folder, root, {HOME = home, REVENANT_STORE = "", REVENANT_CACHE = cache,
                                                  STUB_LOG = path.join(folder, "trail.txt")})
        if status ~= 0 then
            table.insert(found, "a REVENANT_CACHE without REVENANT_STORE starts with the shared store: " .. tostring(status) .. "\n" .. output)
        end
        if not trail_of(folder):find("globaldir=" .. shared .. "/xmake-global ", 1, true) then
            table.insert(found, "a REVENANT_CACHE without REVENANT_STORE runs with the shared store: " .. trail_of(folder))
        end
        if target(path.join(cache, "xmake-global")) ~= path.join(shared, "xmake-global") then
            table.insert(found, "a REVENANT_CACHE without REVENANT_STORE links its xmake-global to the shared store: " .. tostring(target(path.join(cache, "xmake-global"))))
        end
    end

    -- A cache an earlier xmakew linked into the shared store: those links are dropped when the
    -- caller names its own store, a link to anywhere else is left, and the shared store is untouched.
    do
        local folder = fixtures.scratch()
        local root = checkout_of(folder, repository)
        local home = path.join(folder, "home")
        local shared = path.join(home, ".revenant", "store")
        local store = stub_into(path.join(folder, "own-store"), launcher)
        local cache = path.join(folder, "linked-cache")
        local elsewhere = path.join(folder, "elsewhere")
        os.mkdir(cache)
        os.mkdir(path.join(elsewhere, "xmake-global"))
        os.mkdir(path.join(shared, "xmake"))
        os.mkdir(path.join(shared, "xmake-global"))
        io.writefile(path.join(shared, "sentinel.txt"), "shared store of an earlier run")
        os.vrunv("ln", {"-s", path.join(shared, "xmake"), path.join(cache, "xmake")})
        os.vrunv("ln", {"-s", path.join(elsewhere, "xmake-global"), path.join(cache, "xmake-global")})
        local before = os.iorunv("find", {shared}) or ""
        local status, output = run(folder, root, {HOME = home, REVENANT_STORE = store, REVENANT_CACHE = cache,
                                                  STUB_LOG = path.join(folder, "trail.txt")})
        if status ~= 0 then
            table.insert(found, "a cache linked into the shared store starts: " .. tostring(status) .. "\n" .. output)
        end
        if exists(path.join(cache, "xmake")) then
            table.insert(found, "the link of the cache to the shared store xmake is dropped: "
                .. tostring(target(path.join(cache, "xmake"))))
        end
        if target(path.join(cache, "xmake-global")) ~= path.join(elsewhere, "xmake-global") then
            table.insert(found, "a link of the cache to a place of its own is left alone: "
                .. tostring(target(path.join(cache, "xmake-global"))))
        end
        if not trail_of(folder):find("globaldir=" .. store .. "/xmake-global ", 1, true) then
            table.insert(found, "xmake runs with the caller's store, not the shared one: " .. trail_of(folder))
        end
        if (os.iorunv("find", {shared}) or "") ~= before then
            table.insert(found, "nothing is written to the shared store of an earlier run: " .. shared)
        end
    end

    -- A store named without a cache: the checkout's own cache links to that store.
    do
        local folder = fixtures.scratch()
        local root = checkout_of(folder, repository)
        local home = path.join(folder, "home")
        local store = stub_into(path.join(folder, "own-store"), launcher)
        local status, output = run(folder, root, {HOME = home, REVENANT_STORE = store, REVENANT_CACHE = "",
                                                  STUB_LOG = path.join(folder, "trail.txt")})
        if status ~= 0 then
            table.insert(found, "a caller that names only its store starts: " .. tostring(status) .. "\n" .. output)
        end
        if target(path.join(root, ".cache", "xmake-global")) ~= path.join(store, "xmake-global") then
            table.insert(found, "the checkout's own cache links to the store the caller named: " .. tostring(target(path.join(root, ".cache", "xmake-global"))))
        end
    end

    return found
end
