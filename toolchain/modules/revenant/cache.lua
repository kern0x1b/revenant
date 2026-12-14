local ROOT_VARIABLE = "REVENANT_CACHE"
local STORE_VARIABLE = "REVENANT_STORE"
local BUILD_OUTPUTS = {".xmake", "build"}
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

-- The top folder of the working tree that holds `from` (by default the one this file is in): a linked
-- worktree is its own checkout here, not the main one.
local function working_tree_of(from)
    local top = try { function () return os.iorunv("git", {"-C", from, "rev-parse", "--show-toplevel"}):trim() end }
    if top and top ~= "" then
        return path.normalize(top)
    end
    return path.directory(path.directory(path.normalize(path.absolute(from))))
end

-- The cache of a checkout: its own .cache, as xmake sets REVENANT_CACHE for a linked worktree. Each
-- checkout writes its scratch, its downloads and its device caches there.
function root_of(from)
    local named = os.getenv(ROOT_VARIABLE)
    if named and named ~= "" then
        return path.absolute(named)
    end
    return path.join(working_tree_of(from or os.scriptdir()), ".cache")
end

function root()
    return root_of()
end

function store()
    local named = os.getenv(STORE_VARIABLE)
    if named and named ~= "" then
        if not path.is_absolute(named) then
            raise("%s is %q, which is not an absolute path", STORE_VARIABLE, named)
        end
        return path.normalize(named)
    end
    return root()
end

local function worktrees_of(from)
    local roots = {}
    local out = try { function () return os.iorunv("git", {"-C", from, "worktree", "list", "--porcelain"}) end }
    for line in (out or ""):gmatch("[^\n]+") do
        local listed = line:match("^worktree (.+)$")
        if listed and os.isdir(listed) then
            table.insert(roots, listed)
        end
    end
    if #roots == 0 then
        table.insert(roots, from)
    end
    return roots
end

function worktrees(from)
    return worktrees_of(checkout(from))
end

local function ignored(root, folder)
    local relative = path.relative(folder, root)
    local tracked = try { function () return os.iorunv("git", {"-C", root, "ls-files", "--", relative}) end }
    if tracked == nil or tracked:trim() ~= "" then
        return false
    end
    return os.execv("git", {"-C", root, "check-ignore", "-q", relative}, {try = true}) == 0
end

function build_outputs(from)
    local found = {}
    for _, root in ipairs(worktrees_of(checkout(from))) do
        local parents = {root}
        for _, member in ipairs(os.dirs(path.join(root, "*"))) do
            table.insert(parents, member)
        end
        for _, framework in ipairs(os.dirs(path.join(root, "frameworks", "*"))) do
            table.insert(parents, framework)
        end
        for _, parent in ipairs(parents) do
            for _, name in ipairs(BUILD_OUTPUTS) do
                local folder = path.join(parent, name)
                if os.isdir(folder) and ignored(root, folder) then
                    table.insert(found, {folder = folder, worktree = root})
                end
            end
        end
    end
    return found
end
