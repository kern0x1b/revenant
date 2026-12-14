local vision_text = import("apple.vision_text", {rootdir = path.join(os.scriptdir(), "..", "modules", "revenant"), anonymous = true})

local layout = import("apple.device_layout", {rootdir = path.join(os.scriptdir(), "..", "modules", "revenant"), anonymous = true})
local BACKPORTS = "." .. layout.lib("org.revenant.backports") .. "/"
local LINKED = {"libUIKitBackports.dylib", "libCoreDataBackports.dylib"}
local CXX_PACKAGE = "org.revenant.libcxx-"
local FFMPEG = {"libavcodec.62.dylib", "libavutil.60.dylib"}
local FFMPEG_PACKAGE = "org.revenant.ffmpeg-hevc-"
local LICENSES = "./usr/share/doc/org.revenant.backports/licenses/"
local REQUIRED = {
    LICENSES .. "revenant/LICENSE",
    LICENSES .. "tessdata/LICENSE",
    LICENSES .. "ffmpeg-hevc/LICENSE.md",
}
local APPLICATION = {"." .. layout.applications() .. "/SwiftUIDemo.app/SwiftUIDemo", "." .. layout.applications() .. "/SwiftUIDemo.app/Info.plist",
                     "." .. layout.system_applications() .. "/SwiftUIDemo.app"}

local function single(dir, name)
    local found = os.files(path.join(dir, name .. "_*_iphoneos-arm.deb"))
    if #found ~= 1 then
        raise("%d packages named %s are in %s, and there must be one", #found, name, dir)
    end
    return found[1]
end

local function unpack(deb, scratch)
    local folder = path.join(scratch, path.basename(deb))
    os.mkdir(folder)
    os.execv("ar", {"x", deb}, {curdir = folder})
    os.execv("tar", {"-xzf", path.join(folder, "control.tar.gz"), "-C", folder})
    local control = io.readfile(path.join(folder, "control"))
    local listing = os.iorunv("tar", {"-tzf", path.join(folder, "data.tar.gz")})
    return control, listing
end

local function optional_field(control, name)
    return ("\n" .. control):match("\n" .. name .. ": ([^\n]*)")
end

local function field(control, name)
    local value = optional_field(control, name)
    if not value then
        raise("the control file names no %s", name)
    end
    return value
end

local function members(listing)
    local found = {}
    for entry in listing:gmatch("[^\n]+") do
        if not entry:endswith("/") then
            found[entry] = true
        end
    end
    return found
end

-- a licence is a file in a component's folder under the licences folder: licenses/<component>/<file>
local function licence(entry)
    return entry:startswith(LICENSES) and entry:sub(#LICENSES + 1):find("/", 1, true) ~= nil
end

local function models()
    local found = {}
    for _, destination in ipairs(vision_text.destinations()) do
        found["./" .. destination] = true
    end
    return found
end

function main(dir, demo, platform)
    dir = path.absolute(dir or "build")
    local scratch = path.join(dir, ".deb-check")
    os.tryrm(scratch)
    os.mkdir(scratch)

    local demo_control, demo_listing = unpack(single(dir, demo), scratch)
    local platform_control, platform_listing = unpack(single(dir, platform), scratch)

    local name = field(platform_control, "Package")
    if name ~= platform then
        raise("the %s package names itself %s", platform, name)
    end
    local wanted = string.format("%s (= %s)", platform, field(platform_control, "Version"))
    local depends = {}
    for _, dependency in ipairs(field(demo_control, "Depends"):split(",")) do
        depends[dependency:trim()] = true
    end
    if not depends[wanted] then
        raise("%s depends on %s, and not on %s", demo, field(demo_control, "Depends"), wanted)
    end

    local ffmpeg, cxx
    for _, dependency in ipairs((optional_field(platform_control, "Depends") or ""):split(",")) do
        dependency = dependency:trim()
        if dependency:startswith(FFMPEG_PACKAGE) then
            if ffmpeg then
                raise("%s depends on two FFmpeg packages, %s and %s", platform, ffmpeg, dependency)
            end
            ffmpeg = dependency
        elseif dependency:startswith(CXX_PACKAGE) then
            if cxx then
                raise("%s depends on two C++ runtime packages, %s and %s", platform, cxx, dependency)
            end
            cxx = dependency
        end
    end
    if not ffmpeg then
        raise("%s depends on no %s package, and the Backports libraries link its FFmpeg decoder", platform, FFMPEG_PACKAGE .. "*")
    end
    if not cxx then
        raise("%s depends on no %s package, and the Backports libraries link the C++ runtime it holds", platform, CXX_PACKAGE .. "*")
    end
    local ffmpeg_control, ffmpeg_listing = unpack(single(dir, ffmpeg:match("^(%S+)")), scratch)
    local ffmpeg_wanted = string.format("%s (= %s)", field(ffmpeg_control, "Package"), field(ffmpeg_control, "Version"))
    if ffmpeg_wanted ~= ffmpeg then
        raise("%s depends on %s, and the package is %s", platform, ffmpeg, ffmpeg_wanted)
    end

    local files = members(platform_listing)
    local count = 0
    local vision = models()
    for entry in pairs(files) do
        local name = entry:startswith(BACKPORTS) and entry:sub(#BACKPORTS + 1)
        if name and name:match("^lib%w+Backports%.dylib$") then
            count = count + 1
        elseif not vision[entry] and not licence(entry) then
            raise("%s carries %s, and it may carry only the Backports libraries under %s, the Vision text models of vision_text.lua under ./var/lib/revenant/tessdata/, and the licences of their components under %s", platform, entry, BACKPORTS, LICENSES)
        end
    end
    for _, required in ipairs(REQUIRED) do
        if not files[required] then
            raise("%s carries no %s, and the licence of each component the libraries build in is there", platform, required)
        end
    end
    for _, library in ipairs(LINKED) do
        if not files[BACKPORTS .. library] then
            raise("%s carries no %s, and the demo links it", platform, library)
        end
    end
    local ffmpeg_folder = "." .. layout.lib(field(ffmpeg_control, "Package")) .. "/"
    local held = members(ffmpeg_listing)
    for _, library in ipairs(FFMPEG) do
        if not held[ffmpeg_folder .. library] then
            raise("%s carries no %s, and the Backports libraries link it from %s", ffmpeg, library, ffmpeg_folder)
        end
    end

    local shipped = members(demo_listing)
    for _, entry in ipairs(APPLICATION) do
        if not shipped[entry] then
            raise("%s carries no %s", demo, entry)
        end
    end

    os.tryrm(scratch)
    print("%s depends on %s; %s carries %d Backports libraries, among them %s", demo, wanted, platform, count, table.concat(LINKED, ", "))
end
