-- Claims this checkout's build folder in the shared cache: writes the owner file that names the checkout, so that
-- cache.stale_builds (tools/clean.lua, tools/own_folders.lua) finds the folder once the checkout is gone.
-- ./xmakew runs it before every command; xmake.lua cannot do it (an import or a write there stops the addons).

local USAGE = [=[usage: ./xmakew l -P . tools/claim_build.lua [root]
without an argument the folder is claimed; with root it prints the build folder of this checkout]=]

function main(command)
    local cache = import("@addon.revenant.cache", {anonymous = true})
    local project = os.projectdir()
    if command == "root" then
        print("%s", cache.build_root(project))
        return
    end
    if command then
        raise("%s", USAGE)
    end
    local folder = cache.claim_build(project)
    if folder then
        print("%s", folder)
    end
end
