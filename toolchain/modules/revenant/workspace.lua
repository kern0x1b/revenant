import("core.project.config")
import("cache")

local SDK_VARIABLE = "REVENANT_GEN_SDK"
local CORPUS_VARIABLE = "REVENANT_CORPUS_ROOT"

function home()
    return cache.root()
end

function scratch()
    return path.join(config.builddir({absolute = true}), "scratch")
end

function run(...)
    local folder = path.join(scratch(), ...)
    os.mkdir(folder)
    return folder
end

function fresh(name)
    local folder = path.join(scratch(), name .. "." .. hash.uuid4():sub(1, 8):lower())
    os.mkdir(folder)
    return folder
end

function corpus(...)
    local folder = os.getenv(CORPUS_VARIABLE) or path.join(home(), "corpus")
    if not os.isdir(folder) then
        raise("workspace: no corpus at %s; set %s to it", folder, CORPUS_VARIABLE)
    end
    local parts = {...}
    local wanted = path.join(folder, table.unpack(parts))
    if #parts > 0 and not os.exists(wanted) then
        raise("workspace: the corpus at %s has no %s", folder, path.relative(wanted, folder))
    end
    return wanted
end

function sdk()
    local named = os.getenv(SDK_VARIABLE)
    if not named or named == "" then
        raise("workspace: %s is unset; the xmake test target that runs this script sets it from its iphoneos-sdk package", SDK_VARIABLE)
    end
    if not os.isfile(path.join(named, "SDKSettings.json")) then
        raise("workspace: %s is %s, which holds no SDKSettings.json, so it is not an iPhoneOS SDK", SDK_VARIABLE, named)
    end
    return path.absolute(named)
end

function main(command, ...)
    local arguments = {...}
    if command == "sdk" then
        print(sdk())
    elseif command == "corpus" then
        print(corpus(table.unpack(arguments)))
    elseif command == "run" then
        print(run(table.unpack(arguments)))
    elseif command == "fresh" and arguments[1] then
        print(fresh(arguments[1]))
    else
        raise("usage: xmake l toolchain/modules/revenant/workspace.lua sdk | corpus [path ...] | run [path ...] | fresh <name>")
    end
end
