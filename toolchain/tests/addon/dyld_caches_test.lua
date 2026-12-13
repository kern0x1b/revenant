-- The checks of the dyld_caches module, run by the light suite. The tool that drives it (tools/dyld_caches.lua) only reads the
-- module and prints; its checks live here, with the other checks of the toolchain.
-- No check clones from a real volume: a source is a checkout made in this run's scratch, and the volumes that a
-- refusal needs are injected (opt.volume_of), so no check touches "/", /dev or another volume of this machine.
local caches = import("@addon.revenant.apple.dyld_caches", {anonymous = true})
local heavy = import("@addon.revenant.heavy", {anonymous = true})

local function write(file, text)
    os.mkdir(path.directory(file))
    io.writefile(file, text)
end

local function test_suite()
    local count = 0
    local function check(name, got, want)
        count = count + 1
        assert(got == want, string.format("test %s: got %s, want %s", name, tostring(got), tostring(want)))
    end
    local base = import("@addon.revenant.workspace", {anonymous = true}).fresh("dyld-caches")
    os.mkdir(base)
    -- the dyld folder of a checkout named in base: <base>/<name>/.cache/dyld
    local function dyld(name)
        return path.join(base, name, ".cache", "dyld")
    end
    -- a checkout of revenant in scratch: a git worktree that holds xmakew; returns its dyld folder
    local function checkout(name)
        local top = path.join(base, name)
        os.mkdir(top)
        io.writefile(path.join(top, "xmakew"), "")
        os.vrunv("git", {"init", "-q", top})
        return dyld(name)
    end
    local function cache(name, release, files)
        for file, text in pairs(files) do
            write(path.join(dyld(name), release, file), text)
        end
    end
    local function names(entries)
        local found = {}
        for _, entry in ipairs(entries) do
            table.insert(found, entry.release)
        end
        table.sort(found)
        return table.concat(found, " ")
    end
    local function exists(name, release, file)
        return os.isfile(path.join(dyld(name), release, file))
    end
    local function failure_of(action)
        local reason
        local done = try {
            function ()
                action()
                return true
            end,
            catch {
                function (errors)
                    reason = tostring(errors)
                end
            }
        }
        return not done, reason
    end
    local function staging_in(folder)
        return #os.dirs(path.join(folder, ".clone-*")) + #os.files(path.join(folder, ".clone-*"))
    end

    check("a shared cache without its source note is not complete, the harvest has not finished", (function () cache("m", "6.0", {dyld_shared_cache_armv7 = "a"}) return caches.complete(path.join(dyld("m"), "6.0")) end)(), false)
    check("a folder with a shared cache and its source note is complete", (function () cache("m", "6.0", {["dyld_shared_cache_armv7.source"] = "iPhone a"}) return caches.complete(path.join(dyld("m"), "6.0")) end)(), true)
    check("a folder with only the source note is not", (function () cache("m", "7.0", {["dyld_shared_cache_armv7.source"] = "x"}) return caches.complete(path.join(dyld("m"), "7.0")) end)(), false)
    check("a folder with a libraries folder is complete", (function () cache("m", "2.0", {["libraries_armv7/libSystem.dylib"] = "l"}) return caches.complete(path.join(dyld("m"), "2.0")) end)(), true)
    check("a folder that does not exist is not", caches.complete(path.join(dyld("m"), "9.9")), false)

    local listing = table.concat({"worktree /a/main", "HEAD 1111", "detached", "", "worktree /a/main/.claude/worktrees/one", "HEAD 2222", "branch refs/heads/x", ""}, "\n")
    local listed = caches.worktrees(listing)
    check("the listing names every worktree, the main one first", table.concat(listed, " "), "/a/main /a/main/.claude/worktrees/one")

    os.mkdir(path.join(base, "main", ".cache", "dyld"))
    os.mkdir(path.join(base, "wt", ".cache", "dyld"))
    os.mkdir(path.join(base, "wt", ".cache-pp", "dyld"))
    os.mkdir(path.join(base, "wt", ".cache-pp", "other"))
    os.mkdir(path.join(base, "bare"))
    local own = path.join(base, "wt", ".cache", "dyld")
    local order = caches.sources(own, table.concat({"worktree " .. path.join(base, "main"), "worktree " .. path.join(base, "wt"), "worktree " .. path.join(base, "bare")}, "\n"))
    local relative = {}
    for _, folder in ipairs(order) do
        table.insert(relative, path.relative(folder, base))
    end
    check("the sources are the main checkout's caches, then the others', and never this one", table.concat(relative, " "), path.join("main", ".cache", "dyld") .. " " .. path.join("wt", ".cache-pp", "dyld"))

    -- the volume of a folder in scratch is read from the volume it is on (the real df and diskutil, on paths this run made)
    local here_volume, a_volume = heavy.volume_of(base), heavy.volume_of(path.join(base, "wt"))
    check("a volume is named by its mount point", here_volume.mount ~= "" and here_volume.mount == a_volume.mount, true)
    check("the volume of the scratch is read as APFS", here_volume.apfs, true)

    checkout("a")
    checkout("b")
    cache("a", "6.0", {dyld_shared_cache_armv7 = "from a", ["dyld_shared_cache_armv7.source"] = "iPhone a", ["classes_armv7.json"] = "{a}", ["outside_armv7/libX.dylib"] = "x"})
    cache("a", "6.1.3", {dyld_shared_cache_armv7 = "a 613", ["dyld_shared_cache_armv7.source"] = "iPhone a"})
    cache("a", "7.0", {["dyld_shared_cache_armv7.source"] = "partial"})
    cache("a", ".hidden", {dyld_shared_cache_armv7 = "hidden"})
    cache("b", "6.0", {dyld_shared_cache_armv7 = "from b", ["dyld_shared_cache_armv7.source"] = "iPhone b"})
    cache("b", "5.0", {["libraries_armv7/libSystem.dylib"] = "old"})
    cache("b", "7.0", {dyld_shared_cache_armv7 = "b 70", ["dyld_shared_cache_armv7.source"] = "iPhone b"})
    cache("b", "8.0", {dyld_shared_cache_armv7 = "unfinished"})
    cache("here", "6.1.3", {dyld_shared_cache_armv7 = "mine", ["dyld_shared_cache_armv7.source"] = "iPhone here"})
    cache("here", "7.0", {["notes.txt"] = "unfinished"})
    local here = dyld("here")
    local sources = {dyld("a"), dyld("b")}
    local before = caches.identity(here)
    local cloned, skipped = caches.provision({here = here, sources = sources})
    check("the releases this checkout lacked were cloned, each from the first source that held it", names(cloned), "5.0 6.0")
    check("a release both sources hold comes from the first source", io.readfile(path.join(here, "6.0", "dyld_shared_cache_armv7")), "from a")
    check("the whole release folder is cloned, its inventory and outside libraries too", exists("here", "6.0", "classes_armv7.json") and exists("here", "6.0", "outside_armv7/libX.dylib"), true)
    check("an old release with a libraries folder is cloned", exists("here", "5.0", "libraries_armv7/libSystem.dylib"), true)
    check("a release this checkout already holds is left as it is", io.readfile(path.join(here, "6.1.3", "dyld_shared_cache_armv7")), "mine")
    check("a release a source holds without a cache is not cloned", os.exists(path.join(here, "7.0", "dyld_shared_cache_armv7.source")), false)
    check("a folder of this checkout that holds no cache is reported and left alone", skipped["7.0"] == path.join(here, "7.0") and exists("here", "7.0", "notes.txt"), true)
    check("a hidden folder is not a release", os.exists(path.join(here, ".hidden")), false)
    check("no staging folder is left behind", staging_in(here), 0)

    -- a source is refused unless it is a checkout's cache, before any volume is read or any copy is made
    local volume_reads = 0
    local function counted(folder)
        volume_reads = volume_reads + 1
        return {mount = "/vol", apfs = true}
    end
    local absent = path.join(base, "absent")
    local refused, reason = failure_of(function () caches.clone(absent, path.join(here, "9.9"), here, {volume_of = counted}) end)
    check("a missing source is refused", refused, true)
    check("the refusal names the source and why", reason ~= nil and reason:find(absent, 1, true) ~= nil and reason:find("does not exist", 1, true) ~= nil, true)

    cache("notcheck", "6.0", {dyld_shared_cache_armv7 = "not a checkout", ["dyld_shared_cache_armv7.source"] = "iPhone x"})
    local plain = dyld("notcheck") .. "/6.0"
    local plain_refused, plain_reason = failure_of(function () caches.clone(plain, path.join(here, "9.9"), here, {volume_of = counted}) end)
    check("a cache folder that is not a checkout's is refused", plain_refused, true)
    check("the refusal says it is not the cache of a checkout", plain_reason ~= nil and plain_reason:find("not the cache of a checkout", 1, true) ~= nil, true)
    check("a refused source is refused before any volume is read", volume_reads, 0)

    -- a source and a target on two volumes: refused by name before any copy
    local source = path.join(dyld("a"), "6.0")
    local function other_volume(folder)
        if folder:find(dyld("a"), 1, true) == 1 then
            return {mount = "/vol-a", apfs = true}
        end
        return {mount = "/vol-b", apfs = true}
    end
    local crossed, crossed_reason = failure_of(function () caches.clone(source, path.join(here, "9.9"), here, {volume_of = other_volume}) end)
    check("a source on another volume is refused", crossed, true)
    check("the refusal names the volume mismatch", crossed_reason ~= nil and crossed_reason:find("different volumes", 1, true) ~= nil, true)
    check("a refused clone leaves no staging folder or log", staging_in(here), 0)

    -- a volume that is not APFS is refused too: cp -c would copy the bytes there, source or target
    local function source_not_apfs(folder)
        return {mount = "/vol", apfs = folder:find(dyld("a"), 1, true) ~= 1}
    end
    local plain_source, plain_source_reason = failure_of(function () caches.clone(source, path.join(here, "9.9"), here, {volume_of = source_not_apfs}) end)
    check("a source on a volume that is not APFS is refused", plain_source, true)
    check("the refusal names APFS for the source", plain_source_reason ~= nil and plain_source_reason:find("is not APFS", 1, true) ~= nil, true)
    local function target_not_apfs(folder)
        return {mount = "/vol", apfs = folder:find(here, 1, true) ~= 1}
    end
    local plain_target, plain_target_reason = failure_of(function () caches.clone(source, path.join(here, "9.9"), here, {volume_of = target_not_apfs}) end)
    check("a target on a volume that is not APFS is refused", plain_target, true)
    check("the refusal names APFS for the cache of this checkout", plain_target_reason ~= nil and plain_target_reason:find("the cache of this checkout must be on APFS", 1, true) ~= nil, true)
    check("a refused clone leaves no release behind", os.exists(path.join(here, "9.9")), false)

    local stubborn = path.join(base, ".clone-stubborn")
    os.mkdir(path.join(stubborn, "inner"))
    write(path.join(stubborn, "inner", "file"), "x")
    os.execv("chmod", {"-R", "a-w", stubborn})
    caches.remove_staging(stubborn)
    check("a staging folder with a read-only directory is removed", not os.exists(stubborn), true)
    local stuck = path.join(base, ".clone-stuck")
    os.mkdir(stuck)
    write(path.join(stuck, "held"), "x")
    os.execv("chflags", {"uchg", path.join(stuck, "held")})
    local removal_refused, removal_reason = failure_of(function () caches.remove_staging(stuck) end)
    check("a staging folder that cannot be removed is refused", removal_refused, true)
    check("the refusal names the folder", removal_reason ~= nil and removal_reason:find("cannot remove the staging folder", 1, true) ~= nil, true)
    os.execv("chflags", {"nouchg", path.join(stuck, "held")})
    caches.remove_staging(stuck)

    -- a real clone of a checkout's release, on the volume of the scratch
    local tree_source = checkout("tree")
    write(path.join(tree_source, "6.0", "dyld_shared_cache_armv7"), "from tree")
    write(path.join(tree_source, "6.0", "dyld_shared_cache_armv7.source"), "iPhone tree")
    local tree_here = path.join(base, "tree-here")
    os.mkdir(tree_here)
    local tree_cloned = caches.provision({here = tree_here, sources = {tree_source}})
    check("a release folder is cloned copy-on-write (cp -cR)", #tree_cloned == 1, true)
    check("the cloned tree holds the cache and its note", io.readfile(path.join(tree_here, "6.0", "dyld_shared_cache_armv7")) == "from tree" and io.readfile(path.join(tree_here, "6.0", "dyld_shared_cache_armv7.source")) == "iPhone tree", true)
    check("a clone leaves no log", #os.files(path.join(tree_here, ".clone-*.log")), 0)
    local again = caches.provision({here = here, sources = sources})
    check("a second run clones nothing", #again, 0)
    check("a release whose harvest has not finished is not cloned", os.exists(path.join(here, "8.0")), false)
    check("a warm run says that there is nothing to clone", table.concat(caches.report_lines(again, {}), "\n"), "dyld caches: nothing to clone, this checkout holds every cache the others hold")
    check("a skipped folder is named, with its release", table.concat(caches.report_lines({}, {["7.0"] = "/x/7.0"}), "\n"):find("/x/7.0 holds no cache, so iOS 7.0 was not cloned over it", 1, true) ~= nil, true)
    check("a cloned release is named with its source", table.concat(caches.report_lines({{release = "6.0", from = "/y"}}, {}), "\n"), "dyld caches: cloned iOS 6.0 from /y (copy on write, no disk)")

    local stale, fresh = path.join(here, ".clone-stale"), path.join(here, ".clone-fresh")
    os.mkdir(stale)
    os.mkdir(fresh)
    os.vrunv("touch", {"-t", "200001010000", stale})
    caches.provision({here = here, sources = sources})
    check("a staging folder left long ago is removed", os.isdir(stale), false)
    check("a recent staging folder is left to the process that made it", os.isdir(fresh), true)

    local after = caches.identity(here)
    check("the identity changes when a release arrives", before ~= after, true)
    check("the identity of the same content is the same", caches.identity(here), after)
    write(path.join(here, "6.0", "classes_armv7.json"), "{changed}")
    check("the identity changes when a file of a release changes", caches.identity(here) ~= after, true)
    check("the identity names the release and the file", caches.identity(here):find("6.0 classes_armv7.json", 1, true) ~= nil, true)
    check("an incomplete folder is not part of the identity", caches.identity(here):find("7.0", 1, true) == nil, true)

    os.tryrm(base)
    print("dyld_caches: %d tests passed", count)
end

function failures(opt)
    local found = {}
    try {
        function ()
            test_suite()
        end,
        catch {
            function (raised)
                table.insert(found, tostring(raised))
            end
        }
    }
    return found
end
