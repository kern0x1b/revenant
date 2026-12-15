local BUNDLE = "dev.revenant.snapshot.screens"
local DEVICE_TYPE = "com.apple.CoreSimulator.SimDeviceType.iPhone-SE-3rd-generation"
local RUNTIME = "com.apple.CoreSimulator.SimRuntime.iOS-27-2"
local SCREENS = {"buttonStyle", "primitiveButtonStyle", "toggleStyle", "textFieldStyle", "labelStyle",
                 "progressViewStyle", "toolbar", "listRow", "image", "scrollView"}

local json = import("core.base.json")

local function simctl(args, options)
    return os.iorunv("xcrun", table.join({"simctl"}, args), options)
end

local function wait_until(predicate, seconds, message)
    for _ = 1, seconds do
        if predicate() then
            return
        end
        os.sleep(1000)
    end
    raise(message)
end

function main(out)
    local here = os.scriptdir()
    local tests = path.directory(here)
    local app = path.join(out, "SnapshotApp.app")
    os.rm(out)
    os.mkdir(app)
    local sdk = os.iorunv("xcrun", {"--sdk", "iphonesimulator", "--show-sdk-path"}):trim()
    os.vrunv("xcrun", {"--sdk", "iphonesimulator", "swiftc", "-parse-as-library", "-target", "arm64-apple-ios27.2-simulator",
                       "-sdk", sdk, "-O", path.join(here, "App.swift"), path.join(here, "Screens.swift"),
                       path.join(tests, "styling.swift"), "-o", path.join(app, "SnapshotApp")})
    os.cp(path.join(here, "Info.plist"), app)
    os.vrunv("xcrun", {"actool", path.join(here, "Assets.xcassets"), "--compile", app, "--platform", "iphonesimulator",
                       "--minimum-deployment-target", "27.2", "--target-device", "iphone",
                       "--output-partial-info-plist", path.join(out, "partial.plist")})
    os.vrunv("codesign", {"-s", "-", "--force", app})

    local udid = simctl({"create", "revenant-screens", DEVICE_TYPE, RUNTIME}):trim()
    local ok, failure = true, nil
    try { function ()
        simctl({"boot", udid})
        simctl({"install", udid, app})
        local function running()
            return simctl({"spawn", udid, "launchctl", "list"}):find("UIKitApplication:" .. BUNDLE, 1, true) ~= nil
        end
        local manifest = {}
        for _, name in ipairs(SCREENS) do
            simctl({"launch", "--terminate-running-process", udid, BUNDLE}, {envs = {SIMCTL_CHILD_SCREEN = name}})
            wait_until(running, 300, "the snapshot app did not start for " .. name)
            os.sleep(4000)
            local container = simctl({"get_app_container", udid, BUNDLE, "data"}):trim()
            local frame = json.decode(io.readfile(path.join(container, "Documents", name .. "-frame.json")))
            local crop = {x = math.floor(frame.x * frame.scale + 0.5), y = math.floor(frame.y * frame.scale + 0.5),
                          width = math.floor(frame.width * frame.scale + 0.5), height = math.floor(frame.height * frame.scale + 0.5)}
            local full = path.join(out, name .. "-full.png")
            simctl({"io", udid, "screenshot", full})
            local cropped = path.join(out, name .. ".png")
            os.vrunv("sips", {"-c", tostring(crop.height), tostring(crop.width), "--cropOffset", tostring(crop.y), tostring(crop.x), full, "--out", cropped})
            table.insert(manifest, string.format("%-22s %dx%d px at scale %g, container %gx%g pt at x=%g y=%g, %s",
                name, crop.width, crop.height, frame.scale, frame.width, frame.height, frame.x, frame.y, RUNTIME))
        end
        io.writefile(path.join(out, "manifest.txt"), table.concat(manifest, "\n") .. "\n")
        print(table.concat(manifest, "\n"))
    end, catch { function (errors)
        ok, failure = false, errors
    end } }
    simctl({"shutdown", udid}, {try = true})
    simctl({"delete", udid}, {try = true})
    if not ok then
        raise(failure)
    end
end
