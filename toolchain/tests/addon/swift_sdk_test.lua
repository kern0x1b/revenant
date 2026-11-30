import("fixtures")

local COMPILER = "6.4"

local CONSUMER = [[
add_repositories("revenant %s")
add_addons("revenant", {sourcedir = "%s"})
]]

local function host_toolchain()
    local candidates = os.dirs(path.join(os.getenv("XMAKE_GLOBALDIR"), ".xmake", "packages", "s", "swift-bootstrap", COMPILER .. ".0", "*"))
    for _, installed in ipairs({path.join(os.getenv("HOME"), "Library"), "/Library"}) do
        table.insert(candidates, path.join(installed, "Developer", "Toolchains", "swift-" .. COMPILER .. "-RELEASE.xctoolchain", "usr"))
    end
    for _, usr in ipairs(candidates) do
        if os.isfile(path.join(usr, "bin", "swift-build")) and os.isfile(path.join(usr, "bin", "swift-package")) then
            return path.join(usr, "bin")
        end
    end
end

function failures(opt)
    local host = host_toolchain()
    if not host then
        print("swift_sdk_test: skipped, this machine has no swift.org " .. COMPILER .. " toolchain (revenant@swift-bootstrap " .. COMPILER .. ".0)")
        return {}
    end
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

    local package = path.join(folder, "fixture")
    os.cp(path.join(root, "toolchain", "tests", "data", "swift_sdk"), package)
    fixtures.run(package, path.join(host, "swift-build"), {"--build-system", "native", "--disable-sandbox",
                                                          "--swift-sdks-path", sdks, "--swift-sdk", "revenant-ios"})

    local found = {}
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
