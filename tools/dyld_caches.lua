local caches = import("@addon.revenant.apple.dyld_caches", {anonymous = true})

local USAGE = [=[usage: ./xmakew l -P . tools/dyld_caches.lua [clone]

clone  (the default) gives this checkout every device cache a checkout of this repository holds and this one lacks: each
       release folder of a .cache*/dyld folder of the main checkout or of another worktree is cloned copy-on-write
       into this checkout's .cache/dyld; a folder this checkout already has is left alone, and so is one that holds no cache]=]

local function report(cloned, skipped)
    for _, line in ipairs(caches.report_lines(cloned, skipped)) do
        print("%s", line)
    end
end

function main(command)
    if command and command ~= "clone" then
        raise("%s", USAGE)
    end
    report(caches.provision())
end
