import("fixtures")

local PROJECT = [[
add_rules("mode.release")
target("dep")
    set_kind("shared")
    add_files("dep.c")
target("own")
    set_kind("shared")
    add_files("own.c")
    add_deps("dep")
target("ownstatic")
    set_kind("static")
    add_files("static.c")
]]

local function xmake(folder, argv)
    os.vrunv(os.programfile(), argv, {curdir = folder})
end

local function listing(installdir)
    local listed = {}
    for _, file in ipairs(os.files(path.join(installdir, "lib", "*"))) do
        table.insert(listed, path.filename(file))
    end
    table.sort(listed)
    return table.concat(listed, " ")
end

function failures(opt)
    local wrapper = import("apple.wrapper", {rootdir = opt.modules, anonymous = true})
    local found = {}
    local folder = fixtures.scratch()
    local project = path.join(folder, "project")
    os.mkdir(project)
    io.writefile(path.join(project, "xmake.lua"), PROJECT)
    io.writefile(path.join(project, "dep.c"), "int dep(void) { return 1; }\n")
    io.writefile(path.join(project, "own.c"), "int dep(void);\nint own(void) { return dep(); }\n")
    io.writefile(path.join(project, "static.c"), "int ownstatic(void) { return 2; }\n")
    xmake(project, {"f", "-P", project, "-m", "release", "-y"})
    xmake(project, {"build", "-P", project, "-y"})

    local control = path.join(folder, "control")
    xmake(project, table.join({"install", "-P", project, "-y", "-o", control}, {"own", "ownstatic"}))
    if not listing(control):find("libdep.dylib", 1, true) then
        table.insert(found, "xmake install copies the dylibs its targets depend on: the control install must hold libdep.dylib, got " .. listing(control))
    end

    local native = path.join(folder, "native")
    xmake(project, table.join({"install", "-P", project, "-y", "--libraries=n", "-o", native}, {"own", "ownstatic"}))
    if listing(native) ~= "" then
        table.insert(found, "an install with --libraries=n copies no library, and the wrapper copies its own: got " .. listing(native))
    end

    wrapper.copy_own_libraries(project, path.join(native, "lib"), {"own", "ownstatic"})
    if listing(native) ~= "libown.dylib libownstatic.a" then
        table.insert(found, "a wrapper installs its own shared and static libraries and no dependency: got " .. listing(native))
    end

    local refused = fixtures.refusal(function ()
        wrapper.copy_own_libraries(project, path.join(folder, "absent"), {"absent"})
    end) or ""
    if not refused:find("absent", 1, true) then
        table.insert(found, "a target that builds no library must be refused, naming it: " .. refused)
    end

    local checkout = path.join(folder, "checkout")
    local kept = path.join(checkout, "frameworks", "kept.c")
    io.writefile(kept, "int kept;\n")
    local build = path.join(folder, "build")
    os.mkdir(build)
    local outside = path.join(folder, "extra")
    wrapper.reach(build, path.join(folder, "project"), {})
    local link, includes = wrapper.reach(build, checkout, {path.join(checkout, "frameworks"), outside})
    if link ~= path.join(build, "revenant") or includes[1] ~= path.join(link, "frameworks") or includes[2] ~= outside
       or not os.isfile(path.join(includes[1], "kept.c")) then
        table.insert(found, "a wrapper names the folders of the checkout through its link, whatever the build folder linked before, and leaves other folders alone: " .. table.concat(includes, " "))
    end
    os.rm(build)
    if not os.isfile(kept) then
        table.insert(found, "removing a build folder removes the link to the checkout and nothing behind it")
    end

    local cache = os.getenv("REVENANT_CACHE")
    local ceiling = os.getenv("GIT_CEILING_DIRECTORIES") or ""
    if cache and not (":" .. ceiling .. ":"):find(":" .. cache .. ":", 1, true) then
        table.insert(found, "the wrapper must put its cache in GIT_CEILING_DIRECTORIES, so git apply inside the cache does not find the checkout: got " .. ceiling)
    end

    local data = import("data", {rootdir = opt.modules, anonymous = true})
    local toolchain_dir = path.join(folder, "toolchain")
    local fake_toolchain = {config = function (_, key) return key == "deployment" and "6.0" or nil end}
    local function package_with(sdk)
        return {name = function () return "fixture" end, toolchains = function () return {fake_toolchain} end,
                config = function (_, key) return key == "apple_sdk" and sdk or nil end}
    end
    local composed = wrapper.preamble(package_with("26.2"), {toolchain = toolchain_dir, lines = {"set_config(\"apple_compat_only\", true)"}})
    local ordered = {"includes(\"" .. toolchain_dir .. "\")", "set_config(\"apple_minimum\", \"6.0\")", "set_config(\"apple_sdk\", \"26.2\")",
                     "set_config(\"apple_compat_only\", true)", "includes(\"" .. path.join(toolchain_dir, "includes", "apple-ios") .. "\")"}
    local tail = {}
    for index = #composed - #ordered + 1, #composed do
        table.insert(tail, composed[index])
    end
    if table.concat(tail, "\n") ~= table.concat(ordered, "\n") then
        table.insert(found, "the preamble names the toolchain, its minimum and SDK, then the lines of the caller, then the apple-ios include: " .. table.concat(composed, " | "))
    end
    local named = false
    for _, line in ipairs(composed) do
        named = named or line:startswith("add_repositories(\"revenant ")
    end
    if not named then
        table.insert(found, "the preamble adds the repositories of the project, the revenant one among them: " .. table.concat(composed, " | "))
    end
    for _, line in ipairs(wrapper.preamble(package_with(nil), {toolchain = toolchain_dir})) do
        if line:startswith("set_config(\"apple_sdk\"") then
            table.insert(found, "a package with no apple_sdk config leaves the SDK to the apple-ios include: " .. line)
        end
    end
    local default = table.concat(wrapper.preamble(package_with(nil)), "\n")
    if not default:find("includes(\"" .. data.toolchain() .. "\")", 1, true) then
        table.insert(found, "by default the preamble includes the toolchain it is loaded from: " .. default)
    end
    os.tryrm(folder)
    return found
end
