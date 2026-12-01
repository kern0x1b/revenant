-- A project that requires one backport package and nothing else, so that a package
-- which does not install fails its own check and not the configure of the others.
-- The deployment target is the iOS version the check tries; the first try is iOS 6.0.
local PROJECT = [[
set_project("backports-install")
set_version("0.0.1")
local root = os.getenv("REVENANT_REPO")
add_repositories("revenant " .. root)
add_addons("revenant", {sourcedir = path.join(root, "toolchain")})
set_config("apple_minimum", "%s")
includes("@addon/revenant/apple-ios")
set_allowedplats("iphoneos")
set_allowedarchs("iphoneos|armv7")
set_defaultplat("iphoneos")
set_defaultarchs("iphoneos|armv7")
add_requires("revenant@%s", {alias = "%s"})
target("probe")
    set_kind("phony")
    add_packages("%s")
    on_config(function (target)
        io.writefile(os.getenv("BACKPORTS_INSTALL_PROBE"), target:pkg("%s"):installdir())
    end)
]]

-- A package that is not yet backported below some iOS version refuses an older target, and its
-- refusal says so: "<package> is not yet backported to iOS below <N>, ...", with the open gaps in
-- frameworks/Backports/README.md. The refusal names N, the lowest iOS the package installs for. The
-- SceneKit part that is missing is tracked in #127.
local README = "frameworks/Backports/README.md"

local function configure(opt, folder, version)
    local project = path.join(folder, "project")
    os.mkdir(project)
    io.writefile(path.join(project, "xmake.lua"), PROJECT:format(version, opt.package, opt.package, opt.package, opt.package))
    local probe = path.join(folder, "installdir.txt")
    local log = path.join(folder, "configure.log")
    local code = os.execv(opt.xmake, {"f", "-P", project, "-y", "-c", "-p", "iphoneos", "-a", "armv7"},
                          {curdir = project, stdin = os.nuldev(), stdout = log, stderr = log, try = true,
                           envs = {REVENANT_REPO = opt.root, BACKPORTS_INSTALL_PROBE = probe}})
    return code, log, probe
end

local function library_failure(opt, probe)
    local lib = path.join(io.readfile(probe):trim(), "lib")
    if not os.isdir(lib) or #os.files(path.join(lib, "*")) == 0 then
        return opt.package .. " installed no library under " .. lib
    end
end

function failures(opt)
    local found = {}
    local folder = opt.scratch
    local code, log, probe = configure(opt, path.join(folder, "ios6.0"), "6.0")
    if code == 0 and os.isfile(probe) then
        local failure = library_failure(opt, probe)
        if failure then
            table.insert(found, failure)
        end
        return found
    end
    local text = (io.readfile(log) or ""):gsub("\27%[[%d;]*m", "")
    local minimum = text:match(opt.package .. " is not yet backported to iOS below (%d+), ")
    if not minimum or not text:find(README, 1, true) then
        table.insert(found, "xmake could not install " .. opt.package .. " on its own for iphoneos armv7, see " .. log)
        return found
    end
    code, log, probe = configure(opt, path.join(folder, "ios" .. minimum), minimum .. ".0")
    if code ~= 0 or not os.isfile(probe) then
        table.insert(found, opt.package .. " does not install for the lowest iOS its refusal names, iOS " .. minimum .. ", see " .. log)
        return found
    end
    local failure = library_failure(opt, probe)
    if failure then
        table.insert(found, failure)
    end
    return found
end
