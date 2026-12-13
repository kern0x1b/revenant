-- A fresh linked worktree gets the device release its build reads from the main checkout, at configure, with no
-- step by hand. ./xmakew gives the worktree its own cache (REVENANT_CACHE), so the release is cloned into that
-- cache from the main checkout's; and when no checkout holds the release, configure stops and names the download.
import("fixtures")

local function write(file, text)
    os.mkdir(path.directory(file))
    io.writefile(file, text)
end

function failures(arguments)
    local found = {}
    local folder = fixtures.scratch()
    local repository = fixtures.empty_repository(folder)
    local linked = path.join(folder, "linked")
    os.vrunv("git", {"-C", repository, "worktree", "add", "-q", linked, "-b", "linked"})

    -- a checkout of revenant holds xmakew at its top: the clone takes its releases only from one
    write(path.join(repository, "xmakew"), "")
    local main_release = path.join(repository, ".cache", "dyld", "6.1.3")
    write(path.join(main_release, "classes_armv7.json"), "{\"classes\":true}")
    write(path.join(main_release, "libraries_armv7", "libX.dylib"), "library")

    local caches = import("apple.dyld_caches", {rootdir = arguments.modules, anonymous = true})
    if not caches.configure then
        table.insert(found, "the dyld_caches module has no configure step, so a fresh linked worktree has no device release until it is copied by hand")
        return found
    end

    local own = path.join(linked, ".cache")
    local previous = os.getenv("REVENANT_CACHE")
    os.setenv("REVENANT_CACHE", own)
    local sources = {path.join(repository, ".cache", "dyld")}
    local failure = fixtures.refusal(function ()
        caches.configure({here = path.join(own, "dyld"), sources = sources})
    end)
    if failure then
        table.insert(found, "configure of a fresh linked worktree failed although the main checkout holds the release: " .. failure)
    elseif not os.isfile(path.join(own, "dyld", "6.1.3", "classes_armv7.json")) then
        table.insert(found, "configure did not clone the device release into the worktree's own cache")
    end

    local bare = path.join(folder, "no-source", "dyld")
    local missing = fixtures.refusal(function ()
        caches.configure({here = bare, sources = {}})
    end)
    if not missing or not missing:find("./xmakew firmware -P . --arch=armv7 fetch 6.1.3", 1, true) then
        table.insert(found, "a device release that no checkout holds stops configure and names the download command: " .. tostring(missing))
    end

    os.setenv("REVENANT_CACHE", previous or "")
    return found
end
