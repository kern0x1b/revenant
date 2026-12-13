local layout = import("@addon.revenant.apple.device_layout", {anonymous = true})

local USAGE = [[usage: ./xmakew l -P . frameworks/ReactNative/tools/host_install.lua stage --app BUILT.app --backports DIR|STORE [--key BUILDHASH] --manifest DIR --output DIR [--bundle-id ID]
       ./xmakew l -P . frameworks/ReactNative/tools/host_install.lua stage --app BUILT.app --packages DIR[,DIR...] --manifest DIR --output DIR [--bundle-id ID]
       ./xmakew l -P . frameworks/ReactNative/tools/host_install.lua deploy --archive FILE --bundle-id ID [--bundle FILE] [--conf KEY=VALUE,...] [--packages FILE] [--provided NAME]
       ./xmakew l -P . frameworks/ReactNative/tools/host_install.lua launch --bundle-id ID [--dyld FOLDER]
       ./xmakew l -P . frameworks/ReactNative/tools/host_install.lua stop --bundle-id ID
       ./xmakew l -P . frameworks/ReactNative/tools/host_install.lua diagnostics --bundle-id ID [--output DIR]
       ./xmakew l -P . frameworks/ReactNative/tools/host_install.lua window --archive FILE --bundle-id ID --output DIR [--debs FILE,...] [--packages FILE] [--provided NAME] [--dyld FOLDER] [--probe FILE] [--expect NAME,...] [--restore-bundle FILE]
  stage  makes DIR/<app name>.app and DIR/host.tgz from a built host: it adds the manifest folder (EXConstants.bundle from app_config.lua),
          the backports libraries in DIR of --backports (with --key, the generation of that store which the key names; no other
          generation is picked), refusing a built host that loads a library DIR lacks and naming each one, retargets the library references from the org.revenant.backports folder of the device root
          to @executable_path/Frameworks, and signs every Mach-O file with ldid. With --bundle-id it refuses a built app whose
          CFBundleIdentifier is another id (rebuild it from a copy made with isolate.lua copy --bundle-id), and it renames the
          executable to RNHost-<last part of the id> (and CFBundleExecutable with it), so that no two installed hosts share a process name.
          Without --backports the weak imports of the frameworks iOS 6 lacks (UserNotifications, Contacts, LocalAuthentication) are retargeted to the
          absolute install name of the Backports library of the same name, when it exports every symbol the host imports from them, and stay on the framework otherwise, which the stage prints.
          Without --backports the host takes its libraries from the shared packages the phone holds: stage carries no Frameworks, refuses a host that loads
          a library from its own Frameworks, and writes OUT/host-packages.json, each package folder under the lib folder of the device root that the host loads with the
          version the build's description in --packages, and the Backports symbols that the host and those packages import (the share/shared-packages folders of the packages it was linked against) names.
  deploy  installs the archive on the claimed phone as /var/stash/<claim holder>/<last part of the id>/<last part of the id>.app, linked
          from /Applications, registers it and, with --bundle, puts the JavaScript bundle at <that .app>/bundle.js and writes
          <that .app>/rnhost.conf with module=main and bundle=bundle.js (--conf adds lines: only module, bundle, engine and JSC_* keys).
          Both files are root-owned and read-only for everything else, which is what the host checks before it reads them. The
          host's output goes to /var/tmp/<last part of the id>/, a folder of the app's user, each file capped at 1 MiB by the host; the archive passes through the claim's scratch folder and is removed. With --packages FILE (the host-packages.json of
          a shared stage) it first asks the phone for the version of each package and stops, naming it, when one is missing or another version, or when a library of those packages (and of the packages they load) links a Swift runtime other than the one the host links, naming the file and both keys; --provided names the packages that a launch with DYLD_LIBRARY_PATH supplies instead, which are not checked. It removes nothing of another bundle id.
  launch  wakes the phone and has SpringBoard start the app of the id. With --dyld FOLDER (a folder of the phone) the start sets DYLD_LIBRARY_PATH to it, so
          the libraries of that folder are loaded by file name before the installed ones; only that start sees them, not one from the home screen.
  stop    ends the running process of the app of the id and of no other id: it finds the process by the launchd label of the app.
  window  one short phone window on the claimed phone: installs only the packages of --debs (org.revenant.<name>_<version>_<arch>.deb) whose version
          the phone does not hold, one by one with a 3 s pause between them; installs the host archive only when its sha256 differs from the one
          recorded beside the app on the phone; with --probe puts that bundle in the app and launches it, waits 25 s, reads rnhost.log for the lines
          `rn-probe <module> <json>` (the json has "ok" and a value or an error; probe.js in src/probe prints them through nativeLoggingHook), takes the
          diagnostics (crash reports, log, screenshot) and writes OUT/window.json with the probe answers, the names of --expect that never answered, and the steps;
          with --restore-bundle puts the application's own bundle back; stops the app and erases the claim's scratch folder. It does not claim, lock or release the phone.
  diagnostics  copies what the phone keeps of the app of the id into DIR (build/diagnostics/<last part of the id> by default): the app's
          version, the iOS version, the launchd state, the crash reports of RNHost-<last part of the id> (in crash/), the host's
          rnhost.log and a screenshot (screen.png), with a summary in diagnostics.txt. It changes nothing on the phone except one
          screenshot file in /tmp.]]

LIBRARIES = {"libFoundationBackports", "libCoreTextBackports", "libUIKitBackports", "libUserNotificationsBackports", "libCoreGraphicsBackports",
             "libGraphicsBackports", "libCoreFoundationBackports", "libSystemBackports", "libIOSurfaceBackports", "libWebKitBackports", "libMapKitBackports",
             "libCoreLocationBackports", "libSecurityBackports", "libCoreMotionBackports", "libCoreTelephonyBackports", "libAVKitBackports", "libContactsBackports", "libLocalAuthenticationBackports", "libTLSBackports"}

local BACKPORTS_SUBDIR = path.join("share", "root", layout.lib("org.revenant.backports"):sub(2))

function backports_generation(store, key)
    if not key:match("^%x+$") then
        raise("--key must be the buildhash of the backports package, in hexadecimal, not %s", key)
    end
    local generation = path.join(path.absolute(store), key)
    if not os.isdir(generation) then
        raise("%s holds no generation for key %s", store, key)
    end
    return path.join(generation, BACKPORTS_SUBDIR)
end

function backports_libraries(folder)
    if not folder then
        return LIBRARIES
    end
    local directory = path.absolute(folder)
    local found = {}
    for _, file in ipairs(os.files(path.join(directory, "lib*Backports.dylib"))) do
        table.insert(found, path.basename(file))
    end
    if #found == 0 then
        raise("no lib*Backports.dylib in %s, so the host would carry no backports library", folder)
    end
    table.sort(found)
    return found
end

function missing_backports(otool_text, libraries)
    local have, missing = {}, {}
    for _, name in ipairs(libraries) do
        have[name] = true
    end
    for line in otool_text:gmatch("[^\n]+") do
        local name = line:find(layout.lib("org.revenant.backports") .. "/", 1, true) and line:match("org%.revenant%.backports/([^/%s]+)%.dylib")
        if name and not have[name] and not table.contains(missing, name) then
            table.insert(missing, name)
        end
    end
    return missing
end

local OLD_PREFIX = layout.lib("org.revenant.backports")
local NEW_PREFIX = "@executable_path/Frameworks"
local CONF_KEYS = {module = true, bundle = true, engine = true}
local CONF_BUNDLE = "bundle.js"

function app_name(bundle_id)
    return bundle_id:match("([^%.]+)$")
end

function stash_folder(holder, bundle_id)
    return "/var/stash/" .. holder .. "/" .. app_name(bundle_id)
end

function app_folder(holder, bundle_id)
    return stash_folder(holder, bundle_id) .. "/" .. app_name(bundle_id) .. ".app"
end

function run_folder(bundle_id)
    return "/var/tmp/" .. app_name(bundle_id)
end

function executable_name(bundle_id)
    return "RNHost-" .. app_name(bundle_id)
end

function bundle_identifier_error(built_id, bundle_id)
    if built_id == bundle_id then
        return nil
    end
    return string.format("the built app's CFBundleIdentifier is %s, not %s: rebuild it from a copy made with isolate.lua copy --bundle-id %s", built_id, bundle_id, bundle_id)
end

function stop_command(bundle_id)
    return "set -- $(launchctl list | grep 'UIKitApplication:" .. bundle_id .. "\\['); if [ -n \"$1\" ] && [ \"$1\" != - ]; then kill $1; echo stopped $1; else echo not running; fi"
end

function change_arguments(otool_text, library_names)
    local arguments = {}
    for _, name in ipairs(library_names) do
        local old = OLD_PREFIX .. "/" .. name .. ".dylib"
        if otool_text:find(old .. " ", 1, true) then
            table.insert(arguments, "-change")
            table.insert(arguments, old)
            table.insert(arguments, NEW_PREFIX .. "/" .. name .. ".dylib")
        end
    end
    return arguments
end

function framework_retargets(otool_text, imports_text, exports, library_names, prefix)
    local sdk = "/System/Library/Frameworks/"
    local imports = {}
    local seen = {}
    for line in imports_text:gmatch("[^\n]+") do
        local symbol, framework = line:match("(_%S+) %(from ([^)]+)%)")
        if symbol then
            seen[framework] = seen[framework] or {}
            if not seen[framework][symbol] then
                seen[framework][symbol] = true
                imports[framework] = imports[framework] or {}
                table.insert(imports[framework], symbol)
            end
        end
    end
    local absent = {UserNotifications = true, Contacts = true, LocalAuthentication = true}
    local arguments, notes = {}, {}
    for _, name in ipairs(library_names) do
        local framework = name:match("^lib(.+)Backports$")
        local old = framework and sdk .. framework .. ".framework/" .. framework
        if old and absent[framework] and imports[framework] and otool_text:find(old .. " ", 1, true) then
            local defined = {}
            for line in (exports[name] or ""):gmatch("[^\n]+") do
                defined[line:match("(%S+)$")] = true
            end
            local missing = {}
            for _, symbol in ipairs(imports[framework]) do
                if not defined[symbol] then
                    table.insert(missing, symbol)
                end
            end
            if #missing == 0 then
                table.insert(arguments, "-change")
                table.insert(arguments, old)
                table.insert(arguments, (prefix or NEW_PREFIX) .. "/" .. name .. ".dylib")
            else
                table.insert(notes, string.format("%s stays on the device's framework: %s does not export %d of the %d symbols the host imports from it, e.g. %s",
                    framework, name, #missing, #imports[framework], missing[1]))
            end
        end
    end
    return arguments, notes
end

function held_libraries(root)
    local held = {}
    for _, library in ipairs(os.files(path.join(root, "*Backports.dylib"))) do
        table.insert(held, path.basename(library))
    end
    if #held == 0 then
        raise("the Backports folder %s holds no libraries: name the shared-packages folder of the build the host links (a store generation whose files were evicted has none), or the frameworks iOS 6 lacks stay unbound and the host crashes at start", root)
    end
    return held
end

function duplicate_install_names(otool_text)
    local count, duplicates = {}, {}
    for line in otool_text:gmatch("[^\n]+") do
        local name = line:match("^%s+(%S+) %(")
        if name then
            count[name] = (count[name] or 0) + 1
            if count[name] == 2 then
                table.insert(duplicates, name)
            end
        end
    end
    return duplicates
end

function check_install_names(file, otool_text)
    local duplicates = duplicate_install_names(otool_text)
    if #duplicates > 0 then
        raise("%s has two load commands for %s after the retarget, so dyld would load that library twice: link each backports library once in src/host/xmake.lua (a framework the device lacks is linked only by its weak SDK import, which the retarget renames)",
            file, table.concat(duplicates, ", "))
    end
end

local LC_ID_DYLIB = 0x0D
local DYLIB_LOAD_COMMANDS = {[0x0C] = true, [0x1F] = true, [0x23] = true, [0x80000018] = true}

function word_at(data, position)
    local a, b, c, d = data:byte(position, position + 3)
    return a + b * 256 + c * 65536 + d * 16777216
end

function word_bytes(value)
    return string.char(value % 256, math.floor(value / 256) % 256, math.floor(value / 65536) % 256, math.floor(value / 16777216) % 256)
end

function version_text(value)
    return string.format("%d.%d.%d", math.floor(value / 65536), math.floor(value / 256) % 256, value % 256)
end

function dylib_records(data)
    if word_at(data, 1) ~= 0xFEEDFACE then
        raise("the file is not a 32-bit little-endian Mach-O")
    end
    local records = {}
    local position = 29
    for _ = 1, word_at(data, 17) do
        local command = word_at(data, position)
        if command == LC_ID_DYLIB or DYLIB_LOAD_COMMANDS[command] then
            local start = position + word_at(data, position + 8)
            table.insert(records, {
                id = command == LC_ID_DYLIB,
                name = data:sub(start, data:find("\0", start, true) - 1),
                current = word_at(data, position + 16),
                compatibility = word_at(data, position + 20),
                current_at = position + 16,
                compatibility_at = position + 20,
            })
        end
        position = position + word_at(data, position + 4)
    end
    return records
end

function image_versions(data)
    for _, record in ipairs(dylib_records(data)) do
        if record.id then
            return {current = record.current, compatibility = record.compatibility}
        end
    end
    return nil
end

function version_fixes(data, images)
    local fixes = {}
    for _, record in ipairs(dylib_records(data)) do
        local image = not record.id and images[record.name]
        if image then
            if record.current ~= image.current then
                table.insert(fixes, {position = record.current_at, value = image.current})
            end
            if record.compatibility ~= image.compatibility then
                table.insert(fixes, {position = record.compatibility_at, value = image.compatibility})
            end
        end
    end
    return fixes
end

function apply_version_fixes(data, fixes)
    table.sort(fixes, function (a, b) return a.position < b.position end)
    local pieces, last = {}, 1
    for _, fix in ipairs(fixes) do
        table.insert(pieces, data:sub(last, fix.position - 1))
        table.insert(pieces, word_bytes(fix.value))
        last = fix.position + 4
    end
    table.insert(pieces, data:sub(last))
    return table.concat(pieces)
end

function check_load_versions(file, data, images)
    for _, record in ipairs(dylib_records(data)) do
        local image = not record.id and images[record.name]
        if image and record.compatibility > image.current then
            raise("%s loads %s with compatibility version %s, above that library's current version %s: dyld refuses such a library, so its symbols would not resolve",
                file, record.name, version_text(record.compatibility), version_text(image.current))
        end
    end
end

function check_dependent_versions(file, data, images)
    for _, record in ipairs(dylib_records(data)) do
        local backports = not record.id and (record.name:startswith(OLD_PREFIX .. "/") or record.name:startswith(NEW_PREFIX .. "/"))
        local image = backports and images[NEW_PREFIX .. "/" .. path.filename(record.name)]
        if image and record.compatibility > image.current then
            raise("%s requires %s with compatibility version %s or later, but the bundled library has version %s: dyld refuses such a library, so the application would not start; link that library against the Backports library with a compatibility version not above its current one",
                file, path.filename(record.name), version_text(record.compatibility), version_text(image.current))
        end
    end
end

function signing_arguments(entitlements, index, file)
    if index == 1 then
        return {"-S" .. entitlements, file}
    end
    return {"-S", file}
end

function foreign_app_guard(applications, stash, app)
    local link = applications .. "/" .. app
    return string.format("{ { [ ! -e %s ] && [ ! -L %s ]; } || [ \"$(readlink %s)\" = %s/%s ] || { echo \"refused: %s is the app of another install ($(readlink %s)), and this id would take its place; give the host a bundle id whose last part is its own\"; exit 3; }; }",
        link, link, link, stash, app, link, link)
end

function install_command(holder, bundle_id, archive)
    local stash = stash_folder(holder, bundle_id)
    local name = app_name(bundle_id)
    local app = name .. ".app"
    return table.concat({
        foreign_app_guard("/Applications", stash, app),
        "mkdir -p " .. stash,
        "rm -rf " .. stash .. "/" .. app .. " /Applications/" .. app,
        "cd " .. stash,
        "rm -rf unpack",
        "mkdir unpack",
        "tar xzf " .. archive .. " -C unpack 2>/dev/null",
        "rm " .. archive,
        "mv unpack/*.app " .. app,
        "rmdir unpack",
        "chown -R root:wheel " .. app,
        "chmod -R 755 " .. app,
        "ln -s " .. stash .. "/" .. app .. " /Applications/" .. app,
        "su mobile -c 'uicache -p /Applications/" .. app .. "'"
    }, " && ")
end

function conf_text(bundle_name, extra)
    local lines = {"module=main", "bundle=" .. bundle_name}
    for line in (extra or ""):gmatch("[^,]+") do
        local key = line:match("^([^=]+)=")
        if not key or not (CONF_KEYS[key] or key:sub(1, 4) == "JSC_") then
            raise("--conf key %s is not read by the host: only module, bundle, engine and JSC_* keys", line)
        end
        table.insert(lines, line)
    end
    return table.concat(lines, "\n") .. "\n"
end

function phone()
    local device = import("@addon.revenant.device", {anonymous = true})
    local settings = device.bind(os.curdir())
    local holder = device.holder_name()
    local lease = settings.udid ~= "" and device.lease(settings.udid)
    if not holder or not lease or lease.holder ~= holder then
        raise("the phone is not claimed by %s: claim it first and export REVENANT_DEVICE_HOLDER", holder or "anyone (REVENANT_DEVICE_HOLDER is unset)")
    end
    return device, settings, holder
end

function shared_packages(otool_text, store)
    local names, found = {}, {}
    for line in otool_text:gmatch("[^\n]+") do
        local name = line:match("^%s+" .. layout.pattern_of(layout.lib_root()) .. "/([^/%s]+)/")
        if name and not names[name] then
            names[name] = true
            table.insert(found, name)
        end
    end
    table.sort(found)
    local packages = {}
    for _, name in ipairs(found) do
        local description, where
        for _, folder in ipairs(store) do
            local candidate = path.join(path.absolute(folder), name .. ".json")
            if os.isfile(candidate) then
                description = import("core.base.json").loadfile(candidate)
                where = path.absolute(folder)
                break
            end
        end
        if not description then
            raise("the host loads a library of the package %s, and no folder of --packages holds %s.json: name the shared-packages folder of the build that links it", name, name)
        end
        table.insert(packages, {name = name, version = description.version, store = where})
    end
    return packages
end

local BACKPORTS = "org.revenant.backports"

function backport_imports(nm_text, into)
    into = into or {}
    for line in nm_text:gmatch("[^\n]+") do
        local symbol, library = line:match("%(undefined%).- external (%S+) %(from (%S+Backports)%)")
        if symbol then
            into[library] = into[library] or {}
            into[library][symbol] = true
        end
    end
    return into
end

function sorted_imports(imports)
    local listed = {}
    for _, library in ipairs(table.orderkeys(imports)) do
        listed[library] = table.orderkeys(imports[library])
    end
    return listed
end

function exported_symbols(nm_text)
    local exported = {}
    for line in nm_text:gmatch("[^\n]+") do
        local symbol = line:match("^%x+ %a (%S+)$") or line:match("^%s+I (%S+) %(indirect for %S+%)$")
        if symbol then
            exported[symbol] = true
        end
    end
    return exported
end

function missing_exports(imports, exports)
    local problems = {}
    for _, library in ipairs(table.orderkeys(imports)) do
        local held = exports[library]
        for _, symbol in ipairs(imports[library]) do
            if not held then
                table.insert(problems, string.format("%s is not installed in the phone's %s, and the host imports %s", library, BACKPORTS, symbol))
                break
            elseif not held[symbol] then
                table.insert(problems, string.format("%s does not export %s, which the host or a shared package imports", library, symbol))
            end
        end
    end
    return problems
end

function version_mismatches(packages, installed, provided, tolerated)
    local problems, warnings = {}, {}
    for _, package in ipairs(packages) do
        local held = installed[package.name]
        local report = (tolerated and tolerated[package.name]) and warnings or problems
        if provided and provided[package.name] then
        elseif not held or held == "" then
            table.insert(problems, string.format("%s %s is not installed on the phone", package.name, package.version))
        elseif held ~= package.version then
            table.insert(report, string.format("%s is %s on the phone, and the host is linked against %s", package.name, held, package.version))
        end
    end
    return problems, warnings
end

function runtime_mixes(device, settings, packages, provided)
    local problems, roots, host_key = {}, {}, nil
    for _, package in ipairs(packages) do
        local key = device.runtime_key(package.name)
        if not key then
            table.insert(roots, package.name)
        elseif provided and provided[package.name] then
            return problems
        elseif host_key and host_key ~= key then
            table.insert(problems, string.format("the host links org.revenant.swift-runtime-%s and org.revenant.swift-runtime-%s, and a process holds one Swift runtime", host_key, key))
        else
            host_key = key
        end
    end
    if host_key then
        table.join2(problems, (device.runtime_audit(settings, roots, host_key)))
    end
    return problems
end

function carried_problems(carried, linked)
    local names, problems, seen = {}, {}, {}
    for _, file in ipairs(carried) do
        names[path.filename(file)] = true
    end
    for line in linked:gmatch("[^\n]+") do
        local installed = line:match("^%s+(" .. layout.pattern_of(layout.lib_root()) .. "/%S+)")
        local own = line:match("^%s+@executable_path/Frameworks/(%S+)")
        local problem
        if installed and names[path.filename(installed)] then
            problem = installed .. " is also in the host's Frameworks, and two copies of a library in one process crash it at launch"
        elseif own and not names[own] then
            problem = "the host loads @executable_path/Frameworks/" .. own .. " and its Frameworks folder does not carry it"
        end
        if problem and not seen[problem] then
            seen[problem] = true
            table.insert(problems, problem)
        end
    end
    return problems
end

local function stage_shared(options)
    local built = path.absolute(options.app)
    local binary = path.join(built, path.basename(built))
    local otool = os.iorunv("otool", {"-L", binary})
    local carried = os.files(path.join(built, "Frameworks", "*.dylib"))
    local listings = {otool}
    for _, library in ipairs(carried) do
        table.insert(listings, (os.iorunv("otool", {"-L", library})))
    end
    local linked = table.concat(listings, "\n")
    local problems = carried_problems(carried, linked)
    if #problems > 0 then
        raise("%s cannot be staged without --backports: %s", built, table.concat(problems, "; "))
    end
    local packages = shared_packages(linked, string.split(options.packages or "", ",", {plain = true}))
    local imports = backport_imports((os.iorunv("nm", {"-m", "-arch", "armv7", binary})))
    for _, library in ipairs(carried) do
        backport_imports((os.iorunv("nm", {"-m", "-arch", "armv7", library})), imports)
    end
    local backports_root
    for _, package in ipairs(packages) do
        if package.name == BACKPORTS then
            backports_root = layout.within(path.join(path.directory(package.store), "root"), layout.lib(package.name))
        else
            local folder = layout.within(path.join(path.directory(package.store), "root"), layout.lib(package.name))
            for _, library in ipairs(os.files(path.join(folder, "*.dylib"))) do
                backport_imports((os.iorunv("nm", {"-m", "-arch", "armv7", library})), imports)
            end
        end
        package.store = nil
    end
    if #packages == 0 then
        raise("%s loads no library of a shared package, so there is nothing for the phone to hold: stage it with --backports", built)
    end
    local output = path.absolute(options.output)
    local target = path.join(output, path.filename(built))
    os.tryrm(output)
    os.mkdir(output)
    os.vrunv("cp", {"-cR", built, target})
    os.vrunv("cp", {"-R", path.join(path.absolute(options.manifest), "EXConstants.bundle"), target .. "/"})
    local executable = path.basename(built)
    if options["bundle-id"] then
        executable = executable_name(options["bundle-id"])
        os.vrunv("mv", {path.join(target, path.basename(built)), path.join(target, executable)})
        os.vrunv("plutil", {"-replace", "CFBundleExecutable", "-string", executable, path.join(target, "Info.plist")})
    end
    local staged = path.join(target, executable)
    local held = held_libraries(backports_root)
    local exports = {}
    for _, name in ipairs(held) do
        exports[name] = os.iorunv("nm", {"-gU", "-arch", "armv7", path.join(backports_root, name .. ".dylib")})
    end
    local retargets, notes = framework_retargets(os.iorunv("otool", {"-L", staged}), os.iorunv("nm", {"-m", "-arch", "armv7", staged}), exports, held, OLD_PREFIX)
    for _, note in ipairs(notes) do
        print(note)
    end
    if #retargets > 0 then
        table.insert(retargets, staged)
        os.vrunv("install_name_tool", retargets)
    end
    local ldid = os.iorunv("sh", {"-c", "ls \"$1\"/xmake-global/.xmake/packages/l/ldid/*/*/bin/ldid | head -1", "sh", os.getenv("REVENANT_CACHE") or ""}):trim()
    if ldid ~= "" then
        os.vrunv(ldid, signing_arguments(path.join(os.scriptdir(), "data", "rnhost.entitlements"), 1, path.join(target, executable)))
    end
    import("core.base.json").savefile(path.join(output, "host-packages.json"), {packages = packages, backport_imports = sorted_imports(imports)})
    local archive = path.join(output, "host.tgz")
    os.execv("tar", {"czf", archive, "-C", output, path.filename(built)}, {envs = {COPYFILE_DISABLE = "1"}})
    print("wrote " .. archive .. " and " .. path.join(output, "host-packages.json"))
end

function stage(options)
    for _, key in ipairs({"app", "manifest", "output"}) do
        if not options[key] then
            raise("stage needs --%s", key)
        end
    end
    if options["bundle-id"] then
        local identifier = os.iorunv("plutil", {"-extract", "CFBundleIdentifier", "raw", "-o", "-", path.join(path.absolute(options.app), "Info.plist")}):trim()
        local problem = bundle_identifier_error(identifier, options["bundle-id"])
        if problem then
            raise(problem)
        end
    end
    if not options.backports then
        return stage_shared(options)
    end
    local built = path.absolute(options.app)
    if options["bundle-id"] then
        local identifier = os.iorunv("plutil", {"-extract", "CFBundleIdentifier", "raw", "-o", "-", path.join(built, "Info.plist")}):trim()
        local problem = bundle_identifier_error(identifier, options["bundle-id"])
        if problem then
            raise(problem)
        end
    end
    local backports_folder = options.key and backports_generation(options.backports, options.key) or options.backports
    local libraries = backports_libraries(backports_folder)
    local lacking = missing_backports(os.iorunv("otool", {"-L", path.join(built, path.basename(built))}), libraries)
    if #lacking > 0 then
        raise("%s loads Backports libraries that %s does not carry: %s, so the device would load its own copies", built, backports_folder, table.concat(lacking, ", "))
    end
    local output = path.absolute(options.output)
    local target = path.join(output, path.filename(built))
    os.tryrm(output)
    os.mkdir(output)
    os.vrunv("cp", {"-cR", built, target})
    os.vrunv("cp", {"-R", path.join(path.absolute(options.manifest), "EXConstants.bundle"), target .. "/"})
    local ldid = os.iorunv("sh", {"-c", "ls \"$1\"/xmake-global/.xmake/packages/l/ldid/*/*/bin/ldid | head -1", "sh", os.getenv("REVENANT_CACHE") or ""}):trim()
    local frameworks = path.join(target, "Frameworks")
    os.mkdir(frameworks)
    for _, name in ipairs(libraries) do
        local library = path.join(frameworks, name .. ".dylib")
        os.vrunv("cp", {path.join(path.absolute(backports_folder), name .. ".dylib"), library})
        os.vrunv("chmod", {"755", library})
        os.vrunv("install_name_tool", {"-id", NEW_PREFIX .. "/" .. name .. ".dylib", library})
    end
    local executable = path.basename(built)
    if options["bundle-id"] then
        executable = executable_name(options["bundle-id"])
        os.vrunv("mv", {path.join(target, path.basename(built)), path.join(target, executable)})
        os.vrunv("plutil", {"-replace", "CFBundleExecutable", "-string", executable, path.join(target, "Info.plist")})
    end
    local files = {path.join(target, executable)}
    for _, name in ipairs(libraries) do
        table.insert(files, path.join(frameworks, name .. ".dylib"))
    end
    local engine = path.join(frameworks, "JavaScriptCore.framework", "JavaScriptCore")
    if os.isfile(engine) then
        table.insert(files, engine)
    end
    for _, file in ipairs(files) do
        local arguments = change_arguments(os.iorunv("otool", {"-L", file}), libraries)
        if #arguments > 0 then
            table.insert(arguments, file)
            os.vrunv("install_name_tool", arguments)
        end
    end
    local exports = {}
    for _, name in ipairs(libraries) do
        exports[name] = os.iorunv("nm", {"-gU", "-arch", "armv7", path.join(frameworks, name .. ".dylib")})
    end
    local retargets, notes = framework_retargets(os.iorunv("otool", {"-L", files[1]}), os.iorunv("nm", {"-m", "-arch", "armv7", files[1]}), exports, libraries)
    for _, note in ipairs(notes) do
        print(note)
    end
    if #retargets > 0 then
        table.insert(retargets, files[1])
        os.vrunv("install_name_tool", retargets)
    end
    local images = {}
    for index = 2, #files do
        local versions = image_versions(io.readfile(files[index], {encoding = "binary"}))
        if versions then
            images["@executable_path/" .. path.relative(files[index], target)] = versions
        end
    end
    for _, file in ipairs(files) do
        local otool = os.iorunv("otool", {"-L", file})
        if otool:find(OLD_PREFIX, 1, true) then
            raise("%s still loads a backports library from %s: the library is not in LIBRARIES, so the device would load its own copy", file, OLD_PREFIX)
        end
        check_install_names(file, otool)
        local data = io.readfile(file, {encoding = "binary"})
        local fixes = version_fixes(data, images)
        if #fixes > 0 then
            data = apply_version_fixes(data, fixes)
            io.writefile(file, data, {encoding = "binary"})
        end
        check_load_versions(file, data, images)
    end
    for _, file in ipairs(os.files(path.join(frameworks, "libswift*.dylib"))) do
        check_dependent_versions(file, io.readfile(file, {encoding = "binary"}), images)
    end
    if ldid ~= "" then
        local entitlements = path.join(os.scriptdir(), "data", "rnhost.entitlements")
        for index, file in ipairs(files) do
            os.vrunv(ldid, signing_arguments(entitlements, index, file))
        end
    end
    local archive = path.join(output, "host.tgz")
    os.execv("tar", {"czf", archive, "-C", output, path.filename(built)}, {envs = {COPYFILE_DISABLE = "1"}})
    print("wrote " .. archive)
end

function put_bundle(device, settings, app, bundle, extra)
    local conf = os.tmpfile()
    io.writefile(conf, conf_text(CONF_BUNDLE, extra))
    device.copy(settings, path.absolute(bundle), app .. "/" .. CONF_BUNDLE)
    device.copy(settings, conf, app .. "/rnhost.conf")
    os.rm(conf)
    device.run(settings, "chown root:wheel " .. app .. "/" .. CONF_BUNDLE .. " " .. app .. "/rnhost.conf && chmod 644 " .. app .. "/" .. CONF_BUNDLE .. " " .. app .. "/rnhost.conf")
end

function deploy(options)
    if not (options.archive and options["bundle-id"]) then
        raise("deploy needs \"--archive\" and \"--bundle-id\"")
    end
    local device, settings, holder = phone()
    local id = options["bundle-id"]
    local name = app_name(id)
    local app = app_folder(holder, id)
    if options.packages then
        local description = import("core.base.json").loadfile(path.absolute(options.packages))
        local packages = description.packages
        local installed, provided = {}, {}
        for _, name in ipairs(string.split(options.provided or "", ",", {plain = true})) do
            provided[name] = true
        end
        for _, package in ipairs(packages) do
            installed[package.name] = device.run(settings, "dpkg-query -W -f='${Version}' " .. package.name .. " 2>/dev/null ; true", {capture = true}):trim()
        end
        local problems, warnings = version_mismatches(packages, installed, provided, {[BACKPORTS] = true})
        table.join2(problems, runtime_mixes(device, settings, packages, provided))
        for _, warning in ipairs(warnings) do
            wprint("%s: the symbols are checked instead", warning)
        end
        if not provided[BACKPORTS] then
            local imports = description.backport_imports or {}
            local exports = {}
            for _, library in ipairs(table.orderkeys(imports)) do
                local local_file = os.tmpfile()
                if device.fetch(settings, layout.lib(BACKPORTS) .. "/" .. library .. ".dylib", local_file) then
                    exports[library] = exported_symbols((os.iorunv("nm", {"-gU", "-arch", "armv7", local_file})))
                end
                os.tryrm(local_file)
            end
            table.join2(problems, missing_exports(imports, exports))
        end
        if #problems > 0 then
            raise("the phone does not hold the packages this host is linked against:\n  %s", table.concat(problems, "\n  "))
        end
    end
    local scratch = device.scratch(holder)
    local archive = scratch .. "/" .. name .. ".tgz"
    device.run(settings, "mkdir -p " .. scratch)
    device.copy(settings, path.absolute(options.archive), archive)
    device.run(settings, install_command(holder, id, archive))
    local output = run_folder(id)
    device.run(settings, "mkdir -p " .. output .. " && chown mobile " .. output .. " && chmod 700 " .. output)
    if options.bundle then
        put_bundle(device, settings, app, options.bundle, options.conf)
    end
    print("installed " .. id .. " as " .. app)
end

function launch_command(bundle_id, dyld)
    if not dyld then
        return layout.libexec() .. "/revenant-sblaunch " .. bundle_id
    end
    if not dyld:match("^/[%w%._/%-]+$") or dyld:find("..", 1, true) then
        raise("--dyld takes an absolute folder of the phone without spaces or .., not %s", dyld)
    end
    return layout.libexec() .. "/revenant-sblaunch --wait 10 --env DYLD_LIBRARY_PATH=" .. dyld .. " " .. bundle_id
end

function launch(options)
    if not options["bundle-id"] then
        raise("launch needs --bundle-id")
    end
    local device, settings = phone()
    device.run(settings, launch_command(options["bundle-id"], options.dyld))
end

function stop(options)
    if not options["bundle-id"] then
        raise("stop needs \"--bundle-id\"")
    end
    local device, settings = phone()
    device.run(settings, stop_command(options["bundle-id"]))
end

local CRASH_FOLDER = "/var/mobile/Library/Logs/CrashReporter"
local SYSTEM_VERSION = "/System/Library/CoreServices/SystemVersion.plist"

function plist_value(file, key)
    return try { function () return os.iorunv("plutil", {"-extract", key, "raw", "-o", "-", file}):trim() end }
end

function crash_reports(listing, executable)
    local names = {}
    for line in (listing or ""):gmatch("[^\n]+") do
        local name = line:trim()
        local after = name:sub(#executable + 1, #executable + 1)
        if name:sub(1, #executable) == executable and (after == "_" or after == ".") and (name:endswith(".crash") or name:endswith(".plist") or name:endswith(".ips")) then
            table.insert(names, name)
        end
    end
    table.sort(names)
    return names
end

function screenshot_remote(name)
    return "/tmp/diagnostics-" .. name .. ".png"
end

function screenshot_removal(remote)
    if not remote:match("^/tmp/diagnostics%-[^/]+%.png$") then
        raise("%s is not a diagnostics screenshot, so it is not removed", remote)
    end
    return "rm -f " .. remote
end

function diagnostics(options)
    if not options["bundle-id"] then
        raise("diagnostics needs \"--bundle-id\"")
    end
    local device, settings, holder = phone()
    local id = options["bundle-id"]
    local output = path.absolute(options.output or path.join("build", "diagnostics", app_name(id)))
    os.mkdir(path.join(output, "crash"))
    local lines = {}
    local function fetch(remote, file)
        local local_file = path.join(output, file)
        if device.fetch(settings, remote, local_file) then
            return local_file
        end
        table.insert(lines, "missing " .. remote)
    end
    local info = fetch(app_folder(holder, id) .. "/Info.plist", "app-Info.plist")
    if info then
        table.insert(lines, "bundle " .. (plist_value(info, "CFBundleIdentifier") or "?"))
        table.insert(lines, "app version " .. (plist_value(info, "CFBundleShortVersionString") or "?") .. " build " .. (plist_value(info, "CFBundleVersion") or "?"))
    end
    local system = fetch(SYSTEM_VERSION, "system-version.plist")
    if system then
        table.insert(lines, "ios " .. (plist_value(system, "ProductVersion") or "?") .. " build " .. (plist_value(system, "ProductBuildVersion") or "?"))
    end
    local state = device.run(settings, "launchctl list | grep 'UIKitApplication:" .. id .. "\\[' ; true", {capture = true}):trim()
    table.insert(lines, "launchctl " .. (state ~= "" and state or "not running"))
    local listing = device.run(settings, "ls -1 " .. CRASH_FOLDER .. " 2>/dev/null ; true", {capture = true})
    local reports = crash_reports(listing, executable_name(id))
    table.insert(lines, #reports .. " crash reports of " .. executable_name(id))
    for _, report in ipairs(reports) do
        fetch(path.join(CRASH_FOLDER, report), path.join("crash", report))
    end
    fetch(run_folder(id) .. "/rnhost.log", "rnhost.log")
    local shot = screenshot_remote(app_name(id))
    if try { function () device.run(settings, layout.libexec() .. "/revenant-shot " .. shot); return true end } then
        fetch(shot, "screen.png")
    else
        table.insert(lines, "no screenshot: revenant-shot failed")
    end
    if not try { function () device.run(settings, screenshot_removal(shot)); return true end } then
        table.insert(lines, "the screenshot " .. shot .. " is still on the phone")
    end
    io.writefile(path.join(output, "diagnostics.txt"), table.concat(lines, "\n") .. "\n")
    print("diagnostics of " .. id .. " in " .. output)
end

local DEB_NAME = "^(org%.revenant%.[%w%-]+)_([^_]+)_[^_]+%.deb$"

function deb_package(file)
    local name, version = path.filename(file):match(DEB_NAME)
    if not name then
        raise("%s is not a package file named org.revenant.<name>_<version>_<architecture>.deb", file)
    end
    return {name = name, version = version, file = file}
end

function install_order(packages, depends)
    local names = {}
    for _, package in ipairs(packages) do
        names[package.name] = true
    end
    local ordered, placed, remaining = {}, {}, {}
    for _, package in ipairs(packages) do
        table.insert(remaining, package)
    end
    while #remaining > 0 do
        local next_remaining, progressed = {}, false
        for _, package in ipairs(remaining) do
            local ready = true
            for _, dependency in ipairs(depends[package.name] or {}) do
                if names[dependency] and not placed[dependency] and dependency ~= package.name then
                    ready = false
                end
            end
            if ready then
                table.insert(ordered, package)
                placed[package.name] = true
                progressed = true
            else
                table.insert(next_remaining, package)
            end
        end
        if not progressed then
            raise("the packages to install depend on each other in a circle: %s", next_remaining[1].name)
        end
        remaining = next_remaining
    end
    return ordered
end

function deb_depends(text)
    local names = {}
    for entry in (text or ""):gmatch("[^,]+") do
        local name = entry:match("^%s*([%w%.%-_+]+)")
        if name then
            table.insert(names, name)
        end
    end
    return names
end

function delta_plan(wanted, installed)
    local todo = {}
    for _, package in ipairs(wanted) do
        if installed[package.name] ~= package.version then
            table.insert(todo, package)
        end
    end
    return todo
end

function archive_unchanged(local_sha, remote_text)
    return remote_text ~= nil and remote_text:trim() == local_sha
end

function probe_results(log_text, expected)
    local json = import("core.base.json")
    local modules, missing = {}, {}
    for module, body in (log_text or ""):gmatch("rn%-probe ([%w%._%-]+) ([^\n]+)") do
        local decoded = try { function () return json.decode(body) end }
        modules[module] = decoded or {ok = false, error = "unreadable probe line: " .. body}
    end
    for _, name in ipairs(expected or {}) do
        if not modules[name] then
            table.insert(missing, name)
        end
    end
    return {modules = modules, missing = missing}
end

local PAUSE_SECONDS = 3
local PROBE_WAIT_SECONDS = 25

function window(options)
    local json = import("core.base.json")
    if not (options.archive and options["bundle-id"] and options.output) then
        raise("window needs \"--archive\", \"--bundle-id\" and \"--output\"")
    end
    local device, settings, holder = phone()
    local id = options["bundle-id"]
    local report = {steps = {}}
    local function step(text)
        table.insert(report.steps, text)
        print(text)
    end
    local installed = {}
    local wanted = {}
    for _, file in ipairs(string.split(options.debs or "", ",", {plain = true})) do
        if file ~= "" then
            table.insert(wanted, deb_package(file))
        end
    end
    local depends = {}
    for _, package in ipairs(wanted) do
        depends[package.name] = deb_depends(os.iorunv("dpkg-deb", {"-f", package.file, "Depends"}))
    end
    wanted = install_order(wanted, depends)
    for _, package in ipairs(wanted) do
        installed[package.name] = device.run(settings, "dpkg-query -W -f='${Version}' " .. package.name .. " 2>/dev/null ; true", {capture = true}):trim()
    end
    local scratch = device.scratch(holder)
    device.run(settings, "mkdir -p " .. scratch)
    for _, package in ipairs(delta_plan(wanted, installed)) do
        device.copy(settings, path.absolute(package.file), scratch .. "/" .. path.filename(package.file))
        device.run(settings, "dpkg -i " .. scratch .. "/" .. path.filename(package.file) .. " && rm " .. scratch .. "/" .. path.filename(package.file))
        step("installed " .. package.name .. " " .. package.version .. " (was " .. (installed[package.name] ~= "" and installed[package.name] or "absent") .. ")")
        os.sleep(PAUSE_SECONDS * 1000)
    end
    local local_sha = hash.sha256(path.absolute(options.archive))
    local sha_file = stash_folder(holder, id) .. "/" .. app_name(id) .. ".archive.sha256"
    local remote_sha = device.run(settings, "cat " .. sha_file .. " 2>/dev/null ; true", {capture = true})
    if archive_unchanged(local_sha, remote_sha) then
        step("the host archive is the one on the phone (sha256 " .. local_sha:sub(1, 12) .. "), not copied")
    else
        deploy({archive = options.archive, ["bundle-id"] = id, packages = options.packages, provided = options.provided})
        device.run(settings, "echo " .. local_sha .. " > " .. sha_file)
        step("installed the host archive (sha256 " .. local_sha:sub(1, 12) .. ")")
    end
    local app = app_folder(holder, id)
    if options.probe then
        put_bundle(device, settings, app, options.probe, options.conf)
        step("put the probe bundle")
    end
    local log_file = run_folder(id) .. "/rnhost.log"
    device.run(settings, "touch " .. app .. "/rnhost.log.on; rm -f " .. log_file)
    stop({["bundle-id"] = id})
    launch({["bundle-id"] = id, dyld = options.dyld})
    step("launched " .. id .. ", waiting " .. PROBE_WAIT_SECONDS .. " s")
    os.sleep(PROBE_WAIT_SECONDS * 1000)
    local expected = {}
    for name in (options.expect or ""):gmatch("[^,]+") do
        table.insert(expected, name)
    end
    local log_text = device.run(settings, "cat " .. log_file .. " 2>/dev/null ; true", {capture = true})
    local result = probe_results(log_text, expected)
    result.steps = report.steps
    diagnostics({["bundle-id"] = id, output = path.join(path.absolute(options.output), "diagnostics")})
    if options["restore-bundle"] then
        put_bundle(device, settings, app, options["restore-bundle"], options.conf)
        step("restored the application bundle")
    end
    device.run(settings, "rm -f " .. app .. "/rnhost.log.on")
    stop({["bundle-id"] = id})
    device.run(settings, "rm -rf " .. scratch)
    io.writefile(path.join(path.absolute(options.output), "window.json"), json.encode(result, {pretty = true}) .. "\n")
    local answered, failed = 0, {}
    for name, value in pairs(result.modules) do
        answered = answered + 1
        if not value.ok then
            table.insert(failed, name)
        end
    end
    table.sort(failed)
    print("window: %d probe lines, %d failed (%s), %d expected modules missing (%s); %s", answered, #failed, table.concat(failed, ","), #result.missing, table.concat(result.missing, ","), path.join(options.output, "window.json"))
end

function main(...)
    local shared = import("@addon.revenant.member", {anonymous = true})
    local options, words = shared.arguments({...}, {app = "value", backports = "value", packages = "value", provided = "value", dyld = "value", key = "value", manifest = "value", output = "value", archive = "value", debs = "value", probe = "value", expect = "value", ["restore-bundle"] = "value",
                                                    ["bundle-id"] = "value", bundle = "value", conf = "value", help = "switch"})
    local command = words[1]
    if options.help then
        print(USAGE)
    elseif command == "stage" then
        stage(options)
    elseif command == "deploy" then
        deploy(options)
    elseif command == "launch" then
        launch(options)
    elseif command == "stop" then
        stop(options)
    elseif command == "diagnostics" then
        diagnostics(options)
    elseif command == "window" then
        window(options)
    else
        print(USAGE)
    end
end
