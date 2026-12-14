import("fixtures")

local PROBE = [[
__attribute__((availability(ios, introduced = 17.0))) void revenant_newer(void) {}
void revenant_use(void) { revenant_newer(); }
int main(void) { revenant_use(); return 0; }
]]

local CASES = {
    {minimum = "17.0", slices = {
        {architecture = "arm64", target = "arm64-apple-ios17.0", deployment = "17.0"},
        {architecture = "armv7", target = "armv7-apple-ios6.0", deployment = "6.0"},
    }},
    {minimum = "27.0", slices = {
        {architecture = "arm64", target = "arm64-apple-ios27.0", deployment = "27.0"},
    }},
}

function failures(opt)
    local found = {}
    local folder = fixtures.scratch()
    local probe = path.join(folder, "probe.c")
    io.writefile(probe, PROBE)

    local function build(name, args)
        local log = path.join(folder, name .. ".log")
        local code = os.execv(opt.clang, table.join({"-Werror=unguarded-availability", "-Wno-incompatible-sysroot", "-isysroot", opt.sdk}, args, {probe, "-o", path.join(folder, name)}),
                              {try = true, stdout = log, stderr = log})
        return code == 0, io.readfile(log) or ""
    end

    local function loads(name)
        return os.iorunv("xcrun", {"otool", "-l", path.join(folder, name)})
    end

    for _, case in ipairs(CASES) do
        for _, slice in ipairs(case.slices) do
            local name = slice.architecture .. "-" .. case.minimum
            local linked = slice.architecture == "armv7" and {"-mlinker-version=956.6"} or {}
            local ok, text = build(name, table.join({"-target", slice.target, "-miphoneos-version-min=" .. slice.deployment,
                                                     "-mavailability-target-version=" .. case.minimum}, linked))
            if not ok then
                table.insert(found, name .. " does not build against availability " .. case.minimum .. ": " .. text)
            else
                local listing = loads(name)
                if slice.architecture == "arm64" then
                    if not (listing:find("LC_BUILD_VERSION", 1, true) and listing:find("platform 2", 1, true)
                            and listing:find("minos " .. slice.deployment, 1, true)) or listing:find("LC_VERSION_MIN_IPHONEOS", 1, true) then
                        table.insert(found, name .. " does not carry LC_BUILD_VERSION iOS minos " .. slice.deployment)
                    end
                else
                    if not (listing:find("LC_VERSION_MIN_IPHONEOS", 1, true) and listing:find("version " .. slice.deployment, 1, true))
                       or listing:find("LC_BUILD_VERSION", 1, true) then
                        table.insert(found, name .. " does not carry LC_VERSION_MIN_IPHONEOS " .. slice.deployment)
                    end
                end
            end
        end
    end

    local refused, _ = build("arm64-15.0", {"-target", "arm64-apple-ios17.0", "-miphoneos-version-min=17.0", "-mavailability-target-version=15.0"})
    if refused then
        table.insert(found, "an iOS 17.0 declaration must be refused against availability 15.0 with -Werror=unguarded-availability")
    end
    os.tryrm(folder)
    return found
end
