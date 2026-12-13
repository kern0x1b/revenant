-- The slices of a universal package resolve the commit of the main architecture's lock section. The light suite
-- checks the copy of the section the slices are configured from, with a local git repository of two commits.
import("fixtures")

local function git(folder, args)
    return os.iorunv("git", table.join({"-C", folder, "-c", "user.name=revenant", "-c", "user.email=revenant@invalid"}, args)):trim()
end

local function commit(repo, text)
    io.writefile(path.join(repo, "recipe.lua"), text)
    git(repo, {"add", "recipe.lua"})
    git(repo, {"commit", "-q", "-m", text})
    return git(repo, {"rev-parse", "HEAD"})
end

local function section(commit_sha, repo)
    return {["revenant@llvm 23.1.3#f56260b5"] = {repo = {url = repo, commit = commit_sha}, version = "23.1.3"}}
end

local function write_lock(file, sections)
    local lock = {__meta__ = {version = "1.0"}}
    for key, value in pairs(sections) do
        lock[key] = value
    end
    io.writefile(file, string.serialize(lock, {orderkeys = true}))
end

function failures(opt)
    local found = {}
    local packaging = import("@addon.revenant.packaging", {anonymous = true})
    local folder = fixtures.scratch()
    local repo = path.join(folder, "recipes")
    os.mkdir(repo)
    git(repo, {"init", "-q"})
    local older = commit(repo, "v1")
    local newer = commit(repo, "v2")
    local lockfile = path.join(folder, "xmake-requires.lock")
    local function sync(architectures, requires_lock)
        packaging.sync_slice_locks({lockfile = lockfile, requires_lock = requires_lock, plat = "iphoneos", arch = "armv7", architectures = architectures})
    end
    local function commit_of(key)
        local lock = io.load(lockfile)
        return lock[key] and lock[key]["revenant@llvm 23.1.3#f56260b5"].repo.commit
    end

    write_lock(lockfile, {["iphoneos|armv7"] = section(older, repo)})
    sync({"armv7", "arm64"}, true)
    if commit_of("iphoneos|arm64") ~= older then
        table.insert(found, "the arm64 slice's section names the pinned commit " .. older .. ", got " .. tostring(commit_of("iphoneos|arm64")))
    end
    if git(repo, {"show", commit_of("iphoneos|arm64") .. ":recipe.lua"}) ~= "v1" then
        table.insert(found, "the arm64 slice resolves the older recipes")
    end
    if commit_of("iphoneos|arm64") ~= commit_of("iphoneos|armv7") then
        table.insert(found, "the two slices name the same commit")
    end

    write_lock(lockfile, {["iphoneos|armv7"] = section(newer, repo), ["iphoneos|arm64"] = section(older, repo)})
    sync({"armv7", "arm64"}, true)
    if commit_of("iphoneos|arm64") ~= newer then
        table.insert(found, "when the main section's pin moves, the arm64 slice follows it, got " .. tostring(commit_of("iphoneos|arm64")))
    end
    if git(repo, {"show", commit_of("iphoneos|arm64") .. ":recipe.lua"}) ~= "v2" then
        table.insert(found, "the moved arm64 slice resolves the newer recipes")
    end

    write_lock(lockfile, {["iphoneos|arm64"] = section(older, repo)})
    local refused = fixtures.refusal(function () sync({"armv7", "arm64"}, true) end)
    if not refused or not refused:find("has no [\"iphoneos|armv7\"] section", 1, true) then
        table.insert(found, "a lock that locks its packages but has no section for the main architecture is refused before a slice: " .. tostring(refused))
    end
    if commit_of("iphoneos|armv7") ~= nil then
        table.insert(found, "the refused lock is not written")
    end

    write_lock(lockfile, {["iphoneos|armv7"] = section(older, repo)})
    sync({"armv7", "arm64"}, false)
    if commit_of("iphoneos|arm64") ~= nil then
        table.insert(found, "a project that does not lock its packages gets no slice sections")
    end

    local single = path.join(folder, "single.lock")
    local refused_single = fixtures.refusal(function ()
        packaging.sync_slice_locks({lockfile = single, requires_lock = true, plat = "iphoneos", arch = "armv7", architectures = {"armv7"}})
    end)
    if refused_single or os.isfile(single) then
        table.insert(found, "a package with no slice needs no lock section and writes none")
    end

    os.tryrm(folder)
    return found
end
