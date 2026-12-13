import("core.base.json")
import("core.project.config")

local ROOT = path.absolute(path.join(os.scriptdir(), "..", "..", "..", ".."))
local DRIVER = path.join(os.scriptdir(), "driver.lua")
local CASES = path.join(os.scriptdir(), "cases")
local emulator = import("@addon.revenant.emulator", {anonymous = true})
local layout = import("@addon.revenant.apple.device_layout", {anonymous = true})

local DEVICE = "iPhone4,1"
local RELEASE = "6.1.3"
local BUILD = "10B329"
local BINARY = layout.libexec():sub(2) .. "/revenant-backports-runtime"
local INSTALL = layout.lib("org.revenant.backports"):sub(2)

local shared = {}

local function home_cache()
    return path.join(import("@addon.revenant.workspace", {anonymous = true}).scratch(), "runtime-tests")
end

local function firmware_root()
    return path.join(import("@addon.revenant.workspace", {anonymous = true}).home(), "firmware", "rootfs", DEVICE, RELEASE .. "_" .. BUILD)
end

local function emulator_program()
    return path.join(ROOT, "build", "macosx", "arm64", "release", "emulator")
end

local function require_present(file, message)
    if not os.isfile(file) and not os.isdir(file) then
        raise("%s", message)
    end
end

function parse(text)
    local cases = {}
    local finished = false
    for line in text:gmatch("[^\n]+") do
        local name, mode, outcome, detail = line:match("^REVENANT%-CASE (%S+) (%S+) (%S+) ?(.*)$")
        if name then
            cases[name] = cases[name] or {}
            cases[name][mode] = {outcome = outcome, detail = detail}
        elseif line:match("^REVENANT%-DONE") then
            finished = true
        end
    end
    return cases, finished
end

function guarded(body)
    local failure
    local values = try {
        function ()
            return {body()}
        end,
        catch {
            function (raised)
                failure = tostring(raised or "the body raised nothing")
            end
        }
    }
    if failure or not values then
        return nil, failure or "the body returned nothing"
    end
    return values
end

function once(key, body)
    local entry = shared[key]
    if not entry then
        entry = {done = false}
        shared[key] = entry
        entry.values, entry.failure = guarded(body)
        entry.done = true
    end
    while not entry.done do
        os.sleep(200)
    end
    if not entry.values then
        raise("%s", entry.failure)
    end
    return entry.values[1], entry.values[2], entry.values[3], entry.values[4]
end

function judge(case, cases, finished, description, selection)
    local found = {}
    if selection and #selection > 0 then
        local chosen = false
        for _, name in ipairs(selection) do
            chosen = chosen or name == case
        end
        if not chosen then
            table.insert(found, string.format("%s is not in REVENANT_RUNTIME_CASES (%s), so this run did not execute it", case, table.concat(selection, ",")))
            return found
        end
    end
    if not finished then
        table.insert(found, string.format("the runtime app did not finish on %s %s (%s): %s", DEVICE, RELEASE, BUILD, description))
        return found
    end
    local outcome = cases[case]
    if not outcome then
        table.insert(found, "the runtime app printed no result for " .. case)
        return found
    end
    if not outcome.positive or outcome.positive.outcome ~= "pass" then
        table.insert(found, "the check must pass on iOS " .. RELEASE .. ": " .. (outcome.positive and (outcome.positive.outcome .. ": " .. outcome.positive.detail) or "no result"))
    end
    if not outcome.negative or outcome.negative.outcome ~= "fail" then
        table.insert(found, "the negative control must fail: " .. (outcome.negative and (outcome.negative.outcome .. ": " .. outcome.negative.detail) or "no result"))
    end
    return found
end

local function libraries_folder(app)
    local folder = config.get("backports_libs")
    if not folder or folder == "" then
        folder = path.directory(app)
    end
    return folder
end

local function packages_root()
    return path.join(import("@addon.revenant.workspace", {anonymous = true}).home(), "xmake-global", ".xmake", "packages")
end

local function revenant_dependencies(file)
    local found = {}
    local own = os.iorunv("xcrun", {"otool", "-D", file}):match("\n(%S+)%s*$")
    for line in os.iorunv("xcrun", {"otool", "-L", file}):gmatch("[^\n]+") do
        local relative = line:match("^%s+(@%a+_?%a*/%S+)")
        if relative == own then
            own = nil
            relative = nil
        end
        if relative then
            raise("%s links %s, a path the guest resolves against the loading image, which the harness cannot place in the rootfs: link it by its install name under the device layout's lib folder", path.filename(file), relative)
        end
        local name = line:match("^%s+(" .. layout.pattern_of(layout.lib_root()) .. "/%S+)")
        if name == own then
            own = nil
            name = nil
        end
        if name and not name:find("^" .. layout.pattern_of(layout.lib("org.revenant.backports")) .. "/") then
            table.insert(found, name)
        end
    end
    return found
end

local function locate_dependency(name, packages)
    local folder, file = name:match("^" .. layout.pattern_of(layout.lib_root()) .. "/([^/]+)/(.+)$")
    local package, version = (folder or ""):match("^org%.revenant%.(.+)%-(%x+)$")
    if not package then
        raise("%s is not an install name of a package: a Backports library depends on it", name)
    end
    for _, library_folder in ipairs(os.dirs(path.join(packages, "*", package, "*", version .. "*", "lib"))) do
        local candidate = path.join(library_folder, file)
        if os.isfile(candidate) then
            return candidate
        end
    end
    raise("%s is needed by a Backports library, and no installed package %s with the key %s holds it", name, package, version)
end

function dependency_closure(libraries, packages)
    packages = packages or packages_root()
    local result = {}
    local seen = {}
    local queue = {}
    for _, library in ipairs(libraries) do
        table.insert(queue, library)
    end
    while #queue > 0 do
        local file = table.remove(queue)
        for _, name in ipairs(revenant_dependencies(file)) do
            if not seen[name] then
                seen[name] = true
                local source = locate_dependency(name, packages)
                table.insert(result, {source = source, name = name})
                table.insert(queue, source)
            end
        end
    end
    table.sort(result, function (a, b) return a.name < b.name end)
    return result
end

local function execute(program, firmware, libraries, app, guest, folder, saved, dependencies, selection)
    local started = os.mclock()
    local rootfs = path.join(folder, "rootfs")
    emulator.clone(firmware, rootfs)
    local destination = emulator.guest_path(rootfs, INSTALL)
    os.mkdir(destination)
    for _, library in ipairs(libraries) do
        os.cp(library, path.join(destination, path.filename(library)))
    end
    for _, dependency in ipairs(dependencies or {}) do
        local installed = emulator.guest_path(rootfs, dependency.name)
        os.mkdir(path.directory(installed))
        os.vrunv("cp", {"-L", dependency.source, installed})
    end
    local binary = emulator.guest_path(rootfs, BINARY)
    os.mkdir(path.directory(binary))
    os.cp(app, binary)
    os.vrunv("chmod", {"0755", binary})
    local arguments = {"/" .. BINARY}
    if selection and #selection > 0 then
        table.insert(arguments, "--cases")
        table.insert(arguments, table.concat(selection, ","))
    end
    emulator.install_runner(rootfs, guest, arguments, 60, RELEASE)
    local results = emulator.results(rootfs)
    local verdict_file = path.join(results, "verdict.json")
    local perf_ready = emulator.guest_path(rootfs, "/var/mobile/Library/Caches/revenant-photos-perf-ready")
    local perf_done = emulator.guest_path(rootfs, "/var/mobile/Library/Caches/revenant-photos-perf-done")
    local slot = emulator.acquire()
    local booted = try {
        function ()
            return emulator.boot({emulator = program, rootfs = rootfs, identifier = DEVICE, run = folder,
                                  cache = emulator.host_cache(DEVICE, BUILD),
                                  tmpdir = path.join(folder, "tmp"), network = "isolated",
                                  scale = emulator.TIME_SCALE, deadline = 900, perf = true,
                                  stop = function (state, control)
                                      if state.perf_begin and not state.perf_begin_sent then
                                          control("perf-begin " .. state.perf_begin)
                                          state.perf_begin_sent = true
                                      end
                                      if state.perf_started and not state.perf_ready then
                                          io.writefile(perf_ready, "ready\n")
                                          state.perf_ready = true
                                      end
                                      if state.perf_end and not state.perf_end_sent then
                                          control("perf-end")
                                          state.perf_end_sent = true
                                      end
                                      if state.perf_finished and not state.perf_done then
                                          io.writefile(perf_done, "done\n")
                                          state.perf_done = true
                                      end
                                      return os.isfile(verdict_file)
                                  end})
        end,
        catch {
            function (errors)
                emulator.release(slot)
                emulator.remove(rootfs)
                emulator.remove(path.join(folder, "tmp"))
                raise(errors)
            end
        }
    }
    emulator.release(slot)
    local verdict = emulator.verdict(booted.state, results, {frame = booted.frame, errors = booted.errors,
                                                             scale = booted.scale, host_seconds = booted.seconds,
                                                             reports = emulator.reports(rootfs)})
    local stdout = path.join(results, "test.stdout")
    local text = os.isfile(stdout) and io.readfile(stdout) or ""
    os.cp(results, path.join(folder, "results"))
    io.writefile(path.join(folder, "app.stdout"), text)
    emulator.remove(rootfs)
    emulator.remove(path.join(folder, "tmp"))
    local cases, finished = parse(text)
    local description = emulator.describe(verdict) .. "; the emulator log is " .. tostring(booted.log)
    if finished then
        json.savefile(saved, cases)
        cprint("${dim}runtime run on %s %s in %.1f host s at time scale %s, %s", DEVICE, RELEASE,
               (os.mclock() - started) / 1000, booted.scale, emulator.describe(verdict))
    end
    return cases, finished, description
end

local function file_hash(file)
    return hash.sha256(file)
end

local function text_hash(text)
    return hash.strhash128(text)
end

local function tree_hash(folder)
    local parts = {}
    for _, file in ipairs(os.files(path.join(folder, "**"))) do
        table.insert(parts, path.relative(file, folder) .. "=" .. file_hash(file))
    end
    if #parts == 0 then
        raise("no files under %s to fingerprint", folder)
    end
    table.sort(parts)
    return text_hash(table.concat(parts, "\n"))
end

local function image_hash(folder)
    local parts = {path.absolute(folder)}
    local version = path.join(folder, "System", "Library", "CoreServices", "SystemVersion.plist")
    if os.isfile(version) then
        table.insert(parts, file_hash(version))
    end
    for _, entry in ipairs(os.files(path.join(folder, "*"))) do
        table.insert(parts, string.format("%s %d %d", path.filename(entry), os.filesize(entry), os.mtime(entry)))
    end
    for _, entry in ipairs(os.dirs(path.join(folder, "*"))) do
        table.insert(parts, string.format("%s/ %d", path.filename(entry), os.mtime(entry)))
    end
    return text_hash(table.concat(parts, "\n"))
end

local function case_names()
    local names = {}
    for _, file in ipairs(os.files(path.join(CASES, "*.m"))) do
        for name in io.readfile(file):gmatch("REVENANT_CASE%(([%w_]+)%)") do
            table.insert(names, name)
        end
    end
    table.sort(names)
    return names
end

function parse_selection(text, known)
    local chosen, seen = {}, {}
    for name in (text or ""):gmatch("[^,%s]+") do
        if not seen[name] then
            seen[name] = true
            table.insert(chosen, name)
        end
    end
    local present = {}
    for _, name in ipairs(known) do
        present[name] = true
    end
    for _, name in ipairs(chosen) do
        if not present[name] then
            raise("REVENANT_RUNTIME_CASES names %s, which is not a runtime case", name)
        end
    end
    table.sort(chosen)
    return chosen
end

local function acquire(lock, key)
    local started = os.mclock()
    local announced
    while not lock:trylock() do
        if not announced or os.mclock() - announced >= 30000 then
            local holder = path.join(home_cache(), key .. ".holder")
            local who = os.isfile(holder) and json.loadfile(holder) or {}
            cprint("${dim}runtime run %s waits for the lock held by the run in %s since %s (%d s so far)",
                   key, who.worktree or "an unknown worktree", who.since or "an unknown time",
                   (os.mclock() - started) // 1000)
            announced = os.mclock()
        end
        os.sleep(1000)
    end
end

function fingerprint(app, guest, libraries, program, firmware, dependencies, selection)
    local identity = {
        dependencies = {},
        program = file_hash(program),
        app = file_hash(app),
        guest = tree_hash(path.join(guest, "usr")),
        driver = file_hash(DRIVER),
        cases = text_hash(table.concat(case_names(), "\n")),
        selection = table.concat(selection or {}, ","),
        image = image_hash(firmware),
        libraries = {},
    }
    for _, library in ipairs(libraries) do
        table.insert(identity.libraries, file_hash(library))
    end
    for _, dependency in ipairs(dependencies or {}) do
        table.insert(identity.dependencies, dependency.name .. "=" .. file_hash(dependency.source))
    end
    local key = text_hash(table.concat({identity.program, identity.app, identity.guest, identity.driver,
                                        identity.cases, identity.selection, identity.image, table.concat(identity.libraries, ";"),
                                        table.concat(identity.dependencies, ";")}, ";"))
    return {identity = identity, key = key}
end

local function run(app, guest)
    local program = path.absolute(emulator_program())
    local firmware = firmware_root()
    local libs_dir = path.absolute(libraries_folder(app))
    local libraries = os.files(path.join(libs_dir, "lib*Backports.dylib"))
    table.join2(libraries, os.files(path.join(libs_dir, "lib*Probe.dylib")))
    table.sort(libraries)
    if #libraries == 0 then
        raise("no lib*Backports.dylib in %s: build them with ./xmakew build -P . FoundationBackports UIKitBackports, or set --backports_libs to a folder of them", libs_dir)
    end
    local dependencies = dependency_closure(libraries)
    local selection = parse_selection(os.getenv("REVENANT_RUNTIME_CASES"), case_names())
    local fingerprinted = fingerprint(app, guest, libraries, program, firmware, dependencies, selection)
    local identity, key = fingerprinted.identity, fingerprinted.key
    local folder = path.join(home_cache(), key)
    local saved = path.join(folder, "cases.json")
    if os.isfile(saved) then
        return json.loadfile(saved), true, "", selection
    end
    os.mkdir(folder)
    json.savefile(path.join(folder, "identity.json"), identity)
    cprint("${dim}runtime run %s: app %s, image %s", key, path.absolute(app), path.absolute(firmware))
    return once(key, function ()
        local lock = io.openlock(path.join(home_cache(), key .. ".lock"))
        acquire(lock, key)
        local holder = path.join(home_cache(), key .. ".holder")
        json.savefile(holder, {worktree = ROOT, since = os.date("%Y-%m-%d %H:%M:%S"), cases = case_names()})
        local values, failure = guarded(function ()
            if os.isfile(saved) then
                return json.loadfile(saved), true, ""
            end
            return execute(program, firmware, libraries, app, guest, folder, saved, dependencies, selection)
        end)
        os.tryrm(holder)
        lock:unlock()
        lock:close()
        if not values then
            raise(failure)
        end
        return values[1], values[2], values[3], selection
    end)
end

function failures(case, target)
    local found = {}
    local values, failure = guarded(function ()
        local app = path.absolute(target:dep("backports_runtime_app"):targetfile())
        require_present(emulator_program(), "the emulator is not built: ./xmakew f -P . -p macosx -a arm64 -y, then ./xmakew build -P . emulator")
        require_present(firmware_root(), string.format("the %s iOS %s root filesystem is not in the cache's firmware folder: ./xmakew firmware --device=%s rootfs %s",
                                                      DEVICE, RELEASE, DEVICE, RELEASE))
        require_present(app, "the runtime app is not built: ./xmakew build -P . backports_runtime_app")
        local guest = target:pkg("emulator-guest")
        if not guest then
            raise("emulator-guest is not installed for this configuration")
        end
        return run(app, guest:installdir())
    end)
    if not values or values[1] == nil then
        table.insert(found, failure or "the runtime run returned no results")
        return found
    end
    return judge(case, values[1], values[2], values[3], values[4])
end
