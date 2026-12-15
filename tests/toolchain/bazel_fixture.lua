-- A copy of the fixture workspace in a scratch folder, the consumer project which writes a toolchain for it, and Bazel
-- run in it: what the suites of the Bazel toolchain share.
local shared = import("shared", {rootdir = path.join(os.projectdir(), "tests", "toolchain"), anonymous = true})
local fixtures = import("fixtures", {rootdir = shared.folder("tests", "addon"), anonymous = true})

-- The build must not need a selected Xcode, so every process of a suite is given the Command Line Tools.
local COMMAND_LINE_TOOLS = "/Library/Developer/CommandLineTools"

-- What keeps a suite from running on this machine, if anything does.
function missing()
    if not os.isdir(COMMAND_LINE_TOOLS) then
        return COMMAND_LINE_TOOLS .. " is not there, and this suite builds with it as the developer directory; install it with xcode-select --install"
    end
end

function prepare(opt)
    local toolchain = import("bazel", {rootdir = opt.modules, anonymous = true})
    local bazel = path.join(opt.bazel, "bin", "bazel")
    local repository = path.absolute(os.projectdir())
    local folder = fixtures.scratch()
    local envs = {DEVELOPER_DIR = COMMAND_LINE_TOOLS}
    local made = {
        folder = folder,
        fixture = shared.folder("tests", "data", "bazel_toolchain"),
        workspace = path.join(folder, "workspace"),
        out = path.join(folder, "out")
    }

    local consumer = path.join(folder, "consumer")
    os.mkdir(consumer)
    io.writefile(path.join(consumer, "xmake.lua"), table.concat({
        string.format("add_repositories(\"revenant .\", {rootdir = %q})", repository),
        string.format("includes(%q)", shared.folder()),
        ""}, "\n"))
    os.iorunv(os.programfile(), {"f", "-P", consumer, "-y"}, {curdir = consumer, envs = envs})

    -- Whether a program succeeded, and everything it printed. The two streams share one handle: opened twice, each
    -- writes over the other.
    local function captured(program, arguments, curdir)
        local log = path.join(folder, "captured.log")
        local handle = io.open(log, "wb")
        local status = os.execv(program, arguments,
                                {try = true, curdir = curdir, envs = envs, stdout = handle, stderr = handle})
        handle:close()
        return status == 0, io.readfile(log)
    end

    -- Whether `xmake bazel-toolchain` wrote the folder, and what it said.
    function made.task(directory, application)
        return captured(os.programfile(), {"bazel-toolchain", "-P", consumer, directory, application}, consumer)
    end

    local started
    local function command(arguments)
        started = toolchain.startup_options(made.workspace .. ".out")
        table.insert(started, "--bazelrc=" .. path.join(made.out, "revenant.bazelrc"))
        return table.join(started, arguments)
    end

    -- Bazel's output, or an error when it fails.
    function made.run(arguments)
        return os.iorunv(bazel, command(arguments), {curdir = made.workspace, envs = envs})
    end

    -- Whether Bazel succeeded, and everything it printed.
    function made.attempt(arguments)
        return captured(bazel, command(arguments), made.workspace)
    end

    local function shutdown()
        if started then
            os.iorunv(bazel, table.join(started, {"shutdown"}), {curdir = made.workspace, envs = envs})
        end
    end

    -- Runs the suite's checks. The folder goes with a run which finished, and stays after an error.
    function made.run_checks(check)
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
    end

    return made
end
