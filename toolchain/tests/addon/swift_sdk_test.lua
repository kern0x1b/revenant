import("core.base.json")
import("fixtures")
local layout = import("@addon.revenant.apple.device_layout", {anonymous = true})

-- The alias of backports differs from the one in the bundle's own project: the bundle finds the package by its name.
local CONSUMER = [[
add_repositories("revenant %s")
add_addons("revenant", {sourcedir = "%s"})
set_config("apple_minimum", "6.0")
includes("@addon/revenant/apple-ios")
add_requires("revenant@backports", {alias = "foundation"})
set_defaultplat("iphoneos")
set_defaultarchs("iphoneos|armv7")
]]

local ANSWERS = "5\nREVENANT"

-- The package imports Foundation and no other overlay, and the debug build adds SwiftOnoneSupport.
local RUNTIME = "libswiftCore libswiftFoundation libswiftSwiftOnoneSupport"

local function toolset_failures(file, root, project)
    local found = {}
    local stubs = path.join(project, "build", "generated", "flat-stubs")
    local toolset = json.loadfile(file)
    for _, tool in ipairs({"swiftCompiler", "cCompiler", "cxxCompiler"}) do
        local targets = 0
        for _, flag in ipairs(toolset[tool].extraCLIOptions) do
            if flag == "-target" then
                targets = targets + 1
            end
            if not flag:startswith(stubs .. "/") and (flag:find(root, 1, true) or flag:find(project, 1, true)) then
                table.insert(found, tool .. " must name no folder of the checkout or of the project but the framework stubs: " .. flag)
            end
        end
        if targets ~= 1 then
            table.insert(found, tool .. " must have one -target, not " .. targets)
        end
    end
    local last_backport, first_runtime, first_framework
    for index, flag in ipairs(toolset.swiftCompiler.extraCLIOptions) do
        if flag:match("^%-l.+Backports$") then
            last_backport = index
        elseif flag:startswith("-llinkonly_") and not first_runtime then
            first_runtime = index
        elseif (flag == "-framework" or flag == "-weak_framework") and not first_framework then
            first_framework = index
        end
    end
    if not last_backport or not first_runtime or last_backport > first_runtime then
        table.insert(found, "swiftCompiler must name the Backports ahead of the runtime, but the last of them is flag "
                            .. tostring(last_backport) .. " and the first of the runtime is flag " .. tostring(first_runtime))
    end
    if last_backport and first_framework and last_backport > first_framework then
        table.insert(found, "swiftCompiler must name the Backports ahead of every framework, but the last of them is flag "
                            .. last_backport .. " and the first framework is flag " .. first_framework)
    end
    local linked = table.concat(toolset.swiftCompiler.extraCLIOptions, " ")
    if not linked:find("-Xlinker -rpath -Xlinker @loader_path/", 1, true) then
        table.insert(found, "swiftCompiler must give the rpath @loader_path/, which the dyld of iOS 6 expands to the folder"
                            .. " of the product: " .. linked)
    end
    return found
end

local function libcxx_folder(toolset)
    for _, flag in ipairs(json.loadfile(toolset).swiftCompiler.extraCLIOptions) do
        local folder = flag:match("^%-L(.+)$")
        if folder and folder:find("/libcxx/", 1, true) then
            return folder
        end
    end
    raise("%s links no folder of the libcxx package", toolset)
end

local function package_beside(folder, product, resources, libcxx, destination)
    os.mkdir(destination)
    os.cp(product, path.join(destination, "app"))
    local queue, copied, missing = {product}, {}, {}
    local index = 1
    while queue[index] do
        for name in fixtures.run(folder, "xcrun", {"otool", "-L", queue[index]}):gmatch("\n%s+@rpath/(%S+)") do
            if not copied[name] then
                copied[name] = true
                local source = path.join(name:startswith("libswift") and resources or libcxx, name)
                if os.isfile(source) then
                    os.cp(source, path.join(destination, name))
                    table.insert(queue, source)
                else
                    table.insert(missing, "the product needs " .. name .. ", and there is no " .. source)
                end
            end
        end
        index = index + 1
    end
    return missing
end

local function absent_libraries(device, settings, folder, product)
    local absent = {}
    for line in fixtures.run(folder, "xcrun", {"otool", "-L", product}):gmatch("[^\n]+") do
        local library, package = line:match("^%s+(" .. layout.pattern_of(layout.lib_root()) .. "/([^/]+)/%S+)")
        if library and not line:find(", weak)", 1, true)
            and device.run(settings, "test -f " .. library .. " && echo present || echo absent", {capture = true}):trim() ~= "present" then
            table.insert(absent, "the phone lacks " .. library .. ", which the product links: install the package " .. package .. " on it")
        end
    end
    return absent
end

local function device_failures(modules, root, folder, packaged)
    local device = import("device", {rootdir = modules, anonymous = true})
    local settings, claimed
    local refused = fixtures.refusal(function ()
        settings = device.bind(root)
        claimed = device.held(settings)
    end)
    if not claimed then
        return {"the product runs on a phone that REVENANT_DEVICE_HOLDER holds: claim one with ./xmakew device -P . claim"
                .. (refused and (": " .. refused) or "")}
    end
    local absent = absent_libraries(device, settings, folder, path.join(packaged, "app"))
    if #absent > 0 then
        return absent
    end
    local output = device.with_scratch(settings, "swift_sdk", function (scratch)
        for _, file in ipairs(os.files(path.join(packaged, "*"))) do
            device.copy(settings, file, scratch .. "/" .. path.filename(file))
        end
        return device.run(settings, scratch .. "/app", {capture = true})
    end)
    print("swift_sdk_test: the device printed " .. output:trim())
    if output:trim() ~= ANSWERS then
        return {"the product must print " .. ANSWERS .. " on the device, not " .. output}
    end
    return {}
end

function failures(opt)
    local host = path.join(opt.swift_bootstrap, "bin")
    local folder = fixtures.scratch()
    local root = path.absolute(path.join(opt.modules, "..", ".."))

    local consumer = path.join(folder, "consumer")
    os.mkdir(consumer)
    io.writefile(path.join(consumer, "xmake.lua"), string.format(CONSUMER, root, path.join(root, "toolchain")))
    local out = path.join(folder, "out")
    os.vrunv(os.programfile(), {"f", "-P", consumer, "-y"}, {curdir = consumer})
    os.vrunv(os.programfile(), {"swift-sdk", "-P", consumer, out}, {curdir = consumer})

    local sdks = path.join(folder, "sdks")
    os.mkdir(sdks)
    local swift_sdk = path.join(folder, "swift-sdk")
    os.ln(path.join(host, "swift-package"), swift_sdk)
    fixtures.run(folder, swift_sdk, {"install", path.join(out, "revenant-ios.artifactbundle"), "--swift-sdks-path", sdks})
    os.rm(path.join(out, "revenant-ios.artifactbundle"))

    local package = path.join(folder, "fixture")
    os.cp(path.join(root, "toolchain", "tests", "data", "swift_sdk"), package)
    fixtures.run(package, path.join(host, "swift-build"), {"--build-system", "native", "--disable-sandbox",
                                                          "--swift-sdks-path", sdks, "--swift-sdk", "revenant-ios"})

    local installed = path.join(sdks, "revenant-ios.artifactbundle", "sdk")
    local toolset = path.join(installed, "toolset.json")
    local found = toolset_failures(toolset, root, path.join(out, "revenant-ios.project"))
    local product = path.join(package, ".build", "armv7-apple-ios", "debug", "app")
    if not os.isfile(product) then
        return {"swift build left no " .. product}
    end
    local architectures = fixtures.run(folder, "xcrun", {"lipo", "-archs", product}):trim()
    if architectures ~= "armv7" then
        table.insert(found, "the product must be armv7, not " .. architectures)
    end
    local build = fixtures.run(folder, "xcrun", {"vtool", "-show-build", product})
    local minimum = build:match("cmd LC_VERSION_MIN_IPHONEOS.-version (%S+)")
    if minimum ~= "6.0" then
        table.insert(found, "the product must run on iOS 6.0, but its load command says " .. build)
    end
    local commands = fixtures.run(folder, "xcrun", {"otool", "-l", product})
    if not commands:find("path @loader_path/ (", 1, true) then
        table.insert(found, "the product must carry the rpath @loader_path/, but its load commands say " .. commands)
    end
    local libraries = fixtures.run(folder, "xcrun", {"otool", "-L", product})
    if not libraries:find(layout.lib("org.revenant.backports") .. "/libFoundationBackports.dylib", 1, true) then
        table.insert(found, "the product must link libFoundationBackports of org.revenant.backports, but it names " .. libraries)
    end
    local named = {}
    for name in libraries:gmatch("\n%s+%S-/(libswift[^%s/]*)%.dylib") do
        table.insert(named, name)
    end
    table.sort(named)
    if table.concat(named, " ") ~= RUNTIME then
        table.insert(found, "the product must name " .. RUNTIME .. " of the Swift runtime and no more, but it names " .. libraries)
    end
    local packaged = path.join(folder, "packaged")
    local missing = package_beside(folder, product, path.join(installed, "resources", "iphoneos"), libcxx_folder(toolset), packaged)
    table.join2(found, missing)
    if #missing == 0 then
        table.join2(found, device_failures(opt.modules, root, folder, packaged))
    end
    return found
end
