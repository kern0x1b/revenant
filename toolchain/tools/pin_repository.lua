-- Pins the cached clones of the remote repositories that the project's lock names (issue #272).
--
-- The repository of the checkout (its origin url) goes to the checkout's commit, so a requirement not yet locked resolves
-- at the checkout. Every other remote goes to the commit its lock entries name, which must agree; xmake-repo, for one,
-- keeps the commit it was locked at.
--
-- usage, from the project folder (the config folder comes from xmake: XMAKE_CONFIGDIR, or the project's .xmake):
--     xmake lua toolchain/tools/pin_repository.lua <checkout> <lockfile>
--
-- an absent lock names no repository, so nothing is pinned; the configure then writes the lock (xmakew: --require=y)
function main(root, lockfile)
    local pin = import("repo_pin", {rootdir = path.join(os.scriptdir(), "..", "modules", "revenant"), anonymous = true})
    local config = import("core.project.config")
    if not os.isfile(lockfile) then
        return
    end
    local checkout = pin.commit(root)
    local origin = pin.origin_url(root)
    local locked = {}
    local names_checkout = false
    for key, entries in pairs(io.load(lockfile)) do
        if key ~= "__meta__" then
            for entry, item in pairs(entries) do
                if item.repo and item.repo.url == origin then
                    names_checkout = true
                elseif item.repo and item.repo.url then
                    local seen = locked[item.repo.url]
                    if seen and seen.commit ~= item.repo.commit then
                        raise("the lock names %s at two commits, %s (%s) and %s (%s): one of them must go", item.repo.url,
                            seen.commit, seen.entry, item.repo.commit, entry)
                    end
                    locked[item.repo.url] = {commit = item.repo.commit, entry = entry}
                end
            end
        end
    end
    local configdir = config.directory()
    if names_checkout then
        pin.pin(configdir, origin, checkout)
    end
    for url, item in pairs(locked) do
        pin.pin(configdir, url, item.commit)
    end
end
