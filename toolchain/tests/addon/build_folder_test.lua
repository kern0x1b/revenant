-- Two checkouts with different sources of the same target, and the second checkout's file older than the first build's
-- object: each checkout must build its own result. With one folder shared by both, the second build says "build ok"
-- without compiling and prints the first result, which is the failure this test keeps out. A build folder is per
-- checkout (cache.build_root), and a build folder whose checkout is gone is found (cache.stale_builds).

local function with_env(name, value, action)
    local saved = os.getenv(name)
    os.setenv(name, value)
    local result
    local message
    try {
        function ()
            result = action()
        end,
        catch {
            function (errors)
                message = tostring(errors)
            end
        }
    }
    os.setenv(name, saved or "")
    if message then
        raise(message)
    end
    return result
end

local function project(folder, word)
    os.mkdir(folder)
    io.writefile(path.join(folder, "xmake.lua"), table.concat({
        'set_project("probe")',
        'set_config("builddir", os.getenv("PROBE_BUILDDIR"))',
        'target("probe")',
        '    set_kind("binary")',
        '    add_files("main.c")',
        '',
    }, "\n"))
    io.writefile(path.join(folder, "main.c"), string.format('#include <stdio.h>\nint main(void) { puts("%s"); return 0; }\n', word))
end

-- xmake keeps a build folder relative to the project and reads it relative to the working folder, so the run starts
-- in the checkout's own folder, as ./xmakew does from a checkout's root.
local function build(folder, builddir)
    local envs = {PROBE_BUILDDIR = builddir}
    os.vexecv(os.programfile(), {"f", "-P", folder, "-y"}, {envs = envs, curdir = folder})
    os.vexecv(os.programfile(), {"build", "-P", folder, "-y"}, {envs = envs, curdir = folder})
    local found = os.files(path.join(builddir, "**", "probe"))
    assert(#found == 1, "the build of " .. folder .. " left " .. #found .. " probe binaries in " .. builddir)
    return os.iorunv(found[1]):trim()
end

function failures(opt)
    local found = {}
    local cache = import("cache", {rootdir = opt.modules, anonymous = true})
    local base = path.join(os.projectdir(), ".cache", "scratch", "build-folder-test")
    os.tryrm(base)
    os.mkdir(base)
    local cache_root = path.join(base, "cache")

    with_env("REVENANT_CACHE", cache_root, function ()
        local first = path.join(base, "first")
        local second = path.join(base, "second")
        project(first, "first checkout")
        project(second, "second checkout")

        local first_build = cache.build_root(first)
        local second_build = cache.build_root(second)
        if first_build == second_build then
            table.insert(found, "two checkouts share one build folder: " .. first_build)
        end
        if cache.build_root(first) ~= first_build then
            table.insert(found, "the build folder of a checkout is not stable: " .. first_build)
        end

        -- The second checkout's source is older than the object the first build left.
        os.vrunv("touch", {"-t", "200001010000", path.join(second, "main.c")})

        local got_first = build(first, first_build)
        local got_second = build(second, second_build)
        if got_first ~= "first checkout" then
            table.insert(found, "the first checkout builds its own result: " .. got_first)
        end
        if got_second ~= "second checkout" then
            table.insert(found, "the second checkout, with an older source, builds its own result: " .. got_second)
        end

        -- A folder whose checkout is gone is found; a folder that names a living checkout is not.
        local gone = path.join(cache_root, "build", "gone-0000000000000000")
        os.mkdir(gone)
        io.writefile(path.join(gone, "CHECKOUT"), path.join(base, "removed-checkout") .. "\n")
        local living = path.join(cache_root, "build", "living-0000000000000000")
        os.mkdir(living)
        io.writefile(path.join(living, "CHECKOUT"), first .. "\n")
        local unowned = path.join(cache_root, "build", "unowned-0000000000000000")
        os.mkdir(unowned)

        -- Each living checkout claims its folder the way xmake.lua does; claiming is what keeps a folder from being stale.
        cache.claim_build(first)
        cache.claim_build(second)
        local listed = {}
        for _, stale in ipairs(cache.stale_builds()) do
            listed[stale.folder] = true
        end
        if not listed[gone] then
            table.insert(found, "a build folder whose checkout is gone is listed as stale")
        end
        if not listed[unowned] then
            table.insert(found, "a build folder that names no checkout is listed as stale")
        end
        if listed[living] then
            table.insert(found, "a build folder whose checkout exists is not listed as stale")
        end
        if listed[first_build] or listed[second_build] then
            table.insert(found, "the build folders of two living checkouts are not stale")
        end
    end)

    os.tryrm(base)
    return found
end
