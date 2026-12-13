import("fixtures")

local function image(folder, name, bytes)
    local mount = path.join(folder, name)
    io.writefile(path.join(mount, "System", "Library", "Caches", "com.apple.dyld", "dyld_shared_cache_armv7"), bytes)
    return mount
end

local names

local function output(program, argv)
    names = names or fixtures.filenames()
    local file = names()
    os.execv(program, argv, {try = true, stdout = file, stderr = file})
    local text = io.readfile(file) or ""
    os.tryrm(file)
    return text:trim()
end

local DETACH_ATTEMPTS = 5

local function detach_volume(volume)
    local errors = nil
    for attempt = 1, DETACH_ATTEMPTS do
        local detached = false
        try {
            function ()
                os.vrunv("hdiutil", {"detach", "-quiet", volume})
                detached = true
            end,
            catch {
                function (raised)
                    errors = tostring(raised)
                end
            }
        }
        if detached then
            return true
        end
        if attempt < DETACH_ATTEMPTS then
            print("the image at %s is busy, detach attempt %d of %d failed, retrying", volume, attempt, DETACH_ATTEMPTS)
            os.sleep(attempt * 500)
        end
    end
    return false, errors
end

-- A stand-in for the server: answers a byte range of a local file. The copy is made by tail and head,
-- outside this process, so the test adds nothing to what it measures. Every range asked is logged in
-- calls, and calls.bytes and calls.largest count the bytes asked and the largest single range.
local function serving(remote, calls)
    return function (url, output, opt)
        local first, last = opt.range:match("^(%d+)%-(%d+)$")
        first, last = tonumber(first), tonumber(last)
        table.insert(calls, first)
        calls.bytes = (calls.bytes or 0) + (last - first + 1)
        calls.largest = math.max(calls.largest or 0, last - first + 1)
        os.vrunv("sh", {"-c", "tail -c +\"$2\" \"$1\" | head -c \"$3\" > \"$4\"", "sh", remote, tostring(first + 1), tostring(last - first + 1), output})
    end
end

-- Runs action while recording the largest file io.readfile reads into a Lua string, in bytes. A
-- piece of a member read into memory would show as that size.
local function largest_read(action)
    local real, largest = io.readfile, 0
    io.readfile = function (file, opt)
        local bytes = real(file, opt)
        if bytes and #bytes > largest then
            largest = #bytes
        end
        return bytes
    end
    local errors = fixtures.refusal(action)
    io.readfile = real
    return largest, errors
end

-- A zip holding one deflate member at offset 0, as a local file header and the data, and the member
-- as fetch_member reads it: the crc and sizes of the gzip trailer that the deflate data came with.
local function zipped(folder, name, deflate, crc, uncompressed)
    local member = "member.bin"
    local file = path.join(folder, name .. ".zip")
    local header = string.pack("<I4I2I2I2I2I2I4I4I4I2I2", 0x04034b50, 20, 0, 8, 0, 0, crc, #deflate, uncompressed, #member, 0)
    local handle = io.open(file, "wb")
    handle:write(header .. member .. deflate)
    handle:close()
    return file, {method = 8, crc = crc, compressed = #deflate, uncompressed = uncompressed, offset = 0}
end

-- Raw deflate of size random bytes, as gzip -n writes it, with the gzip trailer's crc.
local function deflated(folder, name, size)
    local source, gz = path.join(folder, name .. ".bin"), path.join(folder, name .. ".gz")
    os.vrunv("sh", {"-c", "head -c " .. size .. " /dev/urandom > \"$1\" && gzip -n -6 -c \"$1\" > \"$2\"", "sh", source, gz})
    local wrapped = io.readfile(gz, {encoding = "binary"})
    local crc = string.unpack("<I4", wrapped, #wrapped - 7)
    return wrapped:sub(11, -9), crc, source
end

local function stream_tests(folder, firmware, found)
    -- A 32 MB member fetched in 4 MB pieces lands on disk as its own bytes, and no piece is ever read
    -- into a Lua string.
    local size = 32 * 1024 * 1024
    local deflate, crc, source = deflated(folder, "large", size)
    local remote, member = zipped(folder, "large", deflate, crc, size)
    local output = path.join(folder, "large.out")
    local calls = {}
    local largest, errors = largest_read(function ()
        firmware.fetch_member("https://example.invalid/large.ipsw", member, output, {transfer = serving(remote, calls), chunk = 4 * 1024 * 1024})
    end)
    if errors or not os.isfile(output) or hash.sha256(output) ~= hash.sha256(source) then
        table.insert(found, "a 32 MB member is fetched to disk and inflated to its own bytes: " .. tostring(errors))
    end
    local expected = math.ceil(#deflate / (4 * 1024 * 1024)) + 1
    if #calls ~= expected then
        table.insert(found, "a member is fetched in pieces of the chunk size, the header first: " .. expected .. " ranges expected, " .. #calls .. " asked")
    end
    if (calls.largest or 0) > 4 * 1024 * 1024 or (calls.bytes or 0) ~= 30 + #deflate then
        table.insert(found, string.format("every piece is at most the chunk size and the pieces cover the member once: largest %s, %s bytes asked for %d",
                                          tostring(calls.largest), tostring(calls.bytes), 30 + #deflate))
    end
    if largest > 64 * 1024 then
        table.insert(found, string.format("a member's pieces are streamed to disk, not read into memory: a %d byte file was read into a Lua string while a 4 MiB piece was fetched", largest))
    end
    os.tryrm(output)
    os.tryrm(source)

    -- A member that does not inflate is downloaded again once, then the error names the file, the
    -- step and gzip's cause, and leaves no output behind. Eight piece downloads, not an endless loop.
    local garbage = string.rep("\255", 1024)
    local broken, broken_member = zipped(folder, "broken", garbage, 0, 65536)
    local failed = path.join(folder, "broken.out")
    calls = {}
    errors = fixtures.refusal(function ()
        firmware.fetch_member("https://example.invalid/broken.ipsw", broken_member, failed, {transfer = serving(broken, calls), chunk = 256})
    end)
    local pieces = 0
    for _, first in ipairs(calls) do
        if first > 29 then
            pieces = pieces + 1
        end
    end
    if not errors or pieces ~= 8 then
        table.insert(found, "a member that does not inflate is downloaded twice at most, then refused: " .. pieces .. " pieces: " .. tostring(errors))
    end
    for _, text in ipairs({"broken.out", "https://example.invalid/broken.ipsw", "inflate", "gzip:"}) do
        if errors and not errors:find(text, 1, true) then
            table.insert(found, "the error of a corrupt member names the file, the URL, the step and gzip's cause; missing " .. text .. ": " .. errors)
        end
    end
    if os.isfile(failed) then
        table.insert(found, "a corrupt member leaves no output behind")
    end
end

-- Runs action and returns the programs it started through os.vrunv or os.execv, and its error text.
local function programs_run(action)
    local real_vrunv, real_execv, ran = os.vrunv, os.execv, {}
    os.vrunv = function (program, ...)
        table.insert(ran, program)
        return real_vrunv(program, ...)
    end
    os.execv = function (program, ...)
        table.insert(ran, program)
        return real_execv(program, ...)
    end
    local errors = fixtures.refusal(action)
    os.vrunv, os.execv = real_vrunv, real_execv
    return ran, errors
end

local function download_tests(folder, firmware, found)
    -- A download that fails raises at once, naming the file, the URL, the step and curl's own words.
    -- The address is a closed local port, and no retries are asked, so no network is used and it is quick.
    local file, url = path.join(folder, "closed.ipsw"), "http://127.0.0.1:9/closed.ipsw"
    local errors = fixtures.refusal(function () firmware.download(url, file, {retries = 0}) end)
    for _, text in ipairs({"closed.ipsw", url, "step: download", "curl: ("}) do
        if not errors or not errors:find(text, 1, true) then
            table.insert(found, "a failed download names the file, the URL, the step and curl's words; missing " .. text .. ": " .. tostring(errors))
        end
    end
    -- os.execv with try returns the program's exit status, which the download and the inflate both read.
    if os.execv("sh", {"-c", "exit 3"}, {try = true}) ~= 3 or os.execv("sh", {"-c", "exit 0"}, {try = true}) ~= 0 then
        table.insert(found, "os.execv with try returns the exit status of the program it ran")
    end
end

local function immediate_tests(folder, firmware, found)
    -- With no catalog on disk, the build stops at once, names the catalog and the command that
    -- fetches it, and starts no program (no curl) and creates no scratch folder.
    local empty = path.join(folder, "empty")
    os.setenv("REVENANT_CACHE", empty)
    local ran, errors = programs_run(function () firmware.ensure("armv7", "6.0") end)
    if not errors or not errors:find("xmake firmware --arch=armv7 fetch 6.0", 1, true) or not errors:find("catalog", 1, true)
       or #ran > 0 or os.isdir(path.join(empty, "scratch")) then
        table.insert(found, "a build with no catalog stops naming the command that fetches it, and starts nothing: " .. tostring(errors) .. " (programs: " .. #ran .. ")")
    end

    -- With a catalog but no libraries of its release, the same: named, not downloaded.
    local json = import("core.base.json")
    json.savefile(path.join(empty, "firmware", "catalog.json"), {sources = firmware.sources(), devices = {
        {identifier = "iPhone3,1", platform = "s5l8930x", firmwares = {{version = "6.0", build = "10A403", url = "https://example.invalid/a.ipsw", size = 1048576}}}
    }})
    ran, errors = programs_run(function () firmware.ensure("armv7", "6.0") end)
    if not errors or not errors:find("xmake firmware --arch=armv7 fetch 6.0", 1, true) or not errors:find("iPhone3,1 10A403", 1, true)
       or #ran > 0 or os.isdir(path.join(empty, "scratch")) or os.isdir(path.join(empty, "dyld", "6.0")) then
        table.insert(found, "a build whose libraries are missing names them and the command that fetches them, and fetches nothing: " .. tostring(errors) .. " (programs: " .. #ran .. ")")
    end
end

-- A run that has the catalog open keeps reading the catalog it opened while another run writes a new
-- one: the rename of save_catalog leaves the old file whole under the reader. On main the catalog is
-- written in place (refresh_catalog, firmware.lua:157-158 at e2d826138), where the open file is the new one.
local function catalog_tests(folder, firmware, found)
    if not firmware.save_catalog then
        table.insert(found, "the firmware module has no save_catalog: on main refresh_catalog writes catalog.json in place (firmware.lua:157-158 at e2d826138), so a reader can see a part of it")
        return
    end
    local json = import("core.base.json")
    local file = path.join(folder, "home", "firmware", "catalog.json")
    local function catalog(build)
        return {sources = firmware.sources(), devices = {
            {identifier = "iPhone3,1", platform = "s5l8930x", firmwares = {{version = "6.0", build = build, url = "https://example.invalid/a.ipsw", size = 1048576}}}
        }}
    end
    firmware.save_catalog(catalog("10A403"))
    local reader = io.open(file, "rb")
    firmware.save_catalog(catalog("10B329"))
    local held = reader:read("*a")
    reader:close()
    local seen = json.decode(held).devices[1].firmwares[1].build
    if seen ~= "10A403" then
        table.insert(found, "a reader holding the old catalog sees " .. tostring(seen) .. " after another run wrote a new one")
    end
    local current = json.loadfile(file).devices[1].firmwares[1].build
    if current ~= "10B329" then
        table.insert(found, "the catalog on disk is " .. tostring(current) .. " after the write, not the new one")
    end
end

function failures(opt)
    local found = {}
    local folder = fixtures.scratch()
    local home = os.getenv("REVENANT_CACHE")
    -- The checks see the checkouts they make, not the worktrees of this machine: a catalog or a release that
    -- another checkout holds would be cloned into the cache of the check.
    local clones = os.getenv("REVENANT_CLONE_CHECKOUTS")
    -- a checkout that does not exist: no cache of any checkout is found in it
    os.setenv("REVENANT_CLONE_CHECKOUTS", path.join(folder, "no-checkouts"))
    os.setenv("REVENANT_CACHE", path.join(folder, "home"))
    local firmware = import("apple.firmware", {rootdir = opt.modules, anonymous = true})
    local dyld = import("apple.dyld", {rootdir = opt.modules, anonymous = true})
    catalog_tests(folder, firmware, found)
    local held = path.join(dyld.root(), "9.9", "dyld_shared_cache_armv7")
    local outside = dyld.outside_source(path.directory(held), "armv7")
    local first, other = {identifier = "iPad2,4", build = "99A1"}, {identifier = "iPhone4,1", build = "99A1"}

    local taken = firmware.harvest(image(folder, "first", "the cache of one firmware"), "9.9", first, "armv7")
    if table.concat(taken, " ") ~= "armv7" or io.readfile(held) ~= "the cache of one firmware" then
        table.insert(found, "a release with no cache takes the image's")
    end
    if not os.isdir(outside) then
        table.insert(found, "taking a cache takes the libraries beside it, even when there are none")
    end
    if not os.isfile(held .. ".source") or io.readfile(held .. ".source") ~= "iPad2,4 99A1\n" then
        table.insert(found, "a cache taken records the firmware it came from")
    end

    os.tryrm(outside)
    local errors = fixtures.refusal(function () firmware.harvest(image(folder, "same", "the cache of one firmware"), "9.9", other, "armv7") end)
    if errors or not os.isdir(outside) then
        table.insert(found, "an image carrying the held cache is accepted: " .. tostring(errors))
    end

    os.tryrm(outside)
    local refused
    taken, refused = firmware.harvest(image(folder, "another", "the cache of another firmware"), "9.9", other, "armv7")
    if taken or not refused or not refused:find("iPhone4,1 99A1", 1, true) then
        table.insert(found, "an image carrying another cache than the held one is refused by the firmware's name: " .. tostring(refused))
    end
    if io.readfile(held) ~= "the cache of one firmware" then
        table.insert(found, "a held cache is never written over")
    end
    if os.isdir(outside) then
        table.insert(found, "the libraries of a refused image are not taken")
    end

    local none = path.join(folder, "none")
    io.writefile(path.join(none, "System", "Library", "Caches", "com.apple.dyld", "dyld_shared_cache_armv7s"), "an armv7s cache")
    local kind
    taken, refused, kind = firmware.harvest(none, "9.9", other, "armv7")
    if taken or kind ~= "absent" or os.isfile(path.join(path.directory(held), "dyld_shared_cache_armv7s")) then
        table.insert(found, "an image carrying no cache of the requested architecture is refused as absent, taking nothing: " .. tostring(refused))
    end

    local both = path.join(dyld.root(), "9.7")
    io.writefile(path.join(both, "dyld_shared_cache_armv7s"), "the held armv7s cache")
    io.writefile(path.join(both, "dyld_shared_cache_arm64"), "the held arm64 cache")
    local mixed = path.join(folder, "mixed")
    io.writefile(path.join(mixed, "System", "Library", "Caches", "com.apple.dyld", "dyld_shared_cache_armv7s"), "the held armv7s cache")
    io.writefile(path.join(mixed, "System", "Library", "Caches", "com.apple.dyld", "dyld_shared_cache_arm64"), "another arm64 cache")
    taken, refused = firmware.harvest(mixed, "9.7", other, "armv7s")
    if not taken or table.concat(taken, " ") ~= "armv7s" or io.readfile(path.join(both, "dyld_shared_cache_arm64")) ~= "the held arm64 cache" then
        table.insert(found, "an image carrying the held cache of the requested architecture is taken, and another architecture's held cache is kept: " .. tostring(refused))
    end

    local archive = image(folder, "archive", "the cache of one firmware")
    local fat = string.pack(">I4I4i4i4I4I4I4", 0xcafebabe, 1, 12, 9, 28, 16, 2) .. "!<arch>\n" .. string.rep("\0", 8)
    io.writefile(path.join(archive, "usr", "lib", "libArchive.a"), fat)
    os.tryrm(outside)
    errors = fixtures.refusal(function () firmware.harvest(archive, "9.9", first, "armv7") end)
    if errors or not os.isdir(outside) or os.isfile(path.join(outside, "usr", "lib", "libArchive.a")) then
        table.insert(found, "a fat static library beside the cache is neither a library taken nor a failure: " .. tostring(errors))
    end

    local name = "/usr/lib/libLarge.dylib"
    local command = string.pack("<I4I4I4I4I4I4", 0xD, 24 + 24, 24, 0, 0x10000, 0x10000) .. name .. string.rep("\0", 24 - #name)
    local library = string.pack("<I4i4i4I4I4I4I4", 0xfeedface, 12, 9, 6, 1, #command, 0) .. command
    local padding, state = {}, 1
    for _ = 1, 50000 do
        local line = {}
        for _ = 1, 30 do
            state = (state * 1103515245 + 12345) & 0xFFFFFFFF
            table.insert(line, string.format("%02x", state >> 24))
        end
        table.insert(padding, table.concat(line) .. "\n")
    end
    library = library .. table.concat(padding)
    local plain = path.join(folder, "libLarge.dylib")
    io.writefile(plain, library, {encoding = "binary"})
    local hfs, volume = path.join(folder, "hfs.dmg"), path.join(folder, "hfs")
    os.vrunv("hdiutil", {"create", "-quiet", "-size", "40m", "-fs", "HFS+", "-volname", "revenant", "-type", "UDIF", hfs})
    os.mkdir(volume)
    os.vrunv("hdiutil", {"attach", "-quiet", "-nobrowse", "-mountpoint", volume, hfs})
    io.writefile(path.join(volume, ".metadata_never_index"), "")
    local failure = nil
    try {
        function ()
            io.writefile(path.join(volume, "System", "Library", "Caches", "com.apple.dyld", "dyld_shared_cache_armv7"), "the cache of one firmware")
            os.mkdir(path.join(volume, "usr", "lib"))
            os.vrunv("ditto", {"--hfsCompression", plain, path.join(volume, "usr", "lib", "libLarge.dylib")})
            local flags = tonumber(os.iorunv("stat", {"-f", "%Xf", path.join(volume, "usr", "lib", "libLarge.dylib")}):trim(), 16)
            if flags & 0x20 == 0 then
                table.insert(found, "the fixture library is not HFS-compressed on the image, so the copy is not tested")
            end
            os.tryrm(outside)
            errors = fixtures.refusal(function () firmware.harvest(volume, "9.9", first, "armv7") end)
            local taken, bytes = path.join(outside, "usr", "lib", "libLarge.dylib"), nil
            local unread = errors or fixtures.refusal(function () bytes = io.readfile(taken, {encoding = "binary"}) end)
            if unread or bytes ~= library then
                table.insert(found, "a compressed library beside the cache is taken readable, byte for byte: " .. (unread or "the bytes differ"))
            end
        end,
        catch {
            function (raised)
                failure = tostring(raised)
            end
        },
        finally {
            function ()
                local detached, detach = detach_volume(volume)
                if not detached then
                    local holders = output("lsof", {"-n", "-P", "+D", volume})
                    local services = {}
                    for line in output("ps", {"-axo", "pid,comm"}):gmatch("[^\n]+") do
                        if line:find("mds", 1, true) or line:find("fseventsd", 1, true) or line:find("diskimage", 1, true)
                           or line:find("diskarbitrationd", 1, true) or line:find("backupd", 1, true) then
                            table.insert(services, line:trim())
                        end
                    end
                    local message = string.format("the image did not detach from %s: %s; open on it: %s; indexing and mounting services: %s",
                                                  volume, detach, holders ~= "" and holders or "none", #services > 0 and table.concat(services, "; ") or "none")
                    raise("%s", failure and (failure .. "\n" .. message) or message)
                end
            end
        }
    }

    if failure then
        raise("%s", failure)
    end

    os.tryrm(outside)
    os.mkdir(path.join(outside, "dev"))
    io.writefile(path.join(outside, "dev", "placeholder"), "an entry a removal cannot unlink")
    os.vrunv("chmod", {"555", path.join(outside, "dev")})
    local readonly = image(folder, "readonly", "the cache of one firmware")
    io.writefile(path.join(readonly, "usr", "lib", "libInside.dylib"),
                 io.readfile(plain, {encoding = "binary"}), {encoding = "binary"})
    taken = firmware.harvest(readonly, "9.9", first, "armv7")
    local landed = path.join(outside, "usr", "lib", "libInside.dylib")
    if not taken or not os.isfile(landed) then
        table.insert(found, "a folder that cannot be removed is replaced and not nested into: the library is at "
                    .. landed .. " and not below a staged tree inside it")
    end
    if os.exists(outside .. ".partial") or os.exists(outside .. ".replaced") then
        table.insert(found, "a folder replaced through a tree that cannot be removed leaves no staging tree beside it")
    end
    os.tryrm(outside)

    local json = import("core.base.json")
    json.savefile(path.join(folder, "home", "firmware", "catalog.json"), {sources = firmware.sources(), devices = {
        {identifier = "iPhone5,1", platform = "s5l8950x", firmwares = {{version = "9.8", build = "98A1", url = "https://example.invalid/a.ipsw", size = 1}}},
        {identifier = "iPhone6,1", platform = "s5l8960x", firmwares = {{version = "9.8", build = "98A1", url = "https://example.invalid/b.ipsw", size = 2}}},
        {identifier = "iPod7,1", platform = "t7000", firmwares = {{version = "12.0", build = "16A366", url = "https://example.invalid/c.ipsw", size = 3}}}
    }})
    local function rootfs(identifier, caches)
        local root = path.join(folder, "home", "firmware", "rootfs", identifier, "9.8_98A1")
        io.writefile(path.join(root, "System", "Library", "CoreServices", "SystemVersion.plist"), "<plist/>")
        for name, bytes in pairs(caches) do
            io.writefile(path.join(root, "System", "Library", "Caches", "com.apple.dyld", name), bytes)
        end
    end
    rootfs("iPhone5,1", {dyld_shared_cache_armv7s = "the armv7s cache of a 32-bit device"})
    rootfs("iPhone6,1", {dyld_shared_cache_armv7s = "the armv7s cache of a 64-bit device", dyld_shared_cache_arm64 = "its arm64 cache"})
    local ten = path.join(dyld.root(), "9.8")
    io.writefile(path.join(ten, "dyld_shared_cache_armv7s"), "the armv7s cache of a 64-bit device")
    io.writefile(path.join(ten, "dyld_shared_cache_arm64"), "its arm64 cache")
    errors = fixtures.refusal(function () firmware.fetch("armv7s", "9.8", {}) end)
    if errors or not os.isdir(dyld.outside_source(ten, "armv7s")) or io.readfile(path.join(ten, "dyld_shared_cache_armv7s.source")) ~= "iPhone6,1 98A1\n" then
        table.insert(found, "the libraries of a held cache come from the firmware of any architecture that carries it: " .. tostring(errors))
    end

    local kernel = path.join(folder, "home", "firmware", "kernelcache", "iPhone5,1", "9.8_98A1", "kernel.macho")
    io.writefile(kernel, "the kernel of a 32-bit device")
    local held = firmware.kernelcache("iPhone5,1", "9.8")
    if held ~= kernel then
        table.insert(found, "a kernelcache already in the cache is returned without asking the firmware: " .. tostring(held))
    end

    local modern = path.join(folder, "modern")
    io.writefile(path.join(modern, "System", "Library", "Caches", "com.apple.dyld", "dyld_shared_cache_arm64"), "the arm64 cache of iOS 12")
    local arm64 = path.join(dyld.root(), "12.0", "dyld_shared_cache_arm64")
    taken, refused = firmware.harvest(modern, "12.0", {identifier = "iPod7,1", build = "16A366"}, "arm64")
    if not taken or table.concat(taken, " ") ~= "arm64" or io.readfile(arm64) ~= "the arm64 cache of iOS 12" then
        table.insert(found, "an arm64 cache of iOS 12 is taken into its release: " .. tostring(refused))
    end
    if io.readfile(arm64 .. ".source") ~= "iPod7,1 16A366\n" then
        table.insert(found, "an arm64 cache of iOS 12 records the device and build it came from")
    end
    local fetched, fetched_release = firmware.fetch("arm64", "12.0", {})
    if fetched ~= arm64 or fetched_release ~= "12.0" then
        table.insert(found, "a held arm64 cache of iOS 12 is returned without a download: " .. tostring(fetched) .. " " .. tostring(fetched_release))
    end

    download_tests(folder, firmware, found)
    stream_tests(folder, firmware, found)
    immediate_tests(folder, firmware, found)
    os.setenv("REVENANT_CACHE", home or nil)
    os.setenv("REVENANT_CLONE_CHECKOUTS", clones or nil)
    os.tryrm(folder)
    return found
end
