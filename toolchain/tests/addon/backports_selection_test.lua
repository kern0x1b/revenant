import("fixtures")

local root

-- a fake target of the dependency graph: its name, the targets it links, whether it is a shared
-- library, the platform it is built for, the packages it requires, and the folder its script is in
local function node(name, links, shared, platform, packages, directory)
    return {
        name = function () return name end,
        scriptdir = function () return directory or os.projectdir() end,
        is_shared = function () return shared ~= false end,
        is_plat = function (_, wanted) return (platform or "iphoneos") == wanted end,
        orderdeps = function () return links end,
        pkg = function (_, required)
            for _, package in ipairs(packages or {}) do
                if package == required then
                    return {installdir = function () return root end}
                end
            end
        end
    }
end

local function names(targets)
    local found = {}
    for _, target in ipairs(targets) do
        table.insert(found, target:name())
    end
    table.sort(found)
    return table.concat(found, ", ")
end

function failures(opt)
    local platform = import("apple.platform", {rootdir = opt.modules, anonymous = true})
    local found = {}
    local folder = fixtures.scratch()
    root = path.join(folder, "tessdata")
    os.mkdir(path.join(root, "share", "tessdata", "best"))
    os.mkdir(path.join(root, "licenses"))
    io.writefile(path.join(root, "licenses", "LICENSE"), "license")
    io.writefile(path.join(root, "share", "tessdata", "best", "eng.traineddata"), "eng")

    -- an application that links two libraries, which link two more of their own; WebKit and
    -- Vision are in the project, and nothing links them
    local core = node("CoreFoundationBackports", {})
    local system = node("SystemBackports", {})
    local foundation = node("FoundationBackports", {core, system})
    local graphics = node("GraphicsBackports", {core})
    local telegram = node("Telegram", {foundation, graphics}, false)
    local webkit = node("WebKitBackports", {})
    local vision = node("VisionBackports", {})

    local chosen = platform.selected_backports({telegram})
    local listed = names(chosen)
    if listed ~= "CoreFoundationBackports, FoundationBackports, GraphicsBackports, SystemBackports" then
        table.insert(found, "an application's package must carry the Backports libraries it links and the ones they link, transitively: " .. listed)
    end
    if #chosen ~= 4 then
        table.insert(found, "a library two of them link must be carried once: " .. listed)
    end

    -- the same application, with WebKit reached through a library it links
    local browser = node("BrowserBackports", {webkit})
    local safari = node("Safari", {browser, foundation}, false)
    local reached = names(platform.selected_backports({safari}))
    if reached ~= "BrowserBackports, CoreFoundationBackports, FoundationBackports, SystemBackports, WebKitBackports" then
        table.insert(found, "a Backports library reached through another one must be carried with it: " .. reached)
    end
    if not platform.links_webkit(platform.selected_backports({safari})) then
        table.insert(found, "an application that reaches WebKitBackports must depend on the webkit-engine package")
    end
    if platform.links_webkit(platform.selected_backports({telegram})) then
        table.insert(found, "an application that links no WebKit library must not depend on the webkit-engine package")
    end

    -- a static library, and a library of another platform, are not carried
    local static = node("StaticBackports", {}, false)
    local host = node("HostBackports", {}, true, "macosx")
    local other = names(platform.selected_backports({node("App", {static, host}, false)}))
    if other ~= "" then
        table.insert(found, "a static library and a library of another platform must not be carried: " .. other)
    end

    -- the Vision models are required only when a Vision library is carried
    local quiet = fixtures.refusal(function ()
        platform.vision_text_installed({foundation, graphics})
    end) or ""
    if quiet ~= "" then
        table.insert(found, "an application that links no Vision library must not require the text models: " .. quiet)
    end
    if platform.vision_text_installed({foundation, graphics}) ~= nil then
        table.insert(found, "an application that links no Vision library must carry no text models")
    end
    local missing = fixtures.refusal(function ()
        platform.vision_text_installed({vision})
    end) or ""
    if not missing:find("no tessdata package", 1, true) then
        table.insert(found, "a Vision library with no tessdata package must still be refused: " .. missing)
    end
    local carrying = platform.vision_text_installed({node("VisionBackports", {}, true, "iphoneos", {"tessdata"})})
    if not carrying or carrying.license ~= path.join(root, "licenses", "LICENSE") then
        table.insert(found, "a Vision library that requires tessdata must carry the text models it installs")
    end

    -- a checkout owns its Backports libraries; a project that borrows one from the checkout does not
    local inside = path.join(os.projectdir(), "frameworks", "Backports")
    local outside = path.join(path.directory(os.projectdir()), "elsewhere", "Backports")
    if not platform.checkout({node("OwnBackports", {}, true, "iphoneos", nil, inside)}) then
        table.insert(found, "Backports libraries in the checkout must make the project the checkout")
    end
    if platform.checkout({node("OwnBackports", {}, true, "iphoneos", nil, inside), node("BorrowedBackports", {}, true, "iphoneos", nil, outside)}) then
        table.insert(found, "a project with a Backports library outside the checkout must not be the checkout")
    end

    -- an application in another project writes its own package and a platform tweak's package is left out;
    -- the application's Backports package holds only the libraries the application links
    local packaging = import("packaging", {rootdir = opt.modules, anonymous = true})
    local project = os.projectdir()
    local appControl = path.join(project, "packaging", "app.control")
    local tweakControl = path.join(path.directory(project), "revenant", "tweak.control")
    local application = node("Application", {foundation, graphics}, false)
    local tweak = node("PlatformTweak", {webkit}, false)
    local grouped = {
        [appControl] = {targets = {application}},
        [tweakControl] = {targets = {tweak}},
    }
    local wanted, applications = packaging.selection(grouped, {}, false, project)
    if not wanted[appControl] or wanted[tweakControl] then
        table.insert(found, "a plain write in another project takes the packages under its own folder and no others")
    end
    if names(applications or {}) ~= "Application" then
        table.insert(found, "the Backports package of another project is selected from the packages written: " .. names(applications or {}))
    end
    local carried = names(platform.selected_backports(applications))
    if carried ~= "CoreFoundationBackports, FoundationBackports, GraphicsBackports, SystemBackports" then
        table.insert(found, "the application's Backports package must not carry a library only the platform tweak links: " .. carried)
    end

    -- a checkout writes every package and selects the Backports libraries from the whole project
    wanted, applications = packaging.selection(grouped, {}, true, project)
    if not wanted[appControl] or not wanted[tweakControl] or applications ~= nil then
        table.insert(found, "a checkout must write every package and select from the whole project")
    end

    -- a named target writes its own package, whatever folder it lies in
    wanted, applications = packaging.selection(grouped, {target = "PlatformTweak"}, false, project)
    if wanted[appControl] or not wanted[tweakControl] or names(applications) ~= "PlatformTweak" then
        table.insert(found, "a named target must write its own package and select from that package's targets")
    end

    -- a project with no package of its own writes nothing, and carries no Backports library
    wanted, applications = packaging.selection({[tweakControl] = grouped[tweakControl]}, {}, false, project)
    if wanted[tweakControl] or names(applications) ~= "" then
        table.insert(found, "a project with no package under its folder must write none and carry no Backports library")
    end

    os.tryrm(folder)
    return found
end
