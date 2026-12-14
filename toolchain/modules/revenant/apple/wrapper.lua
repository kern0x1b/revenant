local timing = import("timing", {rootdir = os.scriptdir(), anonymous = true})
local data = import("data", {rootdir = path.join(os.scriptdir(), ".."), anonymous = true})

local function built_library(project, name)
    local found = {}
    for _, extension in ipairs({"dylib", "a"}) do
        table.join2(found, os.files(path.join(project, "build", "**", "lib" .. name .. "." .. extension)))
    end
    if #found ~= 1 then
        raise("target(%s) builds %d library files named lib%s, and the wrapper installs exactly one", name, #found, name)
    end
    return found[1]
end

function copy_own_libraries(project, libdir, targets)
    for _, name in ipairs(targets) do
        os.mkdir(libdir)
        os.vcp(built_library(project, name), libdir)
    end
end

-- Reaches the checkout through a link of one name inside the build folder, so
-- that a compile names its sources the same way from every checkout and ccache
-- answers it for all of them
function reach(project, root, folders)
    local link = path.join(project, "revenant")
    if os.islink(link) then
        os.rm(link)
    end
    os.ln(root, link)
    local reached = {}
    for _, folder in ipairs(folders) do
        local inside = path.relative(folder, root)
        table.insert(reached, (inside == ".." or inside:startswith(".." .. path.sep())) and folder or path.join(link, inside))
    end
    return link, reached
end

function preamble(package, opt)
    opt = opt or {}
    local toolchain = assert(package:toolchains(), package:name() .. " is built with the apple-ios toolchain")[1]
    local folder = opt.toolchain or data.toolchain()
    local lines = {}
    for _, repo in ipairs(import("core.package.repository").repositories()) do
        if os.isdir(repo:url()) then
            table.insert(lines, "add_repositories(\"" .. repo:name() .. " " .. repo:directory() .. "\")")
        end
    end
    table.insert(lines, "includes(\"" .. folder .. "\")")
    table.insert(lines, "set_config(\"apple_minimum\", \"" .. toolchain:config("deployment") .. "\")")
    local sdk = package:config("apple_sdk")
    if sdk then
        table.insert(lines, "set_config(\"apple_sdk\", \"" .. sdk .. "\")")
    end
    table.join2(lines, opt.lines or {})
    table.insert(lines, "includes(\"" .. path.join(folder, "includes", "apple-ios") .. "\")")
    return lines
end

function install(package, opt)
    local toolchain = assert(package:toolchains(), package:name() .. " is built with the apple-ios toolchain")[1]
    toolchain:load()
    local recipes = import("revenant.package_recipes", {anonymous = true})
    local project = path.join(recipes.build_folder(package), package:name())
    os.mkdir(project)
    if not package:config("apple_sdk") then
        raise("%s names no iPhoneOS SDK: the apple-ios include gives every wrapper its SDK through add_requireconfs", package:name())
    end
    local root, includes = reach(project, opt.root, opt.includes)
    local lines = preamble(package, {toolchain = path.join(root, "toolchain")})
    for _, folder in ipairs(includes) do
        table.insert(lines, "includes(\"" .. folder .. "\")")
    end
    table.join2(lines, opt.lines or {})
    table.join2(lines, {"set_defaultplat(\"iphoneos\")", "set_defaultarchs(\"iphoneos|" .. package:arch() .. "\")", ""})
    io.writefile(path.join(project, "xmake.lua"), table.concat(lines, "\n"))
    local label = package:name() .. " (" .. #opt.targets .. " targets)"
    timing.run("wrapper " .. label .. ": configure", function ()
        os.vrunv(os.programfile(), {"f", "-P", project, "-p", "iphoneos", "-a", package:arch(), "-m", "release", "-y"}, {curdir = project})
    end)
    timing.run("wrapper " .. label .. ": build", function ()
        os.vrunv(os.programfile(), table.join({"build", "-P", project, "-y"}, opt.targets), {curdir = project, envs = {REVENANT_RELEASE = "1"}})
    end)
    timing.run("wrapper " .. label .. ": install", function ()
        os.vrunv(os.programfile(), table.join({"install", "-P", project, "-y", "--libraries=n", "-o", package:installdir()}, opt.targets), {curdir = project})
    end)
    copy_own_libraries(project, package:installdir("lib"), opt.targets)
    local own = os.files(path.join(package:installdir("lib"), "**.dylib"))
    if #own > 0 then
        local deps = {}
        for _, dep in ipairs(package:orderdeps()) do
            if not dep:is_binary() and not dep:is_toolchain() then
                table.join2(deps, os.files(path.join(dep:installdir(), "**.dylib")))
            end
        end
        import("library_versions", {rootdir = os.scriptdir(), anonymous = true}).check(table.join(own, deps))
    end
    if opt.modules then
        package:setenv("REVENANT_SWIFT_MODULES", path.join(package:installdir("lib"), "swift", "iphoneos"))
    end
    os.vcp(import("revenant.data", {anonymous = true}).licence(), package:installdir("licenses"))
end
