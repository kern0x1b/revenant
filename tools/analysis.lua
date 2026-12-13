import("core.base.process")

local analysis

local root = path.absolute(path.directory(os.scriptdir()))

local USAGE = [=[usage: ./xmakew l -P . tools/analysis.lua [sync | restore | publish | copy restore|publish <folder>...]

restore  gives this checkout the Backports analysis it lacks: for each installed iPhoneOS SDK, the files of the facts folder
         (.cache/backports/<key>) that the shared store holds under the same content key are cloned copy-on-write into this
         checkout's .cache; a file the checkout already has is left alone
publish  is the other way round: what this checkout holds under a key and the store lacks is cloned into the store, so that
         the next checkout, or the next worktree of a worker, starts warm
sync     (the default) is restore, then publish
copy     does one of the two for the folders it names (backports/<key>, relative to the cache and the store),
         without looking for an SDK; the tests start it twice at once

A key is the content of the SDK, the toolchain and the facts tools (frameworks/Backports/tools/sdk.lua), so a file stored under
it is the file any checkout would compute.]=]

local function sdkfiles()
    return import("sdk", {rootdir = path.join(root, "frameworks", "Backports", "tools"), anonymous = true})
end

local function report(verb, moved, source)
    local lines = analysis.lines_of(verb, moved, source)
    if #lines == 0 then
        print("analysis cache: nothing to %s", verb == "restored" and "restore" or "publish")
    end
    for _, line in ipairs(lines) do
        print("%s", line)
    end
end

function main(command, direction, ...)
    -- imported here, once the project is loaded: a name import at the top of the script runs before its moduledirs apply
    analysis = import("analysis_cache", {anonymous = true})
    if command == "copy" then
        local named = {...}
        if (direction ~= "restore" and direction ~= "publish") or #named == 0 then
            raise("%s", USAGE)
        end
        if direction == "restore" then
            report("restored", analysis.restore(named), "from the store")
        else
            report("published", analysis.publish(named), "to the store")
        end
        return
    end
    if command and command ~= "sync" and command ~= "restore" and command ~= "publish" then
        raise("%s", USAGE)
    end
    local folders = analysis.folders(sdkfiles())
    if #folders == 0 then
        print("analysis cache: no iPhoneOS SDK is installed in the store, so there is no key to share")
        return
    end
    if command ~= "publish" then
        report("restored", analysis.restore(folders), "from the store")
    end
    if command ~= "restore" then
        report("published", analysis.publish(folders), "to the store")
    end
end
