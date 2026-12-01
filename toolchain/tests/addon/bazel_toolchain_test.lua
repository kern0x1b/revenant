import("fixtures")

-- The build must not need a selected Xcode, so every process of the suite is given the Command Line Tools.
local COMMAND_LINE_TOOLS = "/Library/Developer/CommandLineTools"
local XCODE = {"Xcode.app", "XcodeDefault", "xcrun", "xcode-select", "xcode-locator"}
local UNWANTED_IN_ACTIONS = table.join(XCODE, {"DEVELOPER_DIR", "SDKROOT", "MacOSX.sdk", "CommandLineTools/SDKs"})
-- apple_support's repositories that run Xcode's tools.
local XCODE_REPOSITORIES = {"local_config_xcode", "local_config_apple_cc"}

function failures(opt)
    local found = {}
    if not os.isdir(COMMAND_LINE_TOOLS) then
        return {COMMAND_LINE_TOOLS .. " is not there, and this suite builds with it as the developer directory; install it with xcode-select --install"}
    end
    local toolchain = import("bazel", {rootdir = opt.modules, anonymous = true})
    local macho = import("apple.macho", {rootdir = opt.modules, anonymous = true})
    local bazel = path.join(opt.bazel, "bin", "bazel")
    local repository = path.absolute(path.join(os.scriptdir(), "..", "..", ".."))
    local fixture = path.join(os.scriptdir(), "..", "data", "bazel_toolchain")
    local folder = fixtures.scratch()
    local workspace = path.join(folder, "workspace")
    local out = path.join(folder, "out")
    local envs = {DEVELOPER_DIR = COMMAND_LINE_TOOLS}

    local consumer = path.join(folder, "consumer")
    os.mkdir(consumer)
    io.writefile(path.join(consumer, "xmake.lua"), table.concat({
        string.format("add_repositories(\"revenant .\", {rootdir = %q})", repository),
        string.format("add_addons(\"revenant\", {sourcedir = %q})", path.join(repository, "toolchain")),
        ""}, "\n"))
    os.iorunv(os.programfile(), {"f", "-P", consumer, "-y"}, {curdir = consumer, envs = envs})

    local function task(directory, application)
        local log = path.join(folder, "task.log")
        local status = os.execv(os.programfile(), {"bazel-toolchain", "-P", consumer, directory, application},
                                {try = true, curdir = consumer, envs = envs, stdout = log, stderr = log})
        return status == 0, io.readfile(log)
    end

    local function refused(what, directory, application, message)
        local done, log = task(directory, application)
        if done or not log:find(message, 1, true) then
            table.insert(found, string.format("%s must be refused with \"%s\", and the task %s: %s", what, message,
                                              done and "succeeded" or "failed otherwise", log))
        end
        if os.isfile(path.join(directory, "revenant.bazelrc")) then
            table.insert(found, what .. " must leave no rc file")
        end
    end

    local function without(module)
        local application = path.join(folder, "without-" .. module)
        os.cp(fixture, application)
        local declared = path.join(application, "MODULE.bazel")
        local kept = {}
        for line in io.readfile(declared):gmatch("[^\n]*\n") do
            if not line:find("bazel_dep(name = \"" .. module .. "\"", 1, true) then
                table.insert(kept, line)
            end
        end
        io.writefile(declared, table.concat(kept))
        refused("a root module without " .. module, application .. ".toolchain", application,
                "does not name " .. module .. " as its own dependency")
    end

    local started
    local function run(arguments)
        started = toolchain.startup_options(workspace .. ".out")
        table.insert(started, "--bazelrc=" .. path.join(out, "revenant.bazelrc"))
        return os.iorunv(bazel, table.join(started, arguments), {curdir = workspace, envs = envs})
    end

    local function describe(file, expected, described)
        if #described == 0 then
            table.insert(found, string.format("%s holds no armv7 image", file))
        end
        for _, one in ipairs(described) do
            if one.minimum ~= expected then
                table.insert(found, string.format("%s %s must record LC_VERSION_MIN_IPHONEOS 6.0, and records %s",
                                                  file, one.member or "", macho.version_text(one.minimum)))
            end
        end
    end

    local function check()
        os.cp(fixture, workspace)
        refused("a folder inside the workspace", path.join(workspace, "out"), workspace, "is inside the application's workspace")
        refused("a folder inside .cache/sources", path.join(folder, ".cache", "sources", "out"), workspace,
                "is inside .cache/sources/")
        without("rules_cc")
        without("platforms")

        local done, log = task(out, workspace)
        if not done then
            table.insert(found, "the task must write the toolchain of the fixture workspace: " .. log)
            return
        end
        for _, file in ipairs(table.join(os.files(path.join(out, "repository", "*.bzl")), {path.join(out, "revenant.bazelrc")})) do
            local text = io.readfile(file)
            for _, word in ipairs(XCODE) do
                if text:find(word, 1, true) then
                    table.insert(found, string.format("%s must not name %s", path.relative(file, out), word))
                end
            end
        end

        -- A -Wincompatible-sysroot warning becomes an error of the build: the SDK lists the 32-bit architectures.
        run({"build", "//lib:all", "--config=revenant", "--copt=-Werror=incompatible-sysroot",
             "--objccopt=-Werror=incompatible-sysroot", "--linkopt=-Werror=incompatible-sysroot"})
        local actions = run({"aquery", "deps(//lib:all)", "--config=revenant"})
        if not actions:find("ObjcCompile", 1, true) or not actions:find("CppCompile", 1, true) then
            table.insert(found, "aquery must list the C and Objective-C compilations, or the check of their environment proves nothing")
        end
        for _, word in ipairs(UNWANTED_IN_ACTIONS) do
            if actions:find(word, 1, true) then
                table.insert(found, "no action of the build may name " .. word)
            end
        end

        local base = run({"info", "output_base", "--config=revenant"}):trim()
        local external = os.dirs(path.join(base, "external", "*"))
        local injected = false
        for _, one in ipairs(external) do
            local name = path.filename(one)
            injected = injected or name:endswith("+revenant_ios")
            for _, unwanted in ipairs(XCODE_REPOSITORIES) do
                if name:endswith("+" .. unwanted) then
                    table.insert(found, "the build must not load apple_support's repository " .. name)
                end
            end
        end
        if not injected then
            table.insert(found, "the output base " .. base .. " must hold the injected repository")
        end

        local six = macho.encoded_version("6.0")
        local binaries = path.join(workspace, "bazel-bin", "lib")
        for _, name in ipairs({"libcounter.a", "libgreeter.lo"}) do
            describe(name, six, macho.recorded_minimums(path.join(binaries, name), "armv7"))
        end
        local counter = macho.read(path.join(binaries, "libcounter.a"))
        if not counter:find("___emutls_get_address", 1, true) or counter:find("__thread_vars", 1, true) then
            table.insert(found, "the thread-local variable of libcounter.a must be emulated: a call of __emutls_get_address and no __thread_vars section")
        end
        local app = macho.read(path.join(binaries, "app"))
        local image = macho.images(app)[1]
        if image.architecture ~= "armv7" or image.minimum ~= six then
            table.insert(found, string.format("app must be an armv7 image for iOS 6.0, and is %s for %s",
                                              image.architecture, macho.version_text(image.minimum)))
        end
        if not app:find("Greeter", 1, true) then
            table.insert(found, "app must carry the Objective-C class of the alwayslink library")
        end

        -- fastbuild has the link drop the debug symbols, so -x, which takes the local ones, shows the strip at work.
        run({"build", "//lib:app.stripped", "--stripopt=-x", "--config=revenant"})
        local stripped = path.join(binaries, "app.stripped")
        describe("app.stripped", six, macho.recorded_minimums(stripped, "armv7"))
        local method = "-[Greeter greeting]"
        if not macho.read(path.join(binaries, "app")):find(method, 1, true) or macho.read(stripped):find(method, 1, true) then
            table.insert(found, "app must name the local symbol " .. method .. " and app.stripped, stripped with -x, must not")
        end
    end

    local function shutdown()
        if started then
            os.iorunv(bazel, table.join(started, {"shutdown"}), {curdir = workspace, envs = envs})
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
