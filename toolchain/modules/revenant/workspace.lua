import("cache")

local SDK_VARIABLE = "REVENANT_GEN_SDK"
local CORPUS_VARIABLE = "REVENANT_CORPUS_ROOT"
local TASK_VARIABLE = "REVENANT_TASK"

function root()
    return path.directory(path.directory(path.normalize(path.absolute(os.scriptdir()))))
end

function home()
    return cache.root()
end

function task()
    local named = os.getenv(TASK_VARIABLE)
    if named and named ~= "" then
        return named
    end
    local folder = root()
    while true do
        if os.exists(path.join(folder, ".git")) then
            return path.filename(folder)
        end
        local parent = path.directory(folder)
        if not parent or parent == folder then
            return path.filename(root())
        end
        folder = parent
    end
end

function scratch()
    return path.join(home(), "scratch")
end

local function ensure(folder)
    if os.isdir(folder) then
        return
    end
    ensure(path.directory(folder))
    try { function () os.mkdir(folder) end }
end

function run(...)
    local folder = path.join(scratch(), task(), ...)
    ensure(folder)
    if not os.isdir(folder) then
        raise("workspace: cannot create %s", folder)
    end
    return folder
end

function fresh(name)
    local parent = run()
    for _ = 1, 100 do
        local folder = path.join(parent, string.format("%s.%06x", name, math.random(0, 0xffffff)))
        if not os.exists(folder) then
            os.mkdir(folder)
            return folder
        end
    end
    raise("workspace: no free folder %s.* under %s after 100 tries", name, parent)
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
    elseif command == "task" then
        print(task())
    elseif command == "run" then
        print(run(table.unpack(arguments)))
    elseif command == "fresh" and arguments[1] then
        print(fresh(arguments[1]))
    else
        raise("usage: xmake l toolchain/modules/revenant/workspace.lua sdk | corpus [path ...] | task | run [path ...] | fresh <name>")
    end
end
