local shared = import("shared", {rootdir = path.join(os.projectdir(), "tests", "toolchain"), anonymous = true})
local fixtures = import("fixtures", {rootdir = shared.folder("tests", "addon"), anonymous = true})

-- Only keys that need no configuration: any other makes Bazel resolve its own modules from a registry.
local KEYS = {"output_base", "repository_cache", "max-heap-size"}
local HEAP_OPTION, HEAP_REPORTED = "--host_jvm_args=-Xmx1536m", "1610MB"
local RC_HEAP_REPORTED = "1073MB"

function failures(opt)
    local found = {}
    local toolchain = import("bazel", {rootdir = opt.modules, anonymous = true})
    local bazel = path.join(opt.bazel, "bin", "bazel")
    local folder = fixtures.scratch()
    local home = path.join(folder, "home")
    local workspace = path.join(folder, "workspace")
    local root = path.join(folder, "output")
    os.mkdir(home)
    os.mkdir(workspace)
    io.writefile(path.join(workspace, "MODULE.bazel"), "")
    local registry = path.join(folder, "registry")
    os.mkdir(registry)
    local rc_cache = path.join(folder, "rc-cache")

    local function run(arguments)
        return os.iorunv(bazel, arguments, {curdir = workspace, envs = {HOME = home}})
    end

    local version = run({"--version"}):trim()
    if version ~= "bazel " .. opt.bazel_version then
        table.insert(found, "bazel --version must print bazel " .. opt.bazel_version .. ", and printed " .. version)
    end

    local servers = {}
    local function info(startup)
        table.insert(servers, startup)
        local values = {}
        for line in run(table.join(startup, {"info", "--registry=file://" .. registry}, KEYS)):gmatch("[^\n]+") do
            local key, value = line:match("^([%w_-]+): (.*)$")
            if key then
                values[key] = value
            end
        end
        return values
    end

    local function check()
        local started = toolchain.startup_options(root)
        local without = info(started)
        io.writefile(path.join(home, ".bazelrc"),
                     "startup --host_jvm_args=-Xmx1024m\ncommon --repository_cache=" .. rc_cache .. "\n")
        local with = info(started)
        for _, key in ipairs(KEYS) do
            if not without[key] or with[key] ~= without[key] then
                table.insert(found, string.format("a ~/.bazelrc must not change bazel info: %s was %s without it and %s with it",
                                                  key, tostring(without[key]), tostring(with[key])))
            end
        end

        local heap = info(table.join(started, {HEAP_OPTION}))["max-heap-size"]
        if heap ~= HEAP_REPORTED then
            table.insert(found, string.format("the startup option %s must reach the server: max-heap-size is %s, not %s",
                                              HEAP_OPTION, tostring(heap), HEAP_REPORTED))
        end

        local read = table.remove_if(table.clone(started), function (_, option) return option == "--nohome_rc" end)
        local control = info(read)
        if control["max-heap-size"] ~= RC_HEAP_REPORTED or not (control["repository_cache"] or ""):endswith("/rc-cache") then
            table.insert(found, string.format("without --nohome_rc the same ~/.bazelrc must take effect, or the check above proves nothing: max-heap-size is %s, repository_cache is %s",
                                              tostring(control["max-heap-size"]), tostring(control["repository_cache"])))
        end
    end

    local function shutdown()
        for _, startup in ipairs(servers) do
            run(table.join(startup, {"shutdown"}))
        end
        servers = {}
    end

    local function survivors()
        local status = os.execv("pgrep", {"-f", "--output_user_root=" .. root}, {try = true, stdout = os.nuldev(), stderr = os.nuldev()})
        if status == 0 then
            table.insert(found, "a bazel server of " .. root .. " outlives the test after bazel shutdown")
        end
    end

    try {
        check,
        catch {
            function (errors)
                shutdown()
                survivors()
                raise(errors)
            end
        }
    }
    shutdown()
    survivors()
    os.vrunv("chmod", {"-R", "u+w", folder})
    os.tryrm(folder)
    return found
end
