-- Sets the cached clone of a remote package repository in a config folder to the checkout's commit (issue #272).
--
-- xmake resolves a requirement that the lock does not cover from the cached clone's HEAD, and a clone that was current
-- once is not refreshed by xmake's own update (repository.lua, pulled()). So the clone is pinned to the checkout's commit
-- before resolving: in the project's config folder, and in each slice's XMAKE_CONFIGDIR before the slice configures.
-- A failure raises; there is no fallback to the clone as it is.
import("core.package.repository")

-- the commit the checkout at root is on
function commit(root)
    return os.iorunv("git", {"rev-parse", "HEAD"}, {curdir = root}):trim()
end

-- the url of the checkout's origin: the remote its own clones come from
function origin_url(root)
    local url = os.iorunv("git", {"remote", "get-url", "origin"}, {curdir = root}):trim()
    if url == "" then
        raise("the checkout %s has no origin, so its repository cannot be matched to the lock", root)
    end
    return url
end

-- the name of the declared repository with this url, or nil
function declared_name(url)
    for _, is_global in ipairs({false, true}) do
        for _, instance in ipairs(repository.repositories({global = is_global}) or {}) do
            if instance:url() == url then
                return instance:name()
            end
        end
    end
end

-- pins the clone of the repository at url in configdir to the commit; a directory url is used as it is and needs nothing
function pin(configdir, url, sha)
    if os.isdir(url) then
        return
    end
    local name = declared_name(url)
    if not name then
        raise("no declared repository has the url %s, so its clone in %s cannot be pinned", url, configdir)
    end
    local repodir = path.join(configdir, "repositories", name)
    if not os.isdir(repodir) then
        os.mkdir(path.directory(repodir))
        os.vrunv("git", {"clone", "-q", url, repodir})
    end
    local origin = os.iorunv("git", {"remote", "get-url", "origin"}, {curdir = repodir}):trim()
    if origin ~= url then
        raise("the clone %s has the origin %s, not the declared url %s: remove it to clone again", repodir, origin, url)
    end
    os.vrunv("git", {"fetch", "-q", "origin", sha}, {curdir = repodir})
    os.vrunv("git", {"checkout", "-q", "--detach", sha}, {curdir = repodir})
    return repodir
end
