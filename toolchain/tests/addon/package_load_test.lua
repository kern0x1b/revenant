import("fixtures")

local function fixture_package(architecture, minimum)
    local toolchain = {config = function (_, key) return key == "minimum" and minimum or nil end}
    return {
        name = function () return "fixture" end,
        arch = function () return architecture end,
        toolchains = function () return {toolchain} end
    }
end

local function loads_toolchain_in_on_load(recipe)
    local inside = false
    for line in (io.readfile(recipe) or ""):gmatch("[^\n]+") do
        if line:find("^    on_load%(") then
            inside = true
        elseif line:find("^    end%)") then
            inside = false
        elseif inside and line:find("toolchain:load()", 1, true) then
            return true
        end
    end
    return false
end

function failures(opt)
    local found = {}
    local root = path.directory(opt.toolchain)

    local architectures = import("apple.architectures", {rootdir = opt.modules, anonymous = true})
    if architectures.package_deployment(fixture_package("armv7", "6.0")) ~= "6.0" then
        table.insert(found, "a package's deployment on armv7 is apple_minimum when the toolchain names one the device runs, read without loading the toolchain")
    end

    local located = import("apple.located", {rootdir = opt.modules, anonymous = true})
    local folder = fixtures.scratch()
    local missing = path.join(folder, "missing")
    local present = path.join(folder, "present")
    os.mkdir(path.join(present, "bin"))
    io.writefile(path.join(present, "bin", "ld"), "")
    local toolchain = {config = function (_, name) return name == "ld64" and "956.6" or nil end}
    local absent_package = {installdir = function () return missing end}
    local present_package = {installdir = function () return present end}
    local _, absent = located.check_tools(toolchain, {ld64 = absent_package})
    if absent.ld64 ~= "956.6" then
        table.insert(found, "a tool package whose install folder has no tool binary is absent, not found")
    end
    local tools = located.check_tools(toolchain, {ld64 = present_package})
    if tools.ld64 ~= path.join(present, "bin", "ld") then
        table.insert(found, "a tool package whose install folder has its tool binary is found at that binary")
    end
    local raised = false
    try {
        function () located.load_tools(toolchain, {ld64 = absent_package}) end,
        catch {
            function () raised = true end
        }
    }
    if not raised then
        table.insert(found, "loading the tools of an absent tool package raises, so a build with a stale cache says which tool to install")
    end
    os.tryrm(folder)

    for _, recipe in ipairs(os.files(path.join(root, "packages", "*", "*", "xmake.lua"))) do
        if loads_toolchain_in_on_load(recipe) then
            table.insert(found, path.relative(recipe, root) .. " calls toolchain:load() in on_load, which needs the installed tools before any package is installed; read the toolchain values with the architectures module instead")
        end
    end
    return found
end
