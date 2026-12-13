import("fixtures")
import("core.base.process")

-- holder downloads a package whose server accepts the connection and never answers; waiter waits for the package
-- lock the holder keeps. With the stall bound the holder fails with a message and releases the lock, the waiter
-- takes it, downloads from a later connection, and installs. On a checkout without the bound the holder never ends,
-- and the wait below times out.

-- the bounds are curl's own, from CURL_HOME/.curlrc (xmakew sets them for every run): no data for STALL seconds gives
-- up an attempt, RETRY more attempts follow, so the server stalls CONNECTIONS connections before it serves
local STALL = 2
local RETRY = 1
local CONNECTIONS = RETRY + 1
local HOLDER_LIMIT = 120
local WAITER_LIMIT = 120

-- accepts the first STALL connections and never answers them, then serves the archive
local LISTENER = [[
import socket, sys
port, stall, payload = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3]
data = open(payload, "rb").read()
s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("127.0.0.1", port))
s.listen(16)
print("listening", flush=True)
n = 0
while True:
    c, _ = s.accept()
    n += 1
    print("conn %d %s" % (n, "stall" if n <= stall else "serve"), flush=True)
    if n <= stall:
        continue
    try:
        c.recv(65536)
        c.sendall(b"HTTP/1.1 200 OK\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % len(data) + data)
    finally:
        c.close()
]]

local ARCHIVE = [[
import sys, zipfile
with zipfile.ZipFile(sys.argv[1], "w") as z:
    z.writestr("hello.txt", "hello\n")
]]

local function package_recipe(url, sha)
    return table.concat({
        "package(\"hangpkg\")",
        "    set_kind(\"library\")",
        "    add_urls(\"" .. url .. "\")",
        "    add_versions(\"1.0\", \"" .. sha .. "\")",
        "    on_install(function (package)",
        "        print(\"hangpkg: installed by \" .. os.getenv(\"REPRO_NAME\"))",
        "    end)",
        "package_end()",
        ""
    }, "\n")
end

-- wait until the condition holds, or the limit in seconds is spent
local function wait_for(condition, seconds)
    local started = os.mclock()
    while not condition() do
        if os.mclock() - started > seconds * 1000 then
            return false
        end
        os.sleep(200)
    end
    return true
end

function failures()
    local found = {}
    local function expect(condition, line)
        if not condition then
            table.insert(found, line)
        end
    end

    local folder = fixtures.scratch()
    local port = 20000 + os.getpid() % 20000
    local url = "http://127.0.0.1:" .. port .. "/hang-1.0.zip"
    local archive = path.join(folder, "hang-1.0.zip")
    os.vrunv("python3", {"-I", "-c", ARCHIVE, archive})
    local sha = hash.sha256(archive)
    local listenerfile = path.join(folder, "listener.py")
    io.writefile(listenerfile, LISTENER)
    local repository = path.join(folder, "repo")
    io.writefile(path.join(repository, "packages", "h", "hangpkg", "xmake.lua"), package_recipe(url, sha))
    local curlhome = path.join(folder, "curl")
    os.mkdir(curlhome)
    io.writefile(path.join(curlhome, ".curlrc"), table.concat({
        "connect-timeout = 10", "speed-limit = 1", "speed-time = " .. STALL, "retry = " .. RETRY, "retry-delay = 0", ""
    }, "\n"))
    local envs = {XMAKE_GLOBALDIR = path.join(folder, "store"), XMAKE_MAIN_REPO = fixtures.empty_repository(folder),
                  XMAKE_DOWNLOADER = "curl", CURL_HOME = curlhome}
    os.mkdir(envs.XMAKE_GLOBALDIR)
    local projects = {}
    for _, name in ipairs({"holder", "waiter"}) do
        local project = path.join(folder, name)
        os.mkdir(project)
        io.writefile(path.join(project, "xmake.lua"), table.concat({
            "add_repositories(\"fake " .. repository .. "\")",
            "add_requires(\"fake@hangpkg\")",
            "target(\"nop\")",
            "    set_kind(\"phony\")",
            "    add_packages(\"hangpkg\")",
            ""
        }, "\n"))
        projects[name] = project
    end

    -- the listener: it prints "listening" once the port is bound
    local listenerlog = path.join(folder, "listener.log")
    local listener = process.openv("python3", {"-I", listenerfile, tostring(port), tostring(CONNECTIONS), archive},
                                   {stdout = listenerlog, stderr = listenerlog})
    local listening = wait_for(function () return (io.readfile(listenerlog) or ""):find("listening", 1, true) end, 30)
    expect(listening, "the test server did not start: " .. (io.readfile(listenerlog) or ""))

    local program = os.programfile()
    local holderlog = path.join(folder, "holder.log")
    local holderexit = path.join(folder, "holder.exit")
    -- the holder's environment is given on its command line: process.openv does not take envs
    local assignments = {}
    for name, value in pairs(table.join(envs, {REPRO_NAME = "holder"})) do
        table.insert(assignments, name .. "='" .. value .. "'")
    end
    local holder = process.openv("sh", {"-c", string.format("env %s '%s' require -y -P '%s' > '%s' 2>&1; echo $? > '%s'",
                                                          table.concat(assignments, " "), program, projects.holder,
                                                          holderlog, holderexit)},
                                 {curdir = projects.holder})
    local holding = wait_for(function () return (io.readfile(listenerlog) or ""):find("conn 1", 1, true) end, 60)
    expect(holding, "the holder did not start downloading: " .. (io.readfile(holderlog) or ""))

    -- the waiter starts once the holder is downloading, so it finds the package lock taken
    local waiterlog = path.join(folder, "waiter.log")
    local started = os.mclock()
    local status, errors = os.execv(program, {"require", "-y", "-P", projects.waiter},
                                    {envs = table.join(os.getenvs(), envs, {REPRO_NAME = "waiter"}), curdir = projects.waiter,
                                     stdout = waiterlog, stderr = waiterlog, try = true, timeout = WAITER_LIMIT * 1000})
    local waiter = io.readfile(waiterlog) or ""
    expect(errors ~= "wait process timeout",
           "the waiter was still waiting after " .. WAITER_LIMIT .. " seconds, the holder keeps the package lock: " .. waiter)
    expect(status == 0, "the waiter did not exit 0 (" .. tostring(status) .. "): " .. waiter)
    expect(waiter:find("hangpkg: installed by waiter", 1, true),
           "the waiter did not install after the holder let go: " .. waiter)
    expect(os.mclock() - started < (WAITER_LIMIT + 30) * 1000, "the waiter took too long")

    -- the holder ends by its own bound, with a message, and lets the lock go
    local finished = wait_for(function () return os.isfile(holderexit) end, HOLDER_LIMIT)
    if finished then
        local code = (io.readfile(holderexit) or ""):trim()
        local output = io.readfile(holderlog) or ""
        expect(code ~= "0", "the holder exited 0 although its downloads stalled: " .. output)
        expect(output:find("Operation too slow", 1, true),
               "the holder does not say its download stalled: " .. output)
    else
        expect(false, "the holder did not end within " .. HOLDER_LIMIT .. " seconds: it keeps the package lock")
    end

    try { function () holder:kill() end }
    holder:close()
    try { function () listener:kill() end }
    listener:close()
    os.tryrm(folder)
    return found
end
