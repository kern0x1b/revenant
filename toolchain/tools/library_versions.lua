-- Checks the dylibs under a list of files or folders: no library in the set may require from another library in the set
-- a higher compatibility version than that one provides. The check itself is apple/library_versions.lua.
--
-- `xmake l -P . toolchain/tools/library_versions.lua <path>...`

local library_versions = import("apple.library_versions", {rootdir = path.join(os.scriptdir(), "..", "modules", "revenant"), anonymous = true})

function main(...)
    local paths = {...}
    if #paths == 0 then
        raise("library_versions.lua checks a list of files or folders for dylib compatibility versions: give it at least one path")
    end
    local files = library_versions.require_set(paths)
    library_versions.check(files)
    print("library versions: ok (%d dylibs)", #files)
end
