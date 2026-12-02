import("byteorder")
import("retention")

local RETENTION_DAYS = 7
local HASH = string.rep("%x", 32)

local function places(store)
    local globaldir = path.join(store, "xmake-global", ".xmake")
    return {
        globaldir = globaldir,
        packages = path.join(globaldir, "packages"),
        cache = path.join(globaldir, "cache", "packages"),
        users = path.join(globaldir, "users"),
        lock = path.join(globaldir, "users.lock"),
        marks = path.join(globaldir, "unused.txt"),
        swept = path.join(globaldir, "swept.txt"),
        roots = path.join(store, "roots")
    }
end

local function buildhash(entry)
    return entry:match("^(" .. HASH .. ")$") or entry:match("^(" .. HASH .. ")%.g%x+$")
end

local function relative_to(prefixes, file)
    for _, prefix in ipairs(prefixes) do
        if file:startswith(prefix .. "/") then
            return file:sub(#prefix + 2)
        end
    end
end

-- <letter>/<name>/<version>/<entry> of a path below the packages directory
local function entry_of(relative)
    return relative and relative:match("^([^/]+/[^/]+/[^/]+/[^/]+)")
end

-- every install is a directory; <hash> may instead be a link to the <hash>.g<token> beside it
local function installs(root)
    local units, aliases = {}, {}
    for _, entry in ipairs(os.filedirs(path.join(root, "*", "*", "*", "*"))) do
        local relative = path.unix(path.relative(entry, root))
        if buildhash(path.filename(entry)) then
            if os.islink(entry) then
                aliases[relative] = path.unix(path.join(path.directory(relative), path.filename(os.readlink(entry))))
            elseif os.isdir(entry) then
                units[relative] = {folder = entry, hash = buildhash(path.filename(entry))}
            end
        end
    end
    return units, aliases
end

local function user_records(folder)
    local records = {}
    for _, file in ipairs(os.files(path.join(folder, "*.txt"))) do
        local record = io.load(file)
        if not record or not record.project or not record.sets then
            raise("%s is not a record of a project's installs, so what it holds is unknown", file)
        end
        table.insert(records, record)
    end
    return records
end

local function pinned(folder)
    local names = {}
    for _, file in ipairs(os.files(path.join(folder, "*.txt"))) do
        for line in io.readfile(file):gmatch("[^\r\n]+") do
            local name = line:trim()
            if name ~= "" and not name:startswith("#") then
                names[name] = path.filename(file)
            end
        end
    end
    return names
end

local function references(unit)
    local file = path.join(unit.folder, "references.txt")
    return os.isfile(file) and io.load(file) or {}
end

local function manifest(unit)
    local file = path.join(unit.folder, "manifest.txt")
    return os.isfile(file) and io.load(file) or {}
end

-- thin Mach-O of either width and byte order, and universal
local MACH_O = {
    ["\xfe\xed\xfa\xce"] = true, ["\xce\xfa\xed\xfe"] = true,
    ["\xfe\xed\xfa\xcf"] = true, ["\xcf\xfa\xed\xfe"] = true,
    ["\xca\xfe\xba\xbe"] = true, ["\xca\xfe\xba\xbf"] = true
}
local LOADS = {
    LC_LOAD_DYLIB = true, LC_LOAD_WEAK_DYLIB = true, LC_REEXPORT_DYLIB = true,
    LC_LAZY_LOAD_DYLIB = true, LC_LOAD_UPWARD_DYLIB = true, LC_RPATH = true
}

-- the install which a path below the packages directory lies in
local function install_at(target, prefixes, aliases)
    local to = entry_of(relative_to(prefixes, path.normalize(target)))
    return to and (aliases[to] or to)
end

local function add_edge(edges, from, to)
    if from and to and to ~= from then
        edges[from] = edges[from] or {}
        edges[from][to] = true
    end
end

-- the links of one install into another, and the files of each install which may load code, in one walk
local function walk(root, prefixes, aliases)
    local edges, binaries = {}, {}
    local found = os.iorunv("find", {root, "(", "-type", "l", ")", "-o", "(", "-type", "f", "(",
                                     "-perm", "-u+x", "-o", "-name", "*.dylib", "-o", "-name", "*.so", ")", ")"})
    for file in found:gmatch("[^\n]+") do
        local from = entry_of(relative_to({root}, file))
        if os.islink(file) then
            local target = os.readlink(file)
            if target then
                if not path.is_absolute(target) then
                    target = path.join(path.directory(file), target)
                end
                add_edge(edges, from, install_at(target, prefixes, aliases))
            end
        elseif from then
            binaries[from] = binaries[from] or {}
            table.insert(binaries[from], file)
        end
    end
    return edges, binaries
end

local function is_mach_o(file)
    local handle = io.open(file, "rb")
    local magic = handle:read(4)
    handle:close()
    return MACH_O[magic] or false
end

-- what the binaries of an install load from other installs, by a path or by an rpath, which no
-- manifest has to name: a host tool links the libraries of a package which is not among its deps
local function loaded_installs(files, prefixes, aliases)
    local found, images = {}, {}
    for _, file in ipairs(files or {}) do
        if is_mach_o(file) then
            table.insert(images, file)
        end
    end
    for first = 1, #images, 100 do
        local arguments = {"-l"}
        for index = first, math.min(first + 99, #images) do
            table.insert(arguments, images[index])
        end
        local file, command
        for line in os.iorunv("otool", arguments):gmatch("[^\n]+") do
            local header = line:match("^(/.*):$")
            if header then
                file = header:gsub(" %(architecture [^()]+%)$", "")
            end
            command = line:match("^%s*cmd (%S+)$") or command
            local value = LOADS[command] and (line:match("^%s*name (.*) %(offset %d+%)$")
                                              or line:match("^%s*path (.*) %(offset %d+%)$"))
            if value then
                -- both stand for the folder of this file: the executable which loads a library is not known
                local beside = path.directory(file)
                value = value:gsub("^@loader_path", function () return beside end)
                value = value:gsub("^@executable_path", function () return beside end)
                local to = path.is_absolute(value) and install_at(value, prefixes, aliases)
                if to then
                    found[to] = true
                end
            end
        end
    end
    return found
end

local function held_below(prefix, paths)
    local found = {}
    for _, name in ipairs(paths) do
        local relative = relative_to({prefix}, name)
        if relative then
            found[relative] = true
        end
    end
    return found
end

local function why_used(units, aliases, records, roots)
    local why = {}
    local function use(name, reason)
        name = aliases[name] or name
        if units[name] and not why[name] then
            why[name] = reason
            return true
        end
    end

    local recorded = {}
    for _, record in ipairs(records) do
        local sets = recorded[record.project] or {}
        recorded[record.project] = sets
        local exists = os.isdir(record.project)
        for setname, set in pairs(record.sets) do
            sets[setname] = true
            for name in pairs(set) do
                if exists then
                    use(name, "required by " .. record.project)
                end
            end
        end
    end
    for name, file in pairs(roots) do
        use(name, "pinned by roots/" .. file)
    end
    -- an install made before its project had a record is kept by what xmake noted in the install itself
    for name, unit in pairs(units) do
        local plat, arch
        for project in pairs(references(unit)) do
            if not plat then
                local about = manifest(unit)
                plat, arch = about.plat or "", about.arch or ""
            end
            local sets = recorded[project]
            if os.isdir(project) and not (sets and sets[plat .. "/" .. arch]) then
                use(name, "referenced by " .. project .. ", which has no record for " .. plat .. "/" .. arch .. " yet")
            end
        end
    end
    return why, use
end

local function follow(units, aliases, why, use, edges, loads)
    local byhash = {}
    for name, unit in pairs(units) do
        -- a dependency names the build, which is the directory <hash> or the one it links to
        local plain = path.unix(path.join(path.directory(name), unit.hash))
        if (aliases[plain] or plain) == name then
            byhash[unit.hash] = name
        end
    end
    local queue = table.keys(why)
    local index = 1
    while index <= #queue do
        local name = queue[index]
        index = index + 1
        local needed = {}
        for _, dependency in pairs(manifest(units[name]).deps or {}) do
            table.join2(needed, {byhash[dependency.buildhash], byhash[dependency.unlinked]})
        end
        table.join2(needed, table.keys(edges[name] or {}))
        for _, other in ipairs(needed) do
            if use(other, "a dependency of " .. name) then
                table.insert(queue, aliases[other] or other)
            end
        end
        for other in pairs(loads(name)) do
            if use(other, "loaded by a binary of " .. name) then
                table.insert(queue, aliases[other] or other)
            end
        end
    end
end

local function some_of(projects)
    local names = byteorder.keys(projects)
    return #names == 1 and names[1] or string.format("%s and %d more", names[1], #names - 1)
end

local function unused_reason(name, unit, records)
    local gone, left = {}, {}
    for _, record in ipairs(records) do
        for _, set in pairs(record.sets) do
            if set[name] and not os.isdir(record.project) then
                gone[record.project] = true
            end
        end
    end
    for project in pairs(references(unit)) do
        (os.isdir(project) and left or gone)[project] = true
    end
    if #table.keys(left) > 0 then
        return "no longer required by " .. some_of(left)
    end
    if #table.keys(gone) > 0 then
        return "what used it is gone: " .. some_of(gone)
    end
    return "no project requires or references it"
end

-- build folders a failed install left in the cache directory, named by the build hash. The folder above
-- one is the version, or what own_cache named instead, so a build is known by its package and hash
local function build_folders(cache)
    local found = {}
    for _, folder in ipairs(os.dirs(path.join(cache, "*", "*", "*", "*", "*"))) do
        local hash = path.filename(folder):match("^(" .. HASH .. ")$")
        if hash and not os.islink(folder) then
            local name = path.directory(path.directory(folder))
            local package = path.filename(path.directory(name)) .. "/" .. path.filename(name)
            table.insert(found, {folder = folder, package = package, hash = hash})
        end
    end
    return found
end

local function discard(folder)
    os.execv("chmod", {"-R", "u+rwX", folder}, {try = true})
    os.vrunv("rm", {"-rf", folder})
end

local function discard_unless_locked(folder, lockfile)
    local lock = os.isfile(lockfile) and io.openlock(lockfile)
    if lock and not lock:trylock() then
        lock:close()
        return false
    end
    discard(folder)
    if lock then
        lock:unlock()
        lock:close()
    end
    return true
end

local function size_kib(folders)
    local sizes = {}
    for first = 1, #folders, 100 do
        local arguments = {"-sk"}
        for index = first, math.min(first + 99, #folders) do
            table.insert(arguments, folders[index])
        end
        for line in os.iorunv("du", arguments):gmatch("[^\n]+") do
            local kib, folder = line:match("^(%d+)%s+(.*)$")
            sizes[folder] = tonumber(kib)
        end
    end
    return sizes
end

local function examine(where, options, report)
    local now = options.now or os.time()
    local term = (options.days or RETENTION_DAYS) * 24 * 60 * 60
    local paths, why = (options.open_paths or retention.open_paths)()
    if not paths then
        report.error = (why or "lsof did not list the open files") .. ", so nothing was removed"
        return
    end
    local units, aliases = installs(where.packages)
    local records = user_records(where.users)
    local roots = pinned(where.roots)
    local prefixes = {where.packages, retention.real_path(where.packages)}
    local why, use = why_used(units, aliases, records, roots)

    local open = held_below(prefixes[2], paths)
    local opened = {}
    for relative in pairs(open) do
        local name = entry_of(relative)
        if name then
            opened[name:gsub("%.lock$", "")] = true
        end
    end
    for name in pairs(units) do
        local plain = path.unix(path.join(path.directory(name), units[name].hash))
        if opened[name] or opened[plain] then
            use(name, "a process has files open in it")
        end
    end
    local edges, binaries = walk(where.packages, prefixes, aliases)
    local unread
    follow(units, aliases, why, use, edges, function (name)
        local loaded = not unread and try {
            function ()
                return loaded_installs(binaries[name], prefixes, aliases)
            end,
            catch {
                function (errors)
                    unread = tostring(errors)
                end
            }
        }
        return loaded or {}
    end)
    if unread then
        report.error = "what the binaries of the installs load is unknown, so nothing was removed: " .. unread
        return
    end

    local marks = os.isfile(where.marks) and io.load(where.marks) or {}
    local still = {}
    local function judge(key, folder, reason, unused, remove)
        if reason then
            table.insert(report.kept, {folder = folder, why = reason})
            return
        end
        local since = marks[key] or now
        local entry = {folder = folder, why = unused(), since = since, due = since + term}
        still[key] = since
        if now < entry.due then
            table.insert(report.waiting, entry)
        else
            if options.sizes and options.remove then
                entry.kib = size_kib({folder})[folder]
            end
            if options.remove and not remove() then
                table.insert(report.kept, {folder = folder, why = "a process holds its lock"})
                return
            end
            table.insert(report.removed, entry)
            if options.remove then
                still[key] = nil
            end
        end
    end

    for _, name in ipairs(byteorder.keys(units)) do
        local unit = units[name]
        local plain = path.unix(path.join(path.directory(name), unit.hash))
        local function unused()
            return unused_reason(plain, unit, records)
        end
        judge("packages/" .. name, unit.folder, why[name], unused, function ()
            if not discard_unless_locked(unit.folder, path.join(where.packages, plain .. ".lock")) then
                return false
            end
            if aliases[plain] == name then
                os.rm(path.join(where.packages, plain))
            end
            return true
        end)
    end

    local required = {}
    for _, record in ipairs(records) do
        if os.isdir(record.project) then
            for _, set in pairs(record.sets) do
                for name in pairs(set) do
                    local package, entry = name:match("^([^/]+/[^/]+)/[^/]+/([^/]+)$")
                    if package then
                        required[package .. "/" .. entry] = record.project
                    end
                end
            end
        end
    end
    local cachedir = os.isdir(where.cache) and retention.real_path(where.cache)
    for _, build in ipairs(build_folders(where.cache)) do
        local user = required[build.package .. "/" .. build.hash]
        local reason = user and ("a build of what " .. user .. " requires")
        if not reason and #table.keys(held_below(path.join(cachedir, path.unix(path.relative(build.folder, where.cache))), paths)) > 0 then
            reason = "a process has files open in it"
        end
        local function unused()
            return "what a failed install of a build which no project requires left"
        end
        judge("cache/" .. path.unix(path.relative(build.folder, where.cache)), build.folder, reason, unused, function ()
            local locks = os.files(path.join(where.packages, build.package, "*", build.hash .. ".lock"))
            return discard_unless_locked(build.folder, locks[1] or "")
        end)
    end

    if options.remove then
        local temporary = where.marks .. ".tmp"
        io.save(temporary, still)
        os.mv(temporary, where.marks)
    end
end

-- whether a sweep which options.every limits has run too recently to run again
local function swept_lately(where, options, now)
    local last = options.every and os.isfile(where.swept) and io.load(where.swept)
    return last and now - last.at < options.every or false
end

-- what of the shared store nothing resolves. Nothing is changed unless options.remove is set: then what
-- has had no user for options.days goes, under the lock which a require holds while it selects installs.
-- With options.every a removal runs at most once in that many seconds, and else reports that it skipped
function sweep(store, options)
    options = options or {}
    local where = places(store)
    local report = {removed = {}, waiting = {}, kept = {}}
    if not os.isdir(where.packages) then
        return report
    end
    local now = options.now or os.time()
    if options.remove then
        if swept_lately(where, options, now) then
            report.skipped = true
            return report
        end
        local lock = io.openlock(where.lock)
        lock:lock()
        if swept_lately(where, options, now) then
            report.skipped = true
        else
            -- before the pass, so that one which fails is not tried again by every command
            io.save(where.swept, {at = now})
            examine(where, options, report)
        end
        lock:unlock()
        lock:close()
    else
        examine(where, options, report)
    end
    if options.sizes then
        local folders = {}
        for _, entry in ipairs(report.waiting) do
            table.insert(folders, entry.folder)
        end
        if not options.remove then
            for _, entry in ipairs(report.removed) do
                table.insert(folders, entry.folder)
            end
        end
        local sizes = size_kib(folders)
        for _, entry in ipairs(table.join(report.removed, report.waiting)) do
            entry.kib = entry.kib or sizes[entry.folder]
        end
    end
    return report
end
