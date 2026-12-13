-- Pins the cached clones of the remote repositories that the project's lock names to the checkout's commit (issue #272).
--
-- usage, from the project folder (the config folder comes from xmake: XMAKE_CONFIGDIR, or the project's .xmake):
--     xmake lua toolchain/tools/pin_repository.lua <checkout> <lockfile>
--
-- an absent lock names no repository, so nothing is pinned; the configure then writes the lock (xmakew: --require=y)
function main(root, lockfile)
    local pin = import("repo_pin", {rootdir = path.join(os.scriptdir(), "..", "modules"), anonymous = true})
    local config = import("core.project.config")
    if not os.isfile(lockfile) then
        return
    end
    local sha = pin.commit(root)
    local configdir = config.directory()
    local urls = {}
    for key, entries in pairs(io.load(lockfile)) do
        if key ~= "__meta__" then
            for _, item in pairs(entries) do
                if item.repo and item.repo.url then
                    urls[item.repo.url] = true
                end
            end
        end
    end
    for url in pairs(urls) do
        pin.pin(configdir, url, sha)
    end
end
