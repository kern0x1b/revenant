local ROOT_VARIABLE = "REVENANT_CACHE"
local STORE_VARIABLE = "REVENANT_STORE"
local ARCHITECTURE = "armv7"
local resolved = {}

local function checkout_of(from)
    local common = try { function () return os.iorunv("git", {"-C", from, "rev-parse", "--path-format=absolute", "--git-common-dir"}):trim() end }
    if common and common ~= "" then
        return path.directory(common)
    end
    return path.directory(path.directory(path.normalize(path.absolute(os.scriptdir()))))
end

function checkout(from)
    if from then
        return checkout_of(from)
    end
    resolved.checkout = resolved.checkout or checkout_of(os.scriptdir())
    return resolved.checkout
end

function root()
    local named = os.getenv(ROOT_VARIABLE)
    if named and named ~= "" then
        return path.absolute(named)
    end
    return path.join(checkout(), ".cache")
end

function store()
    local named = os.getenv(STORE_VARIABLE)
    if named and named ~= "" then
        if not path.is_absolute(named) then
            raise("%s is %q, which is not an absolute path", STORE_VARIABLE, named)
        end
        return path.normalize(named)
    end
    local home = os.getenv("HOME")
    if not home or home == "" then
        raise("HOME is unset, so the shared store has no default place: set %s", STORE_VARIABLE)
    end
    return path.join(home, ".revenant", "store")
end

-- the free kilobytes of the volume that holds folder, as df reports them
local function free_kib(folder)
    local row = nil
    for line in os.iorunv("df", {"-k", folder}):gmatch("[^\n]+") do
        row = line
    end
    local fields = {}
    for word in row:gmatch("%S+") do
        table.insert(fields, word)
    end
    return tonumber(fields[4])
end

function reserve(bytes, what, opt)
    opt = opt or {}
    local base = opt.root or root()
    os.mkdir(base)
    local free = (opt.free_kib or free_kib)(base) * 1024
    if bytes > free then
        raise("cache: %s needs %.2f GB, and the volume of %s has %.2f GB free", what, bytes / 1e9, base, free / 1e9)
    end
end
