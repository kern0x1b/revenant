import("fixtures")

function failures(opt)
    local found = {}
    local folder = fixtures.scratch()
    local cache = path.join(folder, "6.1.3", "dyld_shared_cache_armv7")
    local check = import("apple.check_imports", {rootdir = opt.modules, anonymous = true})
    local message = ""
    try {
        function ()
            check.main("--output", path.join(folder, "imports.txt"), "--cache", cache, "--binary", path.join(folder, "image"))
        end,
        catch {
            function (raised)
                message = tostring(raised)
            end
        }
    }
    os.tryrm(folder)
    if not message:find("require_firmware(\"armv7\", \"6.1.3\")", 1, true) or not message:find("toolchain/modules/revenant/apple/firmware_pins.lua", 1, true) then
        table.insert(found, "a missing shared cache must name the require_firmware call that installs it, and it says: " .. message)
    end
    if message:find("xmake firmware", 1, true) then
        table.insert(found, "the message names xmake firmware fetch, which does not exist: " .. message)
    end
    return found
end
