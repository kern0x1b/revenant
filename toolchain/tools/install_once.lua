-- Runs one xmake command while holding a lock file, so that the first install of a package is
-- never raced by a second process. Usage: xmake lua install_once.lua <lockfile> <program> <arguments...>
-- The exit status of the command is this script's exit status.
--
-- TEMPORARY WORKAROUND, remove when upstream fixes the race: xmake-io/xmake package.lua:829 opens
-- cachedir/package.lock before creating cachedir, so two concurrent first installs can fail. Draft issue:
-- .cache/scratch/261/upstream-filelock.md
import("exclusive", {rootdir = path.join(os.scriptdir(), "..", "modules")})

function main(lockfile, program, ...)
    local arguments = {...}
    local status = exclusive.run(lockfile, "the install of " .. path.filename(lockfile), function ()
        return os.execv(program, arguments, {try = true})
    end)
    os.exit(tonumber(status) or 1)
end
