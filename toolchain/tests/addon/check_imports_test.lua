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
    local function refusal(option)
        local refused = ""
        try {
            function ()
                check.main("--output", path.join(folder, "imports.txt"), "--cache", cache, option, path.join(folder, "provided"), "--binary", path.join(folder, "image"))
            end,
            catch {
                function (raised)
                    refused = tostring(raised)
                end
            }
        }
        return refused
    end
    local accepted = refusal("--provided")
    if not accepted:find("require_firmware", 1, true) then
        table.insert(found, "the check takes the provided libraries under --provided: " .. accepted)
    end
    if not refusal("--backports"):find("--backports is not an option", 1, true) then
        table.insert(found, "the check no longer takes --backports: " .. refusal("--backports"))
    end
    os.tryrm(folder)
    if not message:find("require_firmware(\"armv7\", \"6.1.3\")", 1, true) or not message:find("toolchain/modules/revenant/apple/firmware_pins.lua", 1, true) then
        table.insert(found, "a missing shared cache must name the require_firmware call that installs it, and it says: " .. message)
    end
    if message:find("xmake firmware", 1, true) then
        table.insert(found, "the message names xmake firmware fetch, which does not exist: " .. message)
    end
    return found
end
