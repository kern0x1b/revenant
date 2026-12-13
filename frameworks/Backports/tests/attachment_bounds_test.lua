local workspace = import("@addon.revenant.workspace", {anonymous = true})
local backports = path.absolute(path.join(os.scriptdir(), ".."))
local folder = path.join(backports, "tests", "UIKit", "attachment_bounds")
local fixture = path.join(folder, "main.m")
local shim = path.join(folder, "shim")
local category = path.join(backports, "src", "UIKit", "NSTextAttachment+Text7.m")

local function clang(args)
    os.vrunv("xcrun", table.join({"clang", "-framework", "AppKit", "-framework", "Foundation"}, args))
end

function main()
    local out = workspace.run("backports-tests", "AttachmentBounds")
    local host = path.join(out, "host")
    local backport = path.join(out, "backport")
    clang({"-o", host, fixture})
    clang({"-I", shim, "-o", backport, fixture, category})
    os.execv(host, {}, {stdout = host .. ".out"})
    os.execv(backport, {}, {stdout = backport .. ".out"})
    local expected, got = io.readfile(host .. ".out"), io.readfile(backport .. ".out")
    assert(#expected > 0, "the host attachment program printed nothing")
    assert(expected == got, "the backport attachment bounds differ from the host in " .. out)
end
