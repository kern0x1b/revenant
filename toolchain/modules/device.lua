import("core.base.option")
import("core.base.process")
import("lib.detect.find_tool")
import("byteorder")

CHOSEN = "REVENANT_DEVICE"

local defaults = {host = "127.0.0.1", port = "2222", password = "", udid = ""}

local ssh_base_options = {
    "-o", "StrictHostKeyChecking=no", "-o", "UserKnownHostsFile=/dev/null",
    "-o", "LogLevel=ERROR", "-o", "ConnectTimeout=8",
    "-o", "HostKeyAlgorithms=+ssh-rsa", "-o", "PubkeyAcceptedKeyTypes=+ssh-rsa",
    "-o", "KexAlgorithms=+diffie-hellman-group1-sha1,diffie-hellman-group14-sha1",
    "-o", "Ciphers=+aes128-cbc,3des-cbc",
    "-o", "ControlMaster=auto", "-o", "ControlPersist=60"
}

-- The per-user folder of this module: the ssh control sockets, each tunnel's log and pid, and the askpass helper.
-- It is under the user's home, not /tmp, so another user cannot take a socket or a helper that this one runs.
local function state_folder()
    local home = os.getenv("HOME")
    if not home or home == "" then
        raise("the device state lives in ~/.revenant/device-state; HOME is unset, so set it")
    end
    local folder = path.join(home, ".revenant", "device-state")
    os.mkdir(folder)
    return folder
end

-- Unix socket paths are short (104 bytes on macOS), so the control path is %h-%p under the state folder.
local function ssh_options()
    return table.join(ssh_base_options, {"-o", "ControlPath=" .. path.join(state_folder(), "ssh-%h-%p")})
end

local function read_env_file(file)
    local values = {}
    if not os.isfile(file) then
        return values
    end
    for raw in io.readfile(file):gmatch("[^\n]+") do
        local line = raw:trim()
        if line ~= "" and not line:startswith("#") then
            if line:startswith("export ") then
                line = line:sub(8):ltrim()
            end
            local key, value = line:match("^([%a_][%w_]*)=(.*)$")
            if key then
                value = value:trim()
                local quote = value:sub(1, 1)
                if quote == "'" or quote == '"' then
                    local finish = value:find(quote, 2, true)
                    value = finish and value:sub(2, finish - 1) or value:sub(2)
                else
                    value = value:gsub("%s+#.*$", ""):trim()
                end
                values[key] = value
            end
        end
    end
    return values
end

local function main_checkout(root)
    local common = try { function () return os.iorunv("git", {"-C", root, "rev-parse", "--path-format=absolute", "--git-common-dir"}) end }
    common = common and common:trim() or ""
    if common == "" or path.filename(common) ~= ".git" then
        return nil
    end
    return path.directory(common)
end

local function env_file(root, name)
    local chosen = name or os.getenv(CHOSEN)
    local filename = chosen and ("device." .. chosen .. ".env") or "device.env"
    local file = path.join(root, filename)
    if not os.isfile(file) then
        local main = main_checkout(root)
        if main and main ~= path.absolute(root) and os.isfile(path.join(main, filename)) then
            return path.join(main, filename)
        end
    end
    return file
end

function bind(root, name)
    local file = env_file(root, name)
    if not os.isfile(file) and not os.getenv("DEVICE_HOST") and not os.getenv("DEVICE_UDID") then
        local known = {}
        for _, found in ipairs(os.files(path.join(root, "device*.env"))) do
            table.insert(known, path.filename(found))
        end
        byteorder.sort(known)
        raise("nothing names a phone: %s does not exist and DEVICE_HOST is unset%s. %s:%s is not a safe guess - on a machine with a USB tunnel it reaches whichever phone that tunnel serves.",
              file, #known > 0 and (" (this port has " .. table.concat(known, ", ") .. ")") or "", defaults.host, defaults.port)
    end
    local values = read_env_file(file)
    local function value(...)
        for _, key in ipairs({...}) do
            local found = values[key] or os.getenv(key)
            if found and found ~= "" then
                return found
            end
        end
    end
    return {
        host = value("DEVICE_HOST") or defaults.host,
        port = value("DEVICE_PORT") or defaults.port,
        password = value("DEVICE_PASSWORD", "DEVICE_PASS") or defaults.password,
        udid = value("DEVICE_UDID") or defaults.udid
    }
end

function where(settings)
    return settings.host .. ":" .. settings.port
end

local function leases()
    local named = os.getenv("REVENANT_DEVICE_LEASES")
    if named and named ~= "" then
        return path.absolute(named)
    end
    local home = os.getenv("HOME")
    if not home or home == "" then
        raise("the claims of a phone live in ~/.revenant/devices, shared by every cache; HOME is unset, so set REVENANT_DEVICE_LEASES to the folder")
    end
    return path.join(home, ".revenant", "devices")
end

function holder_name(given)
    return given or os.getenv("REVENANT_DEVICE_HOLDER")
end

local function lease_of(udid)
    local file = path.join(leases(), udid .. ".lease", "holder")
    if not os.isfile(file) then
        return nil
    end
    local name, expires = io.readfile(file):match("^([^\n]*)\n(%d+)")
    if not name then
        return nil
    end
    return {holder = name, expires = tonumber(expires)}
end

function lease(udid)
    local found = lease_of(udid)
    if found and found.expires <= os.time() then
        os.tryrm(path.join(leases(), udid .. ".lease"))
        return nil
    end
    return found
end

local function identified(settings)
    if settings.udid ~= "" then
        return settings.udid
    end
    if settings.host ~= "127.0.0.1" then
        return (settings.host .. "-" .. settings.port):gsub("[^%w%-%.]", "_")
    end
    raise("claiming the device on %s needs its UDID, because that port can serve any attached device: set DEVICE_UDID in device.env or the environment; xmake device list shows the attached ones", where(settings))
end

function held(settings, holder)
    local current = lease(identified(settings))
    local name = holder_name(holder)
    return current ~= nil and name ~= nil and name ~= "" and current.holder == name
end

function claim(settings, holder, minutes)
    local udid = identified(settings)
    if not holder or holder == "" then
        raise("a claim names who holds the device: --holder=NAME or REVENANT_DEVICE_HOLDER")
    end
    os.mkdir(leases())
    local folder = path.join(leases(), udid .. ".lease")
    local current = lease(udid)
    if current and current.holder ~= holder then
        raise("%s is held by %s until %s; wait for xmake device release there, or for the claim to expire", udid, current.holder, os.date("%H:%M:%S", current.expires))
    end
    if not current and not os.isdir(folder) then
        local made = try { function () os.runv("mkdir", {folder}); return true end }
        if not made then
            current = lease(udid)
            raise("%s was claimed at the same moment by %s", udid, current and current.holder or "another holder")
        end
    end
    local expires = os.time() + minutes * 60
    io.writefile(path.join(folder, "holder"), holder .. "\n" .. expires .. "\n")
    return expires
end

function release(settings, holder)
    local udid = identified(settings)
    local current = lease(udid)
    if current and current.holder ~= holder then
        raise("%s is held by %s, not by %s", udid, current.holder, tostring(holder))
    end
    os.tryrm(path.join(leases(), udid .. ".lease"))
end

SCRATCH_ROOT = "/var/root/revenant-scratch"

function scratch(holder)
    local name = holder_name(holder)
    if not name or not name:match("^%w[%w%.%-_]*$") or name:find("..", 1, true) then
        raise("the scratch folder on the phone is named after the holder, which must be letters, digits, dots, dashes and underscores: set REVENANT_DEVICE_HOLDER or --holder (got %s)", tostring(name))
    end
    return SCRATCH_ROOT .. "/" .. name
end

function wipe_scratch(settings, holder)
    if not held(settings, holder) then
        return false
    end
    local folder = scratch(holder)
    local erased = try { function ()
        run(settings, "rm -rf " .. folder)
        return true
    end }
    if not erased then
        wprint("could not erase %s on the phone; release again when it answers, or erase it by hand", folder)
    end
    return erased
end

function with_scratch(settings, name, body)
    local folder = scratch() .. "/" .. name
    run(settings, "rm -rf " .. folder .. " && mkdir -p " .. folder)
    local failure
    local result = try {
        function ()
            return body(folder)
        end,
        catch {
            function (errors)
                failure = errors
            end
        }
    }
    try { function () run(settings, "rm -rf " .. folder) end }
    if failure then
        raise("%s", tostring(failure))
    end
    return result
end

function staging()
    local name = holder_name()
    if name and name ~= "" then
        return scratch(name)
    end
    return SCRATCH_ROOT .. "/unclaimed"
end

local function admitted(settings)
    local key = settings.udid
    if key == "" then
        if settings.host == "127.0.0.1" then
            return
        end
        key = (settings.host .. "-" .. settings.port):gsub("[^%w%-%.]", "_")
    end
    local current = lease(key)
    local holder = holder_name()
    if current and current.holder ~= holder then
        raise("%s is held by %s until %s; this process runs as %s. Wait for the release, or claim it after that", key, current.holder, os.date("%H:%M:%S", current.expires), holder or "no holder (REVENANT_DEVICE_HOLDER is unset)")
    end
end

local function tunnelled_device(port)
    local listing = try { function () return os.iorunv("pgrep", {"-fl", "iproxy"}) end } or ""
    for line in listing:gmatch("[^\n]+") do
        local listened, udid = line:match("iproxy%s+(%d+)[:%s]+22%s+%-u%s+([%x%-]+)")
        if listened == tostring(port) then
            return udid
        end
    end
end

function attached()
    local found = {}
    for _, udid in ipairs(((try { function () return os.iorunv("idevice_id", {"-l"}) end }) or ""):split("%s+")) do
        if udid ~= "" then
            local function key(name)
                return ((try { function () return os.iorunv("ideviceinfo", {"-u", udid, "-k", name}) end }) or ""):trim()
            end
            local port
            local listing = try { function () return os.iorunv("pgrep", {"-fl", "iproxy"}) end } or ""
            for line in listing:gmatch("[^\n]+") do
                local listened, served = line:match("iproxy%s+(%d+)[:%s]+22%s+%-u%s+([%x%-]+)")
                if served == udid then
                    port = listened
                end
            end
            table.insert(found, {udid = udid, product = key("ProductType"), release = key("ProductVersion"), port = port, lease = lease(udid)})
        end
    end
    return found
end

local function port_open(host, port)
    return try { function ()
        os.runv("nc", {"-z", "-G", "2", host, port})
        return true
    end }
end

local TUNNEL_WAIT = 15

-- Waits until the tunnel accepts connections, polling the port until a deadline: the tunnel is
-- ready when the port answers, not after a fixed time.
local function tunnel_ready(host, port)
    local deadline = os.time() + TUNNEL_WAIT
    while not port_open(host, port) do
        if os.time() >= deadline then
            return false
        end
        os.sleep(200)
    end
    return true
end

function tunnel(settings)
    admitted(settings)
    if settings.host ~= "127.0.0.1" then
        return
    end
    local serving = tunnelled_device(settings.port)
    if serving and settings.udid ~= "" and serving ~= settings.udid then
        raise("port %s tunnels to %s, not to %s; give this device its own DEVICE_PORT (xmake device list shows the tunnels)", settings.port, serving, settings.udid)
    end
    if port_open(settings.host, settings.port) then
        return
    end
    local iproxy = find_tool("iproxy")
    if not iproxy then
        return
    end
    local udid = settings.udid
    if udid == "" then
        local attached = (try { function () return os.iorunv("idevice_id", {"-l"}) end } or ""):split("%s+")
        if #attached == 1 then
            udid = attached[1]
        end
    end
    if udid == "" then
        wprint("tunnel on %s is down and DEVICE_UDID is not set", settings.port)
        return
    end
    if serving then
        raise("a tunnel on port %s is listed for %s but refuses connections; it is not this run's, so stop it by its pid (pgrep -fl iproxy lists it) and run again", settings.port, serving)
    end
    local folder = state_folder()
    local log = path.join(folder, "iproxy-" .. settings.port .. ".log")
    local pid = os.iorunv("sh", {"-c", string.format("nohup %s %s 22 -u %s > %s 2>&1 & echo $!", iproxy.program, settings.port, udid, log)}):trim()
    io.writefile(path.join(folder, "iproxy-" .. settings.port .. ".pid"), pid .. "\n")
    if not tunnel_ready(settings.host, settings.port) then
        raise("iproxy (pid %s) did not open port %s within %d seconds; its log is %s", pid, settings.port, TUNNEL_WAIT, log)
    end
end

local function askpass()
    local helper = path.join(state_folder(), "askpass")
    if not os.isfile(helper) then
        local staged = helper .. "." .. os.getpid()
        io.writefile(staged, "#!/bin/sh\nprintf '%s\\n' \"$REVENANT_DEVICE_SECRET\"\n")
        os.runv("chmod", {"700", staged})
        os.mv(staged, helper)
    end
    return helper
end

local function authenticated(settings, program, argv)
    if settings.password == "" then
        return program, argv, nil
    end
    return program, table.join({"-o", "PubkeyAuthentication=no", "-o", "PreferredAuthentications=keyboard-interactive,password"}, argv),
           {SSH_ASKPASS = askpass(), SSH_ASKPASS_REQUIRE = "force", REVENANT_DEVICE_SECRET = settings.password}
end

local SYSTEM_DIRECTORIES = {"Applications", "Library", "System", "bin", "etc", "lib", "private", "sbin", "usr", "var"}

local TAR_ROOT = "tar would extract an archive into / from this command: an archive rooted at / writes Applications/ and usr/ over the phone. Install one app with cd /Applications && tar xzf <archive whose only top entry is Name.app>, and copy support files to their exact paths"

local RM_WIPE = "rm would remove %s, which is a system directory or everything under one: name the one app as /Applications/<name>.app, and remove a support file by its exact path"

local function listed(names, name)
    for _, item in ipairs(names) do
        if item == name then
            return true
        end
    end
    return false
end

local function components(p)
    local parts = {}
    for part in p:gmatch("[^/]+") do
        table.insert(parts, part)
    end
    return parts
end

local function is_root(p)
    return p ~= nil and p:match("^/+%.?/*$") ~= nil
end

local function resolve(cwd, target)
    local base = target:startswith("/") and "" or cwd
    if base == nil then
        return nil
    end
    local parts = {}
    for _, part in ipairs(components(base .. "/" .. target)) do
        if part == ".." then
            table.remove(parts)
        elseif part ~= "." then
            table.insert(parts, part)
        end
    end
    return "/" .. table.concat(parts, "/")
end

local function has_glob(part)
    return part == "." or part == ".." or part:find("[%*%?%[]") ~= nil
end

local function wipes(p)
    local parts = components(p)
    if #parts == 0 or has_glob(parts[1]) then
        return true
    end
    if parts[1] == "Applications" then
        return #parts == 1 or has_glob(parts[2]) or not parts[2]:match("%.app$")
    end
    if not listed(SYSTEM_DIRECTORIES, parts[1]) then
        return false
    end
    return #parts == 1 or (#parts == 2 and has_glob(parts[2]))
end

local function segments(command)
    local found = {}
    local text = command:gsub("[;|&(){}\n]", "\n")
    for line in text:gmatch("[^\n]+") do
        table.insert(found, line)
    end
    return found
end

local function tar_extracts(args)
    local extract, directories = false, {}
    for index = 2, #args do
        local arg = args[index]
        if arg == "--extract" or arg == "--get" then
            extract = true
        elseif arg:startswith("--directory=") then
            table.insert(directories, arg:sub(13))
        elseif arg == "-C" or arg == "--directory" then
            table.insert(directories, args[index + 1] or "")
        elseif arg:match("^%-[^%-]") and arg:find("x", 2, true) then
            extract = true
        elseif index == 2 and arg:match("^%a+$") and arg:find("x", 1, true) then
            extract = true
        end
    end
    return extract, directories
end

function refused_command(command)
    local cwd
    local text = command:gsub("[\"']", "")
    for _, segment in ipairs(segments(text)) do
        local args = {}
        for word in segment:gmatch("%S+") do
            table.insert(args, word)
        end
        local program = args[1] and path.filename(args[1])
        if program == "cd" or program == "pushd" then
            if args[2] == nil then
                cwd = "/var/root"
            else
                cwd = resolve(cwd, args[2])
            end
        elseif program == "tar" then
            local extract, directories = tar_extracts(args)
            if extract then
                if is_root(cwd) then
                    return TAR_ROOT
                end
                for _, directory in ipairs(directories) do
                    local target = resolve(cwd, directory)
                    if target and is_root(target) then
                        return TAR_ROOT
                    end
                end
            end
        elseif program == "rm" then
            for index = 2, #args do
                if not args[index]:startswith("-") then
                    local target = resolve(cwd, args[index])
                    if target and wipes(target) then
                        return string.format(RM_WIPE, target)
                    end
                end
            end
        end
    end
end

function run(settings, command, opt)
    opt = opt or {}
    local refused = refused_command(command)
    if refused then
        raise("%s", refused)
    end
    if command:find("killall", 1, true) then
        wprint("killing a VoIP application makes iOS 6 relaunch it and kill it again for holding a file lock (0xdead10cc); quit it from the switcher instead")
    end
    tunnel(settings)
    local program, argv, envs = authenticated(settings, "ssh", table.join(ssh_options(), {"-p", settings.port, "root@" .. settings.host, command}))
    if opt.capture then
        return os.iorunv(program, argv, {envs = envs})
    end
    os.execv(program, argv, {envs = envs, try = opt.try})
end

function copy(settings, localfile, remote)
    tunnel(settings)
    local program, argv, envs = authenticated(settings, "scp", table.join(ssh_options(), {"-P", settings.port, localfile, "root@" .. settings.host .. ":" .. remote}))
    os.execv(program, argv, {envs = envs})
end

function fetch(settings, remote, localfile)
    tunnel(settings)
    local program, argv, envs = authenticated(settings, "scp", table.join(ssh_options(), {"-P", settings.port, "root@" .. settings.host .. ":" .. remote, localfile}))
    return try { function ()
        os.runv(program, argv, {envs = envs})
        return true
    end }
end

function app_archive(app, archive)
    local name = path.filename(app)
    if not name:match("%.app$") then
        raise("%s is not an app bundle, so it has no archive of its own", app)
    end
    os.execv("/usr/bin/env", {"COPYFILE_DISABLE=1", "tar", "--no-xattrs", "--no-mac-metadata", "-czf", archive, "-C", path.directory(app), name})
    local listing = os.iorunv("tar", {"-tzf", archive})
    for entry in listing:gmatch("[^\n]+") do
        if not entry:startswith(name .. "/") then
            raise("%s holds %s, which is outside %s; an app archive holds only that bundle", archive, entry, name)
        end
    end
end

function app_install_command(name, archive)
    return string.format("cd /Applications && rm -rf /Applications/%s && tar xzf %s; status=$?; rm -f %s; [ $status -eq 0 ] && chmod -R 755 /Applications/%s", name, archive, archive, name)
end

local function same_identity(settings, app)
    import("apple.bundle")
    local name = path.filename(app)
    local fetched = os.tmpfile() .. ".plist"
    if not fetch(settings, "/Applications/" .. name .. "/Info.plist", fetched) or not os.isfile(fetched) then
        return
    end
    local installed = bundle.read_plist(fetched).CFBundleIdentifier
    os.rm(fetched)
    local packaged = bundle.read_plist(path.join(app, "Info.plist")).CFBundleIdentifier
    if installed ~= packaged then
        raise("/Applications/%s on the phone is %s, and this install would replace it with %s; SpringBoard would lose the app until a reboot, so remove the installed one first", name, tostring(installed), tostring(packaged))
    end
end

local function plain_path(p)
    if not p:startswith("/") or p:endswith("/") or p:find("[%*%?%[]") then
        return false
    end
    local parts = components(p)
    if #parts < 2 then
        return false
    end
    for _, part in ipairs(parts) do
        if part == "." or part == ".." then
            return false
        end
    end
    return true
end

local function install_file(settings, localfile, remote)
    if not os.isfile(localfile) then
        raise("%s is not a file, so it cannot be installed at %s", localfile, remote)
    end
    if not plain_path(remote) then
        raise("%s is not a plain destination for a support file: give its exact path, such as /usr/lib/revenant/org.revenant.backports/libName.dylib", remote)
    end
    local folder = staging()
    run(settings, "mkdir -p " .. folder)
    local staged = folder .. "/" .. path.filename(remote)
    copy(settings, localfile, staged)
    run(settings, string.format("mv -f %s %s && chown root:wheel %s && chmod 755 %s; status=$?; rm -f %s; [ $status -eq 0 ]", staged, remote, remote, remote, staged))
end

function install_app(settings, app, opt)
    local name = path.filename(app)
    if not name:match("^[%w%._%-]+%.app$") or not os.isdir(app) then
        raise("%s is not an app bundle directory: install_app takes one Name.app directory", app)
    end
    same_identity(settings, app)
    local archive = os.tmpfile() .. ".tgz"
    app_archive(app, archive)
    local folder = staging()
    run(settings, "mkdir -p " .. folder)
    local remote = folder .. "/" .. name .. ".tgz"
    copy(settings, archive, remote)
    os.rm(archive)
    run(settings, app_install_command(name, remote))
    for _, support in ipairs((opt and opt.support) or {}) do
        install_file(settings, support.from, support.to)
    end
    if opt and opt.after then
        run(settings, opt.after)
    end
end

function reverse_tunnel(settings, port)
    tunnel(settings)
    local forwarded = {"-o", "ControlMaster=no", "-o", "ControlPath=none"}
    local program, argv, extra = authenticated(settings, "ssh", table.join(forwarded, ssh_options(),
                                               {"-N", "-R", port .. ":127.0.0.1:" .. port, "-p", settings.port, "root@" .. settings.host}))
    local envs = {}
    for key, value in pairs(table.join(os.getenvs(), extra or {})) do
        table.insert(envs, key .. "=" .. value)
    end
    return process.openv(program, argv, {envs = envs})
end

function uninstall_command(packages, opt)
    for _, name in ipairs(packages) do
        if not name:match("^[%w%.%+%-]+$") then
            raise("%s is not a Debian package name", name)
        end
    end
    local removal = string.format("dpkg -r %s", table.concat(packages, " "))
    if opt and opt.keep then
        return removal
    end
    return removal .. [[ && while :; do
state=$(dpkg-query -W -f='${Package}|${Status}|${Depends}\n' | grep '|install ok installed|' || [ $? -eq 1 ])
removed=
for p in $(echo "$state" | sed 's/|.*//' | grep -e '^org\.revenant\.libcxx-' -e '^org\.revenant\.swift-runtime-'); do
if ! echo "$state" | grep -q "$p ("; then dpkg -r $p && removed=1; fi
done
[ -z "$removed" ] && break
done]]
end

function runtime_key(package)
    return package:match("^org%.revenant%.swift%-runtime%-(%x+)$") or package:match("^org%.revenant%.swift%-runtime%-ui%-(%x+)$")
end

function revenant_links(listing)
    local links = {}
    for line in listing:gmatch("[^\r\n]+") do
        local package, image = line:match("^%s*/usr/lib/revenant/([^/%s]+)/([^/%s]+)")
        if package then
            table.insert(links, {package = package, image = image})
        end
    end
    return links
end

function runtime_links(listing)
    local links = {}
    for _, link in ipairs(revenant_links(listing)) do
        if runtime_key(link.package) then
            table.insert(links, link)
        end
    end
    return links
end

function runtime_problems(scanned, installed, host_key)
    local problems, warnings, used = {}, {}, {}
    for _, item in ipairs(scanned) do
        local images = {}
        for _, link in ipairs(item.links) do
            images[link.package] = images[link.package] or {}
            table.insert(images[link.package], link.image)
        end
        for _, package in ipairs(table.orderkeys(images)) do
            local key = runtime_key(package)
            used[key] = used[key] or {}
            if used[key][#used[key]] ~= item.file then
                table.insert(used[key], item.file)
            end
            local named = string.format("%s links %s (%s)", item.file, package, table.concat(images[package], ", "))
            if not installed[package] then
                table.insert(problems, named .. ", which is not installed on the phone")
            elseif host_key and key ~= host_key then
                table.insert(problems, string.format("%s, and the host links org.revenant.swift-runtime-%s: a process that loads both holds two Swift runtimes, libobjc registers the classes of the first only, and a string of the second stops with '-[__SharedStringStorage _fastCharacterContents]: unrecognized selector'",
                                                     named, host_key))
            end
        end
    end
    local keys = table.orderkeys(used)
    if not host_key and #keys > 1 then
        local parts = {}
        for _, key in ipairs(keys) do
            table.insert(parts, string.format("%s by %s", key, table.concat(used[key], ", ")))
        end
        table.insert(warnings, string.format("the installed packages link %d Swift runtimes (%s): a program that loads libraries of two of them holds two Swift runtimes", #keys, table.concat(parts, "; ")))
    end
    return problems, warnings
end

function installed_packages(settings)
    local installed = {}
    for line in run(settings, [[dpkg-query -W -f='${Package}|${Status}\n']], {capture = true}):gmatch("[^\r\n]+") do
        local name, status = line:match("^([^|]+)|(.*)$")
        if name and status:find("install ok installed", 1, true) then
            installed[name] = true
        end
    end
    return installed
end

local function listing_of(settings, remote)
    local file = os.tmpfile()
    local fetched = fetch(settings, remote, file) and os.isfile(file)
    local text = fetched and os.iorunv("otool", {"-arch", "armv7", "-L", file})
    os.tryrm(file)
    if not text then
        raise("cannot read %s from the phone, so the Swift runtime it links is not known", remote)
    end
    return text
end

local function followed(package)
    return package:startswith("org.revenant.") and package ~= "org.revenant.backports" and not package:startswith("org.revenant.libcxx-") and
           not package:match("^org%.revenant%.swift%-runtime%-%x+$")
end

function runtime_scan(settings, roots)
    local scanned, queue, seen = {}, {}, {}
    local function files_of(command)
        local files = {}
        for line in run(settings, command, {capture = true}):gmatch("[^\r\n]+") do
            if line:match("^/usr/lib/revenant/[^/]+/[^/]+%.dylib$") then
                table.insert(files, line)
            end
        end
        return files
    end
    local function scan(file)
        local listing = listing_of(settings, file)
        table.insert(scanned, {file = file, package = file:match("^/usr/lib/revenant/([^/]+)/"), links = runtime_links(listing)})
        return revenant_links(listing)
    end
    if not roots then
        for _, file in ipairs(files_of([[for d in /usr/lib/revenant/org.revenant.*-*; do case "$d" in */org.revenant.swift-runtime-[0-9a-f]*|*/org.revenant.libcxx-*) ;; *) for f in "$d"/*.dylib; do if [ -e "$f" ]; then grep -l 'org.revenant.swift-runtime-' "$f" || [ $? -eq 1 ]; fi; done;; esac; done]])) do
            scan(file)
        end
        return scanned
    end
    for _, package in ipairs(roots) do
        queue[#queue + 1] = package
    end
    local index = 1
    while queue[index] do
        local package = queue[index]
        index = index + 1
        if not seen[package] and followed(package) then
            seen[package] = true
            for _, file in ipairs(files_of(string.format("for f in /usr/lib/revenant/%s/*.dylib; do if [ -e \"$f\" ]; then echo \"$f\"; fi; done", package))) do
                for _, link in ipairs(scan(file)) do
                    if link.package ~= package then
                        queue[#queue + 1] = link.package
                    end
                end
            end
        end
    end
    return scanned
end

function runtime_audit(settings, roots, host_key)
    for _, package in ipairs(roots or {}) do
        if not package:match("^[%w%.%+%-]+$") then
            raise("%s is not a Debian package name", package)
        end
    end
    return runtime_problems(runtime_scan(settings, roots), installed_packages(settings), host_key)
end

function identity_conflicts(settings, stage)
    import("apple.bundle")
    local conflicts = {}
    for _, plist in ipairs(os.files(path.join(stage, "Applications", "*.app", "Info.plist"))) do
        local packaged = bundle.read_plist(plist).CFBundleIdentifier
        local relative = path.relative(plist, stage)
        local fetched = os.tmpfile() .. ".plist"
        if fetch(settings, "/" .. relative, fetched) and os.isfile(fetched) then
            local installed = bundle.read_plist(fetched).CFBundleIdentifier
            os.rm(fetched)
            if installed ~= packaged then
                table.insert(conflicts, string.format("/%s on the phone is %s, and this package installs %s over it; SpringBoard would lose the app until a reboot, so remove the installed one first", path.directory(relative), tostring(installed), tostring(packaged)))
            end
        end
    end
    return conflicts
end

-- seconds is the capture duration the caller asks for: the reader runs that long on purpose, then it is stopped.
-- The reader is ours, so its status must be 0 or the SIGTERM sent to it (143).
function log(settings, seconds, text)
    admitted(settings)
    local syslog = find_tool("idevicesyslog")
    if not syslog then
        raise("idevicesyslog is not installed; brew install libimobiledevice reads the phone's log over USB without Xcode")
    end
    local argv = {}
    if settings.udid ~= "" then
        table.join2(argv, {"-u", settings.udid})
    end
    if text and text ~= "" then
        table.join2(argv, {"-m", text})
    end
    os.execv("sh", {"-c", string.format("%s %s <&0 & reader=$!; sleep %d; kill $reader; wait $reader; s=$?; [ $s -eq 0 ] || [ $s -eq 143 ]",
                                       syslog.program, os.args(argv), seconds)})
end

-- The guest tools a revenant image carries on the phone. The toolchain builds them, so every component that drives a
-- phone reaches them through this module.
local GUEST_TOOLS = {sblaunch = "/usr/libexec/revenant-sblaunch", shot = "/usr/libexec/revenant-shot", unlock = "/usr/libexec/revenant-unlock"}
SBLAUNCH = GUEST_TOOLS.sblaunch
SHOT = GUEST_TOOLS.shot
UNLOCK = GUEST_TOOLS.unlock

function guest_tool(name)
    return assert(GUEST_TOOLS[name], "no guest tool " .. tostring(name))
end

-- Copies the three guest tools from the install folder signed in dir to the phone.
function provision_tools(settings, dir)
    for _, name in ipairs({"sblaunch", "shot", "unlock"}) do
        provision(settings, path.join(dir, "revenant-" .. name), GUEST_TOOLS[name])
    end
    run(settings, "mkdir -p /var/revenant && chmod 777 /var/revenant")
end

EMULATOR_CONDITIONS = "--arg -AppleLanguages --arg '(en)' --arg -AppleLocale --arg en_US --env TZ=America/Los_Angeles"
SLIDE_POINTS = {
    iPad = {knob = {287, 64}, finish = 553},
    iPhone = {knob = {52.5, 48.5}, finish = 240},
}

-- Deliberate durations, each where the phone gives no reply to wait for: revenant-unlock prints nothing when the
-- screen has woken, and a lock slide has no state the sliding process can read back in time.
WAKE_SETTLE = 1000
POLL = 200

-- Polls a condition until it holds or the deadline passes; the condition is observed, never assumed.
local function until_true(seconds, condition)
    local deadline = os.time() + seconds
    while not condition() do
        if os.time() >= deadline then
            return false
        end
        os.sleep(POLL)
    end
    return true
end

-- A probe is a command whose failure is an answer, not an error: it returns the output, or nil when the command
-- failed (a missing file, a process not running). Only a probe may read a failure that way.
function probe(settings, command)
    local refused = refused_command(command)
    if refused then
        raise("%s", refused)
    end
    tunnel(settings)
    local program, argv, envs = authenticated(settings, "ssh", table.join(ssh_options(), {"-p", settings.port, "root@" .. settings.host, command}))
    return try { function ()
        return os.iorunv(program, argv, {envs = envs})
    end }
end

-- The phone of the current folder, when it is claimed by this holder; the claim is checked before anything runs.
function claimed(root)
    local settings = bind(root)
    local key = settings.udid ~= "" and settings.udid
    if not key and settings.host ~= "127.0.0.1" then
        key = (settings.host .. "-" .. settings.port):gsub("[^%w%-%.]", "_")
    end
    if not key then
        raise("the phone has no DEVICE_UDID, so whether it is claimed cannot be told: set it in device.env")
    end
    local holder = holder_name()
    local current = lease(key)
    if not holder or not current or current.holder ~= holder then
        raise("the phone is not claimed by %s: claim it first (workspace skill device-session, xmake device claim) and export REVENANT_DEVICE_HOLDER",
              holder or "anyone (REVENANT_DEVICE_HOLDER is unset)")
    end
    return settings
end

function screen_size(settings)
    local width, height = (probe(settings, UNLOCK .. " screen") or ""):match("(%d+)%s+(%d+)")
    if not height then
        raise("revenant-unlock screen did not report the screen size")
    end
    return tonumber(width), tonumber(height)
end

function screenshot(settings, file)
    if not probe(settings, SHOT .. " /tmp/screenshot.png") then
        raise("the phone took no screenshot")
    end
    if not fetch(settings, "/tmp/screenshot.png", file) then
        raise("the screenshot could not be fetched to %s", file)
    end
end

-- Copies a guest tool to the phone when its content differs, and makes it executable.
function provision(settings, file, remote)
    if not os.isfile(file) then
        raise("%s was not built: it is a target of the SwiftUIDemo component", file)
    end
    local current = (probe(settings, "sha256sum " .. remote .. " | cut -d' ' -f1") or ""):match("%x+")
    if current ~= hash.sha256(file) then
        local folder = staging()
        local staged = folder .. "/" .. path.filename(remote)
        run(settings, "mkdir -p " .. folder)
        copy(settings, file, staged)
        run(settings, "mv " .. staged .. " " .. remote)
    end
    run(settings, "chmod 755 " .. remote)
end

-- Raises when a library the binary links from the platform is not on the phone.
function check_platform(settings, binary)
    local missing = {}
    for line in (os.iorun("otool -L " .. binary) or ""):gmatch("[^\n]+") do
        local lib = line:match("^%s*(/usr/lib/revenant/%S+)")
        if lib and not line:find(", weak)", 1, true) and not probe(settings, "test -f " .. lib .. " && echo present") then
            table.insert(missing, lib)
        end
    end
    if #missing > 0 then
        raise("the phone lacks %s, which %s links: install the revenant platform package that provides it (org.revenant.backports) on this phone first",
              table.concat(missing, ", "), path.filename(binary))
    end
end

local slid = false

-- Unlocks a screen that shows a lock without a passcode, by the slide the model's measured points give.
function unlock(settings)
    local state = (probe(settings, UNLOCK .. " status") or ""):match("%a+")
    if state == "unlocked" then
        return
    end
    if state ~= "locked" then
        raise("the screen is %s: revenant-unlock slides only a lock screen without a passcode", state or "not readable")
    end
    local model = (probe(settings, "sysctl -n hw.machine") or ""):match("^(%a+)")
    local measured = SLIDE_POINTS[model]
    if not measured then
        raise("the phone is a %s, whose lock slide is not measured: add it to SLIDE_POINTS", model or "model nobody read")
    end
    local width, height = screen_size(settings)
    local y = (height - measured.knob[2]) / height
    local slide = {string.format("%.4f", measured.knob[1] / width), string.format("%.4f", y),
                   string.format("%.4f", measured.finish / width), string.format("%.4f", y)}
    run(settings, UNLOCK .. " wake")
    os.sleep(WAKE_SETTLE)
    run(settings, UNLOCK .. " drag " .. table.concat(slide, " "))
    if not until_true(15, function () return (probe(settings, UNLOCK .. " status") or ""):match("%a+") == "unlocked" end) then
        raise("the screen is still locked after the slide to unlock")
    end
    slid = true
end

-- Locks the screen again when unlock slid it; the phone's own lock is the state it was in.
function relock(settings)
    if not slid then
        return
    end
    local state = (probe(settings, UNLOCK .. " lock") or ""):match("%a+")
    if state == "locked" then
        slid = false
    else
        wprint("the phone did not lock again: revenant-unlock lock printed %s", state or "nothing")
    end
end

-- Starts an app on the phone through sblaunch and waits until SpringBoard lists it as running.
-- The app's jobs are stopped first, through launchctl, opt.clear is the paths to remove, opt.setup a command run before
-- the launch, opt.stdout and opt.stderr the files the app writes, opt.bundle the bundle identifier.
function launch(settings, opt)
    unlock(settings)
    local running = "launchctl list | awk '{print $3}' | grep -e '^UIKitApplication:" .. opt.bundle .. "'"
    if probe(settings, running) then
        probe(settings, "for job in $(" .. running .. "); do launchctl stop \"$job\"; done")
        if not until_true(10, function () return not probe(settings, running) end) then
            raise("the app %s did not stop on the phone when launchctl stopped its job", opt.bundle)
        end
    end
    run(settings, "rm -rf " .. table.concat(opt.clear, " ") .. "; " .. (opt.setup or "true")
        .. "; " .. SBLAUNCH .. " --stdout " .. opt.stdout .. " --stderr " .. opt.stderr .. " " .. EMULATOR_CONDITIONS .. " " .. opt.bundle)
    if not until_true(10, function () return probe(settings, "launchctl list | grep 'UIKitApplication:" .. opt.bundle .. "' && echo running") end) then
        raise("the app %s did not start on the phone, though the launcher returned; its stderr: %s",
              opt.bundle, probe(settings, "cat " .. opt.stderr) or "nothing")
    end
end
