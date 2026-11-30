import("core.base.json")
import("fixtures")

local CONSUMER = [[
add_repositories("revenant %s")
add_addons("revenant", {sourcedir = "%s"})
]]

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
            if flag ~= stubs and (flag:find(root, 1, true) or flag:find(project, 1, true)) then
                table.insert(found, tool .. " must name no folder of the checkout or of the project but the framework stubs: " .. flag)
            end
        end
        if targets ~= 1 then
            table.insert(found, tool .. " must have one -target, not " .. targets)
        end
    end
    return found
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

    local found = toolset_failures(path.join(sdks, "revenant-ios.artifactbundle", "sdk", "toolset.json"), root,
                                   path.join(out, "revenant-ios.project"))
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
    return found
end
