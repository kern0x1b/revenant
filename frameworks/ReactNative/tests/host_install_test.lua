local layout = import("@addon.revenant.apple.device_layout", {anonymous = true})
local ROOT = path.absolute(path.join(os.scriptdir(), "..", "..", ".."))
local TOOLS = path.join(ROOT, "frameworks", "ReactNative", "tools")
local ENTITLEMENTS = path.join(TOOLS, "data", "rnhost.entitlements")

local workspace = import("@addon.revenant.workspace", {anonymous = true})
local host = import("host_install", {rootdir = TOOLS, anonymous = true})
local layout = import("@addon.revenant.apple.device_layout", {anonymous = true})

local function expect(name, condition, detail)
    if not condition then
        raise("%s: %s", name, detail)
    end
    print(name .. ": passes")
end

local function refusal(check)
    local message
    try { check, catch { function (errors) message = tostring(errors) end } }
    return message
end

local function word(value)
    return string.char(value % 256, math.floor(value / 256) % 256, math.floor(value / 65536) % 256, math.floor(value / 16777216) % 256)
end

local function dylib_command(command, name, current, compatibility)
    local text = name .. "\0"
    while #text % 4 ~= 0 do
        text = text .. "\0"
    end
    return word(command) .. word(24 + #text) .. word(24) .. word(2) .. word(current) .. word(compatibility) .. text
end

local function macho(commands)
    local body = table.concat(commands)
    return word(0xFEEDFACE) .. word(12) .. word(9) .. word(6) .. word(#commands) .. word(#body) .. word(0) .. body
end

function main()
    local value = os.iorunv("plutil", {"-extract", "aps-environment", "raw", "-o", "-", ENTITLEMENTS}):trim()
    expect("the host entitlements declare aps-environment", value == "development", "aps-environment is " .. value)

    local first = host.signing_arguments(ENTITLEMENTS, 1, "RNHost")
    expect("the executable is signed with the entitlements", first[1] == "-S" .. ENTITLEMENTS and first[2] == "RNHost" and #first == 2,
        "got " .. table.concat(first, " "))

    local other = host.signing_arguments(ENTITLEMENTS, 2, "libUIKitBackports.dylib")
    expect("a framework is signed without entitlements", other[1] == "-S" and other[2] == "libUIKitBackports.dylib" and #other == 2,
        "got " .. table.concat(other, " "))

    local sdk = "/System/Library/Frameworks/UserNotifications.framework/UserNotifications"
    local linked = "\t" .. sdk .. " (compatibility version 1.0.0, current version 1.0.0, weak)\n"
    local weak = "                 (undefined) weak external _UNNotificationDefaultActionIdentifier (from UserNotifications)\n"
    local defined = {libUserNotificationsBackports = "0001cc6c D _UNNotificationDefaultActionIdentifier\n"}
    local arguments, notes = host.framework_retargets(linked, weak, defined, {"libUserNotificationsBackports"})
    expect("a weak import the backports library covers is retargeted to it",
        #arguments == 3 and arguments[1] == "-change" and arguments[2] == sdk and arguments[3] == "@executable_path/Frameworks/libUserNotificationsBackports.dylib" and #notes == 0,
        "got " .. table.concat(arguments, " ") .. " notes " .. table.concat(notes, "; "))

    arguments = host.framework_retargets(linked, weak, defined, {"libUserNotificationsBackports"}, layout.lib_root() .. "/org.revenant.backports")
    expect("a shared stage retargets the weak import to the absolute install name of the shared package",
        #arguments == 3 and arguments[3] == layout.lib("org.revenant.backports") .. "/libUserNotificationsBackports.dylib", "got " .. table.concat(arguments, " "))

    local partial = weak .. "(undefined) weak external _UNMissingSymbol (from UserNotifications)\n"
    arguments, notes = host.framework_retargets(linked, partial, defined, {"libUserNotificationsBackports"})
    expect("a framework the backports library does not fully export stays on the device's framework",
        #arguments == 0 and #notes == 1 and notes[1]:find("UserNotifications stays", 1, true) ~= nil,
        "got " .. table.concat(arguments, " ") .. " notes " .. table.concat(notes, "; "))

    local cg = "\t/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics (compatibility version 64.0.0, current version 1965.2.3, weak)\n"
    local cg_imports = "(undefined) weak external _CGContextDrawImage (from CoreGraphics)\n"
    local cg_defined = {libCoreGraphicsBackports = "00012345 T _CGContextDrawImage\n"}
    arguments, notes = host.framework_retargets(cg, cg_imports, cg_defined, {"libCoreGraphicsBackports"})
    expect("a framework the release has stays on the device's framework even when the library exports all of it",
        #arguments == 0 and #notes == 0, "got " .. table.concat(arguments, " ") .. " notes " .. table.concat(notes, "; "))

    arguments, notes = host.framework_retargets(linked:gsub("UserNotifications", "Other"), weak, defined, {"libUserNotificationsBackports"})
    expect("a framework the executable does not link is left alone", #arguments == 0 and #notes == 0,
        "got " .. table.concat(arguments, " ") .. " notes " .. table.concat(notes, "; "))

    local listing = "RNHost-probe_2026-11-07-170000_iPhone.crash\nRNHost-other_2026-11-07.crash\nRNHost-probe_2026-11-06.plist\n"
        .. "RNHost-probe2_2026-11-05.crash\nnotes.txt\n\n  RNHost-probe_2026-11-08.ips  \n"
    local reports = host.crash_reports(listing, "RNHost-probe")
    expect("diagnostics takes the crash reports of its own executable only, in name order",
        table.concat(reports, ",") == "RNHost-probe_2026-11-06.plist,RNHost-probe_2026-11-07-170000_iPhone.crash,RNHost-probe_2026-11-08.ips",
        "got " .. table.concat(reports, ","))
    expect("a listing without crash reports gives none", #host.crash_reports("", "RNHost-probe") == 0, "got a report")

    local plist = path.join(workspace.fresh("host-install-test"), "test.plist")
    io.writefile(plist, '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict>\n'
        .. '<key>CFBundleShortVersionString</key>\n<string>0.1.0</string>\n<key>CFBundleVersion</key>\n<string>42</string>\n</dict></plist>\n')
    local short = host.plist_value(plist, "CFBundleShortVersionString")
    local build = host.plist_value(plist, "CFBundleVersion")
    local absent = host.plist_value(plist, "CFBundleIdentifier")
    os.rm(plist)
    expect("diagnostics reads a key of a plist, and a missing key gives nothing", short == "0.1.0" and build == "42" and absent == nil,
        "got " .. tostring(short) .. " " .. tostring(build) .. " " .. tostring(absent))

    local repeated = host.duplicate_install_names(linked .. linked)
    expect("a library loaded by two load commands is found", #repeated == 1 and repeated[1] == sdk,
        "got " .. table.concat(repeated, ", "))
    expect("a library loaded once is not reported", #host.duplicate_install_names(linked) == 0,
        "got " .. table.concat(host.duplicate_install_names(linked), ", "))

    local refused = refusal(function () host.check_install_names("RNHost", linked) end)
    expect("a single load command passes the stage check", refused == nil, "the check refused one load command: " .. tostring(refused))
    refused = refusal(function () host.check_install_names("RNHost", linked .. linked) end)
    expect("two load commands for one library fail the stage with the library named",
        refused ~= nil and refused:find("RNHost has two load commands for " .. sdk, 1, true) ~= nil,
        "message " .. tostring(refused))

    local bundled = "@executable_path/Frameworks/libUserNotificationsBackports.dylib"
    local executable = macho({dylib_command(0x80000018, bundled, 65536, 65536)})
    local library = {[bundled] = {current = 0, compatibility = 0}}
    local fixes = host.version_fixes(executable, library)
    local synced = host.apply_version_fixes(executable, fixes)
    local record = host.dylib_records(synced)[1]
    expect("a load command takes the versions of the bundled library it points to",
        #fixes == 2 and record.name == bundled and record.compatibility == 0 and record.current == 0,
        "got " .. #fixes .. " fixes, compatibility " .. tostring(record.compatibility) .. ", current " .. tostring(record.current))
    expect("a load command with the library's versions passes the version check",
        refusal(function () host.check_load_versions("RNHost", synced, library) end) == nil,
        "the check refused it: " .. tostring(refusal(function () host.check_load_versions("RNHost", synced, library) end)))

    local above = {[bundled] = {current = 65536, compatibility = 131072}}
    local raised = host.apply_version_fixes(executable, host.version_fixes(executable, above))
    local message = refusal(function () host.check_load_versions("RNHost", raised, above) end)
    expect("a bundled library whose compatibility version is above its current version fails the stage with both named",
        message ~= nil and message:find("RNHost loads " .. bundled, 1, true) ~= nil and message:find("2.0.0", 1, true) ~= nil and message:find("1.0.0", 1, true) ~= nil,
        "message " .. tostring(message))

    local uikit = "@executable_path/Frameworks/libUIKitBackports.dylib"
    local installed = layout.lib("org.revenant.backports") .. "/libUIKitBackports.dylib"
    local bundled_uikit = {[uikit] = {current = 0, compatibility = 0}}
    for _, name in ipairs({installed, uikit}) do
        local overlay = macho({dylib_command(0x0C, name, 65536, 65536)})
        local dependent = refusal(function () host.check_dependent_versions("libswiftUniformTypeIdentifiers.dylib", overlay, bundled_uikit) end)
        expect("a Swift library that needs a newer Backports library than the bundled one fails the stage with both named (" .. name:sub(1, 5) .. ")",
            dependent ~= nil and dependent:find("libswiftUniformTypeIdentifiers.dylib requires libUIKitBackports.dylib", 1, true) ~= nil
                and dependent:find("1.0.0", 1, true) ~= nil and dependent:find("0.0.0", 1, true) ~= nil,
            "message " .. tostring(dependent))
    end
    local satisfied = macho({dylib_command(0x0C, installed, 0, 0)})
    expect("a Swift library whose requirement the bundled Backports library meets passes",
        refusal(function () host.check_dependent_versions("libswiftCore.dylib", satisfied, bundled_uikit) end) == nil,
        "the check refused a satisfied requirement")
    local elsewhere = macho({dylib_command(0x0C, "/usr/lib/libSystem.B.dylib", 65536, 65536)})
    expect("a Swift library that loads no Backports library is left alone",
        refusal(function () host.check_dependent_versions("libswiftCore.dylib", elsewhere, bundled_uikit) end) == nil,
        "the check refused a library that loads none")

    local system = macho({dylib_command(0x0C, "/usr/lib/libSystem.B.dylib", 65536, 65536)})
    expect("a load command to a system library is left alone",
        #host.version_fixes(system, library) == 0 and refusal(function () host.check_load_versions("RNHost", system, library) end) == nil,
        "the system library's load command was changed or refused")

    expect("diagnostics removes the screenshot it took from the phone",
        host.screenshot_removal(host.screenshot_remote("worklets-probe")) == "rm -f /tmp/diagnostics-worklets-probe.png",
        "got " .. host.screenshot_removal(host.screenshot_remote("worklets-probe")))
    expect("diagnostics removes nothing but its own screenshot",
        refusal(function () host.screenshot_removal("/tmp/screenshot.png") end) ~= nil
            and refusal(function () host.screenshot_removal("/tmp/diagnostics-../../var/x.png") end) ~= nil,
        "a path outside the diagnostics screenshots was accepted")

    local base = os.iorunv("mktemp", {"-d"}):trim()
    local names = {"libFoundationBackports", "libCoreTextBackports", "libUIKitBackports", "libUserNotificationsBackports", "libCoreGraphicsBackports",
                   "libGraphicsBackports", "libCoreFoundationBackports", "libSystemBackports", "libIOSurfaceBackports", "libWebKitBackports", "libMapKitBackports",
                   "libCoreLocationBackports", "libSecurityBackports", "libCoreMotionBackports", "libCoreTelephonyBackports", "libAVKitBackports", "libContactsBackports", "libLocalAuthenticationBackports", "libTLSBackports"}
    local partial = path.join(base, "partial")
    os.mkdir(partial)
    for _, name in ipairs(names) do
        if name ~= "libSecurityBackports" and name ~= "libTLSBackports" then
            io.writefile(path.join(partial, name .. ".dylib"), "")
        end
    end
    expect("a folder's Backports libraries are read as they are", #host.backports_libraries(partial) == 17,
        "got " .. #host.backports_libraries(partial))

    local otool = "\t" .. layout.lib("org.revenant.backports") .. "/libMapKitBackports.dylib (compatibility version 1.0.0, current version 1.0.0)\n"
        .. "\t" .. layout.lib("org.revenant.backports") .. "/libTLSBackports.dylib (compatibility version 1.0.0, current version 1.0.0)\n"
        .. "\t/System/Library/Frameworks/UIKit.framework/UIKit (compatibility version 1.0.0, current version 1.0.0)\n"
    local lacking = host.missing_backports(otool, {"libMapKitBackports"})
    expect("stage names each Backports library the host loads and the folder lacks",
        #lacking == 1 and lacking[1] == "libTLSBackports", "got " .. table.concat(lacking, ", "))
    expect("a host whose Backports libraries the folder carries lacks none",
        #host.missing_backports(otool, {"libMapKitBackports", "libTLSBackports"}) == 0, "a library was named")

    local staged = layout.within(path.join("share", "root"), layout.lib("org.revenant.backports"))
    local store = path.join(base, "store")
    local older, newer = path.join(base, "generation-a"), path.join(base, "generation-b")
    local key, other = "a800f513dca84e78a72a5c1eb2da98e9", "d50b2a6f3c1e4b7a9d8e0f123456789a"
    os.mkdir(path.join(older, staged))
    os.mkdir(path.join(newer, staged))
    for _, name in ipairs(names) do
        io.writefile(path.join(older, staged, name .. ".dylib"), "")
    end
    io.writefile(path.join(newer, staged, "libFoundationBackports.dylib"), "")
    os.mkdir(store)
    os.vrunv("ln", {"-s", older, path.join(store, key)})
    os.vrunv("ln", {"-s", newer, path.join(store, other)})
    os.vrunv("touch", {"-t", "203001010000", newer})
    expect("a store generation is named by its key, not by the newest modification",
        host.backports_generation(store, key) == path.join(store, key, staged)
            and #host.backports_libraries(host.backports_generation(store, key)) == #names,
        "got " .. host.backports_generation(store, key))
    expect("the generation of another key is read on its own, with the libraries it carries",
        #host.backports_libraries(host.backports_generation(store, other)) == 1,
        "got " .. #host.backports_libraries(host.backports_generation(store, other)))
    expect("a key that no generation has is refused",
        refusal(function () host.backports_generation(store, "0123456789abcdef0123456789abcdef") end) ~= nil,
        "a missing key was accepted")
    expect("a key that is not hexadecimal is refused, so no path leaves the store",
        refusal(function () host.backports_generation(store, "../generation-a") end) ~= nil,
        "a path outside the store was accepted")
    os.vrunv("rm", {"-rf", base})

    do
        local base = workspace.fresh("host-install-packages")
        local json = import("core.base.json")
        json.savefile(path.join(base, "org.revenant.backports.json"), {name = "org.revenant.backports", version = "0.8.18+9772f8d3"})
        json.savefile(path.join(base, "org.revenant.swift-runtime-8e5fdec8.json"), {name = "org.revenant.swift-runtime-8e5fdec8", version = "0.8.18+8e5fdec8"})
        local listing = table.concat({
            "RNHost:",
            "\t" .. layout.lib("org.revenant.swift-runtime-8e5fdec8") .. "/libswiftCore.dylib (compatibility version 0.0.0, current version 0.0.0)",
            "\t" .. layout.lib("org.revenant.backports") .. "/libUIKitBackports.dylib (compatibility version 1.0.0, current version 1.0.0)",
            "\t" .. layout.lib("org.revenant.backports") .. "/libFoundationBackports.dylib (compatibility version 1.0.0, current version 1.0.0)",
            "\t/System/Library/Frameworks/UIKit.framework/UIKit (compatibility version 1.0.0, current version 1.0.0)",
            ""}, "\n")
        local packages = host.shared_packages(listing, {base})
        expect("a shared stage lists each package folder the host loads once, with the version of its description",
            #packages == 2 and packages[1].name == "org.revenant.backports" and packages[1].version == "0.8.18+9772f8d3"
            and packages[2].name == "org.revenant.swift-runtime-8e5fdec8" and packages[2].version == "0.8.18+8e5fdec8",
            "the package list is " .. #packages .. " entries long or has other names or versions")
        expect("each shared package keeps the folder whose description named it", packages[1].store == path.absolute(base) and packages[2].store == path.absolute(base),
            "the stores are " .. tostring(packages[1].store) .. " and " .. tostring(packages[2].store))
        local carrying = "\t@executable_path/Frameworks/libswiftCore.dylib (compatibility version 0.0.0, current version 0.0.0)\n"
            .. "\t" .. layout.lib("org.revenant.libcxx-5fcbdd3a") .. "/libc++.1.dylib (compatibility version 1.0.0, current version 1.0.0)\n"
        expect("a host that carries its Swift runtime and loads libc++ from the phone has no problem",
            #host.carried_problems({"/a/Frameworks/libswiftCore.dylib"}, carrying) == 0, "a carried runtime was refused")
        local twice = host.carried_problems({"/a/Frameworks/libswiftCore.dylib"}, listing)
        expect("a library that is carried and also loaded from a shared package is refused by name",
            #twice == 1 and twice[1]:find("swift-runtime-8e5fdec8/libswiftCore.dylib", 1, true) ~= nil, "the problems are " .. table.concat(twice, " | "))
        local absent = host.carried_problems({}, carrying)
        expect("a library the host loads from Frameworks and does not carry is refused by name",
            #absent == 1 and absent[1]:find("Frameworks/libswiftCore.dylib", 1, true) ~= nil, "the problems are " .. table.concat(absent, " | "))
        local message = refusal(function () host.shared_packages(listing, {path.join(base, "none")}) end)
        expect("a package without a description is refused by name", message ~= nil and message:find("org.revenant.backports", 1, true) ~= nil,
            "a package with no description was accepted or the refusal does not name it")
        expect("the phone's versions that match raise no problem", #host.version_mismatches(packages,
            {["org.revenant.backports"] = "0.8.18+9772f8d3", ["org.revenant.swift-runtime-8e5fdec8"] = "0.8.18+8e5fdec8"}) == 0, "a matching version was reported")
        local problems = host.version_mismatches(packages, {["org.revenant.backports"] = "0.8.18+2396e86d"})
        expect("another version and a missing package are each reported by name", #problems == 2 and problems[1]:find("0.8.18+2396e86d", 1, true) ~= nil
            and problems[2]:find("swift-runtime-8e5fdec8", 1, true) ~= nil and problems[2]:find("not installed", 1, true) ~= nil,
            "the problems are " .. table.concat(problems, " | "))
        expect("a package that the launch supplies by DYLD_LIBRARY_PATH is not checked", #host.version_mismatches(packages,
            {["org.revenant.swift-runtime-8e5fdec8"] = "0.8.18+8e5fdec8"}, {["org.revenant.backports"] = true}) == 0, "a provided package was reported")
        local phone_device = import("@addon.revenant.device", {anonymous = true})
        local asked
        local audited = {
            runtime_key = phone_device.runtime_key,
            runtime_audit = function (settings, roots, key)
                asked = {settings = settings, roots = roots, key = key}
                return {layout.lib("org.revenant.uniformtypeidentifiers-f72850ed") .. "/libswiftUniformTypeIdentifiers.dylib links org.revenant.swift-runtime-0a2b76cd"}, {}
            end
        }
        local shared = {{name = "org.revenant.backports", version = "1"}, {name = "org.revenant.swift-runtime-8e5fdec8", version = "1"},
                        {name = "org.revenant.swift-runtime-ui-8e5fdec8", version = "1"}, {name = "org.revenant.swift-crypto-91c43b24", version = "1"}}
        local mixes = host.runtime_mixes(audited, "settings", shared, nil)
        expect("the host's runtime key and the other packages it loads go to the phone's runtime audit, and its problems are the deploy's",
            #mixes == 1 and mixes[1]:find("swift-runtime-0a2b76cd", 1, true) ~= nil and asked.settings == "settings" and asked.key == "8e5fdec8"
            and #asked.roots == 2 and asked.roots[1] == "org.revenant.backports" and asked.roots[2] == "org.revenant.swift-crypto-91c43b24",
            "the problems are " .. table.concat(mixes, " | ") .. ", the audit was asked for " .. tostring(asked and asked.key))
        asked = nil
        expect("a runtime that the launch supplies by DYLD_LIBRARY_PATH is not audited", #host.runtime_mixes(audited, "settings", shared,
            {["org.revenant.swift-runtime-8e5fdec8"] = true}) == 0 and asked == nil, "a provided runtime was audited")
        expect("a host that loads no runtime package is not audited", #host.runtime_mixes(audited, "settings", {shared[1], shared[4]}, nil) == 0 and asked == nil,
            "a host without a runtime was audited")
        local two = host.runtime_mixes(audited, "settings", {shared[2], {name = "org.revenant.swift-runtime-ui-0a2b76cd", version = "1"}}, nil)
        expect("a host that links the packages of two runtime keys is refused, naming both", #two >= 1 and two[1]:find("8e5fdec8", 1, true) ~= nil
            and two[1]:find("0a2b76cd", 1, true) ~= nil, "the problems are " .. table.concat(two, " | "))
        expect("a launch with --dyld sets DYLD_LIBRARY_PATH for that start only, and a plain launch sets none", host.launch_command("a.b", "/var/mobile/rn-host/bp"):find("--env DYLD_LIBRARY_PATH=/var/mobile/rn-host/bp a.b", 1, true) ~= nil
            and host.launch_command("a.b") == layout.libexec() .. "/revenant-sblaunch a.b", "the launch command is wrong")
        expect("a --dyld folder with a space or .. is refused", refusal(function () host.launch_command("a.b", "/var/x y") end) ~= nil
            and refusal(function () host.launch_command("a.b", "/var/../x") end) ~= nil, "an unsafe folder was accepted")
        local nm = table.concat({
            "                 (undefined) external _OBJC_CLASS_$_NSUserActivity (from libFoundationBackports)",
            "                 (undefined) external _NSLog (from libFoundation)",
            "                 (undefined) external _revenant_probe (from libUIKitBackports)",
            "0000a000 (__TEXT,__text) external _main",
            ""}, "\n")
        local imports = host.sorted_imports(host.backport_imports(nm))
        expect("the Backports imports of a binary are listed by library, and a system library's are not",
            #table.orderkeys(imports) == 2 and imports.libFoundationBackports[1] == "_OBJC_CLASS_$_NSUserActivity" and imports.libUIKitBackports[1] == "_revenant_probe",
            "the imports are " .. #table.orderkeys(imports) .. " libraries long or name other symbols")
        local exported = host.exported_symbols("0000a000 T _revenant_probe\n0000a010 S _OBJC_CLASS_$_NSUserActivity\n         U _other\n")
        expect("a library's exports are read from the defined global symbols", exported._revenant_probe and exported["_OBJC_CLASS_$_NSUserActivity"] and not exported._other,
            "the exports are wrong")
        local indirect = host.exported_symbols("         I _OBJC_CLASS_$_NSUUID (indirect for _OBJC_CLASS_$_NSUUID)\n         U _other\n")
        expect("a class the library re-exports from the system (an indirect symbol of nm) is an export", indirect["_OBJC_CLASS_$_NSUUID"] and not indirect._other,
            "the indirect symbol was not read as an export")
        local renamed = host.exported_symbols("         I _OBJC_CLASS_$_NSFirst (indirect for _OBJC_CLASS_$_NSSecond)\n")
        expect("an indirect symbol is exported under its own name, not under the name it stands for", renamed["_OBJC_CLASS_$_NSFirst"] and not renamed["_OBJC_CLASS_$_NSSecond"],
            "the name of an indirect symbol was read wrongly")
        local forms = host.exported_symbols("0000b000 W _weak_one\n0000b010 D _data_one\n0000b020 T _text_one\n")
        expect("weak definitions (W) and data (D) are exports like text (T)", forms._weak_one and forms._data_one and forms._text_one, "a form of a defined symbol was not read")
        expect("every import exported by the installed library raises no problem", #host.missing_exports(imports,
            {libFoundationBackports = exported, libUIKitBackports = exported}) == 0, "an exported symbol was reported")
        local missing = host.missing_exports(imports, {libFoundationBackports = exported, libUIKitBackports = host.exported_symbols("0000a000 T _x\n")})
        expect("a symbol the installed library lacks is an error naming the library and the symbol", #missing == 1 and missing[1]:find("libUIKitBackports", 1, true) ~= nil
            and missing[1]:find("_revenant_probe", 1, true) ~= nil, "the problems are " .. table.concat(missing, " | "))
        expect("a library missing from the phone is an error naming it", #host.missing_exports(imports, {libFoundationBackports = exported}) == 1,
            "a missing library was accepted")
        local problems, warnings = host.version_mismatches(packages, {["org.revenant.backports"] = "0.8.18+2396e86d", ["org.revenant.swift-runtime-8e5fdec8"] = "0.8.18+8e5fdec8"},
            nil, {["org.revenant.backports"] = true})
        expect("another Backports version is a warning with both versions, not an error", #problems == 0 and #warnings == 1 and warnings[1]:find("0.8.18+2396e86d", 1, true) ~= nil
            and warnings[1]:find("0.8.18+9aa9b5ba", 1, true) == nil and warnings[1]:find("0.8.18+9772f8d3", 1, true) ~= nil, "the problems are " .. #problems .. ", the warnings " .. table.concat(warnings, " | "))
        os.vrunv("rm", {"-rf", base})
    end
    do
        local scratch = "/var/root/revenant-scratch/rn-holder"
        local command = host.install_command("rn-holder", "space.example.rnhost", scratch .. "/rnhost.tgz")
        expect("the install unpacks the archive from the scratch folder and removes it there", command:find("tar xzf " .. scratch .. "/rnhost.tgz -C unpack", 1, true) ~= nil
            and command:find("rm " .. scratch .. "/rnhost.tgz", 1, true) ~= nil, command)
        expect("the install leaves nothing in /var/tmp", command:find("/var/tmp", 1, true) == nil, command)
        expect("the install starts with the guard against another install's app", command:find("refused:", 1, true) ~= nil and command:find("refused:", 1, true) < command:find("rm -rf", 1, true), command)
    end
    do
        local base = workspace.fresh("rn-foreign-app")
        local applications = path.join(base, "Applications")
        local mine = path.join(base, "stash", "rn-holder", "rnhost")
        local theirs = path.join(base, "stash", "other-holder", "rnhost")
        os.mkdir(applications)
        os.mkdir(path.join(mine, "rnhost.app"))
        os.mkdir(path.join(theirs, "rnhost.app"))
        local function run(guard)
            local status = os.execv("/bin/sh", {"-c", guard .. " && echo went-on"}, {try = true, stdout = path.join(base, "out.txt"), stderr = path.join(base, "out.txt")})
            return status, io.readfile(path.join(base, "out.txt")) or ""
        end
        local guard = host.foreign_app_guard(applications, mine, "rnhost.app")
        local status, output = run(guard)
        expect("an id with no app of that name in Applications goes on", status == 0 and output:find("went-on", 1, true) ~= nil, output)
        os.vrunv("ln", {"-s", path.join(mine, "rnhost.app"), path.join(applications, "rnhost.app")})
        status, output = run(guard)
        expect("an id that finds its own link goes on", status == 0 and output:find("went-on", 1, true) ~= nil, output)
        os.vrunv("rm", {path.join(applications, "rnhost.app")})
        os.vrunv("ln", {"-s", path.join(theirs, "rnhost.app"), path.join(applications, "rnhost.app")})
        status, output = run(guard)
        expect("an id that finds another install's link stops and names where it points", status ~= 0 and output:find("refused:", 1, true) ~= nil
            and output:find(theirs, 1, true) ~= nil and output:find("went-on", 1, true) == nil, tostring(status) .. " " .. output)
        os.vrunv("rm", {path.join(applications, "rnhost.app")})
        os.mkdir(path.join(applications, "rnhost.app"))
        status, output = run(guard)
        expect("an id that finds a real folder of that name stops", status ~= 0 and output:find("refused:", 1, true) ~= nil, tostring(status) .. " " .. output)
        os.tryrm(base)
    end
    do
        local package = host.deb_package("/tmp/x/org.revenant.swift-crypto-91c43b24_0.8.18+91c43b24_iphoneos-arm.deb")
        expect("a package file gives its name and version", package.name == "org.revenant.swift-crypto-91c43b24" and package.version == "0.8.18+91c43b24", package.name .. " " .. package.version)
        expect("a file that is not a package is refused naming the file", (refusal(function () host.deb_package("/tmp/x/notes.txt") end) or ""):find("notes.txt", 1, true) ~= nil, "no refusal")
        local wanted = {{name = "a", version = "1"}, {name = "b", version = "2"}, {name = "c", version = "3"}}
        local todo = host.delta_plan(wanted, {a = "1", b = "1", c = ""})
        expect("the delta installs only the packages whose version differs or is absent", #todo == 2 and todo[1].name == "b" and todo[2].name == "c", #todo .. " packages")
        expect("the delta of an unchanged phone is empty", #host.delta_plan(wanted, {a = "1", b = "2", c = "3"}) == 0, "not empty")
        local ordered = host.install_order({{name = "cryptokit"}, {name = "swift-crypto"}, {name = "runtime"}, {name = "other"}},
            {cryptokit = host.deb_depends("swift-crypto (= 1), runtime"), ["swift-crypto"] = host.deb_depends("runtime (= 1)")})
        local position = {}
        for index, package in ipairs(ordered) do
            position[package.name] = index
        end
        expect("packages install after the packages they depend on, each once", #ordered == 4 and position.runtime < position["swift-crypto"]
            and position["swift-crypto"] < position.cryptokit and position.other ~= nil, table.concat(table.imap(ordered, function (_, package) return package.name end), ","))
        expect("a dependency circle is refused naming a package", (refusal(function () host.install_order({{name = "a"}, {name = "b"}}, {a = {"b"}, b = {"a"}}) end) or ""):find("circle", 1, true) ~= nil, "no refusal")
        local empty = workspace.fresh("rn-held-empty")
        expect("a Backports folder with no libraries is refused naming the folder", (refusal(function () host.held_libraries(empty) end) or ""):find(empty, 1, true) ~= nil, "no refusal")
        os.tryrm(empty)
        expect("an archive with the recorded sha is not copied again", host.archive_unchanged("abc", "abc\n") == true, "copied")
        expect("an archive with another sha is copied", host.archive_unchanged("abc", "abd\n") == false and host.archive_unchanged("abc", "") == false and host.archive_unchanged("abc", nil) == false, "not copied")
        local log = "x rn-host: heartbeat\n"
            .. "2026 RNHost[1:2] rn-probe ExpoNetwork {\"ok\":true,\"value\":{\"type\":\"WIFI\"}}\n"
            .. "2026 RNHost[1:2] rn-probe ExpoSecureStore {\"ok\":false,\"error\":\"boom\"}\n"
            .. "2026 RNHost[1:2] rn-probe ExpoBroken not json\n"
        local result = host.probe_results(log, {"ExpoNetwork", "ExpoSecureStore", "ExpoDevice"})
        expect("a probe line gives its module's answer", result.modules.ExpoNetwork.ok == true and result.modules.ExpoNetwork.value.type == "WIFI", "no answer")
        expect("a failed probe keeps its error", result.modules.ExpoSecureStore.ok == false and result.modules.ExpoSecureStore.error == "boom", "no error")
        expect("a probe line that is not json is a failed answer naming the line", result.modules.ExpoBroken.ok == false and result.modules.ExpoBroken.error:find("not json", 1, true) ~= nil, "no error")
        expect("an expected module that never answered is listed", #result.missing == 1 and result.missing[1] == "ExpoDevice", #result.missing .. " missing")
    end
end
