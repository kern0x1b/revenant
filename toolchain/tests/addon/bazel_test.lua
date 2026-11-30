import("fixtures")

local KEYS = {"bazel-bin", "output_base", "max-heap-size"}
local RC = "startup --host_jvm_args=-Xmx1024m\ncommon --compilation_mode=dbg\n"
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

    local function run(arguments)
        return os.iorunv(bazel, arguments, {curdir = workspace, envs = {HOME = home}})
    end

    local version = run({"--version"}):trim()
    if version ~= "bazel " .. opt.bazel_version then
        table.insert(found, "bazel --version must print bazel " .. opt.bazel_version .. ", and printed " .. version)
    end

    local last
    local function info(startup)
        last = startup
        local values = {}
        for line in run(table.join(startup, {"info"})):gmatch("[^\n]+") do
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
        io.writefile(path.join(home, ".bazelrc"), RC)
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
        if control["max-heap-size"] ~= RC_HEAP_REPORTED or not (control["bazel-bin"] or ""):find("-dbg/", 1, true) then
            table.insert(found, string.format("without --nohome_rc the same ~/.bazelrc must take effect, or the check above proves nothing: max-heap-size is %s, bazel-bin is %s",
                                              tostring(control["max-heap-size"]), tostring(control["bazel-bin"])))
        end
    end

    local function shutdown()
        if last then
            run(table.join(last, {"shutdown"}))
        end
    end

    try {
        check,
        catch {
            function (errors)
                shutdown()
                raise(errors)
            end
        }
    }
    shutdown()
    os.vrunv("chmod", {"-R", "u+w", folder})
    os.tryrm(folder)
    return found
end
