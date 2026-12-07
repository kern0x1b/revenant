local function cache()
    return import("@addon.revenant.cache", {anonymous = true})
end

local function retention()
    return import("@addon.revenant.retention", {anonymous = true})
end

local function cleaning()
    return import("@addon.revenant.cleaning", {anonymous = true})
end

local function store_retention()
    return import("@addon.revenant.store_retention", {anonymous = true})
end

local function checkout()
    return path.directory(os.scriptdir())
end

local function size(folder)
    local out = try { function () return os.iorunv("du", {"-sk", folder}) end }
    return tonumber(out and out:match("^(%d+)")) or 0
end

local function human(kib)
    if kib >= 1024 * 1024 then
        return string.format("%.1fG", kib / 1024 / 1024)
    elseif kib >= 1024 then
        return string.format("%.1fM", kib / 1024)
    end
    return string.format("%dK", kib)
end

local function physical(folder, real_path)
    local head, rest = path.normalize(path.absolute(folder)), {}
    while not os.isdir(head) do
        table.insert(rest, 1, path.filename(head))
        head = path.directory(head)
    end
    return (path.join(real_path(head), table.unpack(rest)):gsub("/+$", "")) .. "/"
end

function overlaps(root, store, real_path)
    local cached, stored = physical(root, real_path), physical(store, real_path)
    return cached:startswith(stored) or stored:startswith(cached)
end

local function unlink_shared(root, dry)
    for _, name in ipairs({"xmake", "xmake-global"}) do
        local link = path.join(root, name)
        if os.islink(link) then
            print("%s the link %s to the shared store, which stays", dry and "would remove" or "removing", link)
            if not dry then
                os.vrunv("rm", {"-f", link})
            end
        end
    end
end

local DAY = 24 * 60 * 60

local function total_of(entries)
    local total = 0
    for _, entry in ipairs(entries) do
        total = total + (entry.kib or 0)
    end
    return total
end

local function store_report()
    local store = cache().store()
    local report = store_retention().sweep(store, {sizes = true})
    if report.error then
        raise("store: %s", report.error)
    end
    local unused = table.join(report.removed, report.waiting)
    table.sort(unused, function (a, b) return a.folder < b.folder end)
    for _, entry in ipairs(unused) do
        print("unused %8s  %s: %s; %s", human(entry.kib or 0), path.relative(entry.folder, store), entry.why,
              os.time() < entry.due and "goes " .. os.date("%Y-%m-%d", entry.due) .. " at the earliest" or "its term is over")
    end
    print("store %s: %d installs and build folders have no live user, %s by du (clones make that an upper bound); %d are kept; a dry run removes nothing",
          store, #unused, human(total_of(unused)), #report.kept)
end

-- the run before a command passes every, and says nothing when it has nothing to tell
local function store_sweep(every)
    local store = cache().store()
    local report = store_retention().sweep(store, {remove = true, every = every, sizes = not every})
    if report.skipped then
        return
    end
    if report.error then
        raise("store: %s", report.error)
    end
    for _, entry in ipairs(report.removed) do
        print("removed %s from the store: %s", path.relative(entry.folder, store), entry.why)
    end
    if every and #report.removed == 0 then
        return
    end
    print("store %s: removed %d installs and build folders%s; %d without a live user wait for their term; %d are kept",
          store, #report.removed, every and "" or ", " .. human(total_of(report.removed)) .. " by du", #report.waiting, #report.kept)
end

local function prune(dry)
    local firmware = cache().prune_firmware(cache().root(), {dry = dry})
    for _, folder in ipairs(firmware) do
        print("%s %s", dry and "would remove" or "removed", folder)
    end
    print("%s %d firmware entries that the kept releases do not need", dry and "would remove" or "removed", #firmware)
end

local function scratch(dry)
    -- the sweep first: without a listing of what runs, the firmware is not pruned either
    local report = retention().sweep(cache().root(), {checkout = checkout(), dry = dry, scratch = cache().scratch_root()})
    if report.error then
        raise("scratch: %s", report.error)
    end
    prune(dry)
    for _, item in ipairs(report.kept) do
        print("kept     %s: %s", path.filename(item.folder), item.why)
    end
    for _, folder in ipairs(report.removed) do
        print("%s %s", dry and "would remove" or "removed", folder)
    end
    if dry then
        print("would remove %d scratch folders; kept %d", #report.removed, #report.kept)
    else
        print("removed %d scratch folders; kept %d; freed %s of disk, by the free space before and after (du overstates clones)",
              #report.removed, #report.kept, human(report.freed_kib))
    end
end

function main(...)
    local arguments = {...}
    local level, dry = "default", false
    for _, argument in ipairs(arguments) do
        if argument == "--all" then
            level = "all"
        elseif argument == "--scratch" then
            level = "scratch"
        elseif argument == "--dry-run" or argument == "-n" then
            dry = true
        else
            raise("usage: ./xmakew l tools/clean.lua [--all | --scratch] [--dry-run]")
        end
    end
    if level == "all" then
        local root, store = cache().root(), cache().store()
        if overlaps(root, store, retention().real_path) then
            raise("--all would delete the package store: the cache %s is the store %s, lies inside it or contains it", root, store)
        end
    end
    if dry then
        store_report()
    else
        store_sweep(level == "scratch" and DAY or nil)
    end
    -- A build folder whose checkout is gone is nobody's: it goes with the default and the --all levels.
    for _, stale in ipairs(cache().stale_builds()) do
        local why = stale.owner and ("its checkout " .. stale.owner .. " is gone") or "it names no checkout"
        if dry then
            print("would remove the build folder %s: %s", stale.folder, why)
        else
            os.tryrm(stale.folder)
            print("removed the build folder %s: %s", stale.folder, why)
        end
    end
    if level == "scratch" then
        return scratch(dry)
    end
    local report = cleaning().run(level, {checkout = cache().checkout(), root = cache().root(), dry = dry, size = size})
    if report.error then
        raise("clean: %s", report.error)
    end
    if level == "all" then
        unlink_shared(cache().root(), dry)
    end
    local total = 0
    for _, item in ipairs(report.kept) do
        print("kept     %s: %s", item.folder, item.why)
    end
    for _, item in ipairs(report.removed) do
        total = total + item.kib
        print("%s %8s  %s", dry and "would remove" or "removing", human(item.kib), item.folder)
    end
    local kept = {
        default = "the xmake binaries, what the store still has a use for, the data under " .. cache().root() .. " and what is in use",
        all = "what is in use (" .. #report.kept .. " kept)"
    }
    print("%s %s; kept %s", dry and "would free" or "freed", human(total), kept[level])
end
