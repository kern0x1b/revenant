import("core.base.json")
import("utils.progress")
import("dyld")
import("macho")
import("complzss")
import("img3")
import("cache", {rootdir = path.join(os.scriptdir(), "..")})
import("workspace", {rootdir = path.join(os.scriptdir(), "..")})
import("exclusive", {rootdir = path.join(os.scriptdir(), "..")})
import("heavy", {rootdir = path.join(os.scriptdir(), "..")})

PLATFORMS = {
    armv6 = {"s5l8720x", "s5l8900x"},
    armv7 = {"s5l8920x", "s5l8922x", "s5l8930x", "s5l8940x", "s5l8942x", "s5l8945x"},
    armv7s = {"s5l8950x", "s5l8955x"},
    arm64 = {"s5l8960x", "t7000", "t7001", "s8000", "s8001", "s8003", "t8010", "t8011", "t8015"},
    arm64e = {"t8020", "t8027", "t8030", "t8101", "t8103", "t8110", "t8112", "t8120", "t8122", "t8130", "t8132",
              "t8140", "t8142", "t8150", "t8160"}
}

CATALOG = "https://api.ipsw.me/v4"
KEYS = "https://theapplewiki.com/api.php"
CACHE_FOLDER = "System/Library/Caches/com.apple.dyld"
ROOTFS_EXPANSION = 3
PRODUCTS = {"iPhone", "iPad", "iPod"}
LIBRARY_FOLDERS = {"usr/lib", "System/Library/Frameworks", "System/Library/PrivateFrameworks"}

local function home()
    return path.directory(dyld.root())
end

-- The items another checkout can clone instead of a download (heavy.lua). A consumer asks for the one it reads;
-- when no checkout holds it, the command downloads it as before.
local function rootfs_complete(folder)
    return os.isfile(path.join(folder, "System", "Library", "CoreServices", "SystemVersion.plist"))
end
local function kernelcache_complete(folder)
    return os.isfile(path.join(folder, "kernel.macho"))
end
local ROOTFS = heavy.item("firmware/rootfs", "*/*", rootfs_complete)
local KERNELCACHE = heavy.item("firmware/kernelcache", "*/*", kernelcache_complete)
local CATALOG_FILE = heavy.item("firmware", "catalog.json", os.isfile)

-- The entry of a device and build inside the rootfs or kernelcache folders: <identifier>/<version>_<build>.
local function entry_of(firmware)
    return firmware.identifier .. "/" .. firmware.version .. "_" .. firmware.build
end

local function architecture_of(platform)
    for architecture, platforms in pairs(PLATFORMS) do
        if table.contains(platforms, platform) then
            return architecture
        end
    end
end

-- Downloads url to output. A failure raises naming the file, the URL, the step and curl's own words.
-- opt.range asks for a byte range; opt.retries (default 5) bounds curl's retries.
function download(url, output, opt)
    opt = opt or {}
    local argv = {"-fsSL", "--retry", tostring(opt.retries or 5), "--retry-all-errors", "-A", "revenant", "-o", output}
    if opt.range then
        table.join2(argv, {"-r", opt.range})
    end
    table.insert(argv, url)
    local errors = output .. ".curl"
    local status = os.execv("curl", argv, {try = true, stderr = errors})
    local cause = os.isfile(errors) and io.readfile(errors):trim() or ""
    os.tryrm(errors)
    if status ~= 0 then
        raise("downloading %s from %s (step: download%s) failed: %s", path.filename(output), url,
              opt.range and (", bytes " .. opt.range) or "", cause ~= "" and cause or string.format("curl exited with status %s", tostring(status)))
    end
end

-- Downloads and their pieces live under the cache, never in the system temporary folder, so a
-- large firmware lands on the volume the cache is on. Each process has a folder of its own, so
-- two runs never write the same piece.
local scratch_folder, scratch_count = nil, 0
local function scratch_file()
    scratch_folder = scratch_folder or workspace.fresh("firmware")
    scratch_count = scratch_count + 1
    return path.join(scratch_folder, string.format("%d-%d", os.getpid(), scratch_count))
end

local function fetch_json(url)
    local file = scratch_file() .. ".json"
    download(url, file)
    local decoded = json.loadfile(file)
    os.tryrm(file)
    return decoded
end

function sources()
    return {CATALOG, KEYS}
end

local function catalog_file()
    return path.join(home(), "firmware", "catalog.json")
end

-- A file another run may read is written beside its name first and moved over it, so a reader
-- sees the old file or the new one, never a part of either.
local function write_atomically(file, write)
    local temporary = file .. ".tmp." .. hash.uuid()
    os.mkdir(path.directory(file))
    write(temporary)
    os.mv(temporary, file)
end

local function wiki_firmwares()
    local titles, continue = {}, nil
    repeat
        local listed = fetch_json(KEYS .. "?action=query&list=allpages&apprefix=Firmware/&aplimit=500&format=json" .. (continue and ("&apcontinue=" .. continue:gsub(" ", "_")) or ""))
        for _, page in ipairs(listed.query.allpages) do
            local product = page.title:match("^Firmware/(%a+)")
            if product and table.contains(PRODUCTS, product) then
                table.insert(titles, page.title)
            end
        end
        continue = listed.continue and listed.continue.apcontinue
    until not continue
    local found = {}
    for first = 1, #titles, 50 do
        local batch = table.slice(titles, first, math.min(first + 49, #titles))
        local pages = fetch_json(KEYS .. "?action=query&prop=revisions&rvprop=content&rvslots=main&format=json&titles=" .. table.concat(batch, "|"):gsub(" ", "_"))
        for _, page in pairs(pages.query.pages) do
            local content = page.revisions and page.revisions[1].slots.main["*"] or ""
            local current
            for line in (content .. "\n"):gmatch("([^\n]*)\n") do
                local url = line:match("%[(https?://[^%s%]]+_[Rr]estore%.ipsw)")
                if url then
                    local identifiers, version, build = path.filename(url):match("^(.-)_([%d%.]+)_(%w+)_[Rr]estore%.ipsw$")
                    local listed = {}
                    for identifier in (identifiers or ""):gmatch("%a+%d+,%d+") do
                        table.insert(listed, identifier)
                    end
                    current = #listed > 0 and {identifiers = listed, version = version, build = build:upper(), url = url, size = 0} or nil
                    if current then
                        table.insert(found, current)
                    end
                elseif current and line:match("^|%s*[%d,]+%s*$") then
                    current.size = tonumber((line:gsub("[^%d]", "")))
                    current = nil
                elseif line:startswith("|-") then
                    current = nil
                end
            end
        end
    end
    return found
end

-- Writes the catalog under its lock, through a file of its own that is renamed over the catalog: a run
-- that has the old file open keeps it whole, and no run reads a part of the new one.
function save_catalog(catalog)
    exclusive.run(catalog_file() .. ".lock", "the firmware catalog", function ()
        write_atomically(catalog_file(), function (temporary) json.savefile(temporary, catalog) end)
    end)
end

local function refresh_catalog()
    cprint("fetching the firmware catalog from %s and %s", CATALOG, KEYS)
    local devices, by_identifier = {}, {}
    for _, device in ipairs(fetch_json(CATALOG .. "/devices")) do
        local product = device.identifier:match("^(%a+)%d")
        if table.contains(PRODUCTS, product) then
            local listed = fetch_json(CATALOG .. "/device/" .. device.identifier .. "?type=ipsw")
            local firmwares, builds = {}, {}
            for _, firmware in ipairs(listed.firmwares or {}) do
                if firmware.url and firmware.url ~= "" then
                    table.insert(firmwares, {version = firmware.version, build = firmware.buildid:upper(), url = firmware.url, size = firmware.filesize})
                    builds[firmware.buildid:upper()] = true
                end
            end
            local entry = {identifier = device.identifier, platform = device.platform, firmwares = firmwares, builds = builds}
            table.insert(devices, entry)
            by_identifier[device.identifier:lower()] = entry
        end
    end
    for _, firmware in ipairs(wiki_firmwares()) do
        for _, identifier in ipairs(firmware.identifiers) do
            local device = by_identifier[identifier:lower()]
            if device and not device.builds[firmware.build] then
                device.builds[firmware.build] = true
                table.insert(device.firmwares, {version = firmware.version, build = firmware.build, url = firmware.url, size = firmware.size})
            end
        end
    end
    for _, device in ipairs(devices) do
        device.builds = nil
    end
    local catalog = {sources = sources(), devices = devices}
    save_catalog(catalog)
    return catalog
end

local function releases(catalog, architecture)
    local found = {}
    for _, device in ipairs(catalog.devices) do
        if architecture_of(device.platform) == architecture then
            for _, firmware in ipairs(device.firmwares) do
                table.insert(found, table.join(firmware, {identifier = device.identifier}))
            end
        end
    end
    return found
end

local function unknown_platforms(catalog)
    local unknown = {}
    for _, device in ipairs(catalog.devices) do
        if not architecture_of(device.platform) then
            unknown[device.platform] = true
        end
    end
    return table.orderkeys(unknown)
end

-- The catalog on disk, or nil when there is none or it was made for other sources. Reads no network.
local function local_catalog()
    if not os.isfile(catalog_file()) then
        heavy.provision(CATALOG_FILE, {only = {["catalog.json"] = true}})
    end
    local catalog = os.isfile(catalog_file()) and json.loadfile(catalog_file())
    if catalog and table.concat(catalog.sources or {}, " ") ~= table.concat(sources(), " ") then
        return nil
    end
    return catalog or nil
end

-- The earliest release of the architecture not older than minimum, and its firmwares smallest first.
local function choose_release(from, architecture, minimum)
    local earliest
    for _, firmware in ipairs(releases(from, architecture)) do
        if dyld.compare_versions(firmware.version, minimum) >= 0 and (not earliest or dyld.compare_versions(firmware.version, earliest) < 0) then
            earliest = firmware.version
        end
    end
    local chosen = {}
    for _, firmware in ipairs(releases(from, architecture)) do
        if earliest and firmware.version == earliest then
            table.insert(chosen, firmware)
        end
    end
    table.sort(chosen, function (a, b) return a.size < b.size end)
    return earliest, chosen
end

function candidates(architecture, minimum)
    if not PLATFORMS[architecture] then
        raise("no Apple device runs %s; the architectures devices use are %s", architecture, table.concat(table.orderkeys(PLATFORMS), ", "))
    end
    local catalog = local_catalog()
    local release, chosen
    if catalog then
        release, chosen = choose_release(catalog, architecture, minimum)
    end
    if not release then
        catalog = refresh_catalog()
        release, chosen = choose_release(catalog, architecture, minimum)
    end
    if not release then
        local unknown = unknown_platforms(catalog)
        raise("no %s firmware in the catalog of %s is release %s or later%s", architecture, CATALOG, minimum,
              #unknown > 0 and ("; devices on " .. table.concat(unknown, ", ") .. " have no architecture in firmware.PLATFORMS yet") or "")
    end
    return release, chosen
end

function versions(architecture)
    local catalog = os.isfile(catalog_file()) and json.loadfile(catalog_file())
    if not catalog or table.concat(catalog.sources or {}, " ") ~= table.concat(sources(), " ") then
        catalog = refresh_catalog()
    end
    local found = {}
    for _, firmware in ipairs(releases(catalog, architecture)) do
        found[firmware.version] = true
    end
    local listed = table.orderkeys(found)
    table.sort(listed, function (a, b) return dyld.compare_versions(a, b) < 0 end)
    return listed
end

function release_for(architecture, minimum)
    return (candidates(architecture, minimum))
end

local function remote_tail(url, size)
    local file = scratch_file()
    download(url, file, {range = "-" .. size})
    local bytes = io.readfile(file, {encoding = "binary"})
    os.tryrm(file)
    return bytes
end

-- The bytes of one range, read into memory: only for the small structures of a zip (headers, the
-- central directory). A member's data is never read this way; see fetch_member.
local function remote_range(url, first, count, opt)
    local file = scratch_file()
    local transfer = opt and opt.transfer or download
    transfer(url, file, {range = first .. "-" .. (first + count - 1)})
    local bytes = io.readfile(file, {encoding = "binary"})
    os.tryrm(file)
    if #bytes ~= count then
        raise("%s answered %d bytes for a range of %d; the server does not serve byte ranges", url, #bytes, count)
    end
    return bytes
end

local function zip_members(url)
    local tail = remote_tail(url, 65557)
    local eocd
    for at = #tail - 21, 1, -1 do
        if tail:sub(at, at + 3) == "PK\5\6" then
            eocd = at
            break
        end
    end
    if not eocd then
        raise("%s is not a zip archive", url)
    end
    local entries, directory_size, directory_offset = string.unpack("<I2I4I4", tail, eocd + 10)
    local locator = eocd - 20
    if locator >= 1 and tail:sub(locator, locator + 3) == "PK\6\7" then
        local zip64_offset = string.unpack("<I8", tail, locator + 8)
        local record = remote_range(url, zip64_offset, 56)
        entries, directory_size, directory_offset = string.unpack("<I8I8I8", record, 33)
    end
    local directory = remote_range(url, directory_offset, directory_size)
    local members, at = {}, 1
    for _ = 1, entries do
        if directory:sub(at, at + 3) ~= "PK\1\2" then
            raise("the central directory of %s is damaged", url)
        end
        local method, _, _, crc, compressed, uncompressed, name_length, extra_length, comment_length = string.unpack("<I2I2I2I4I4I4I2I2I2", directory, at + 10)
        local local_offset = string.unpack("<I4", directory, at + 42)
        local name = directory:sub(at + 46, at + 45 + name_length)
        local extra, cursor = directory:sub(at + 46 + name_length, at + 45 + name_length + extra_length), 1
        while cursor + 4 <= #extra do
            local id, size = string.unpack("<I2I2", extra, cursor)
            if id == 1 then
                local field = cursor + 4
                if uncompressed == 0xFFFFFFFF then uncompressed, field = string.unpack("<I8", extra, field) end
                if compressed == 0xFFFFFFFF then compressed, field = string.unpack("<I8", extra, field) end
                if local_offset == 0xFFFFFFFF then local_offset = string.unpack("<I8", extra, field) end
            end
            cursor = cursor + 4 + size
        end
        members[name] = {method = method, crc = crc, compressed = compressed, uncompressed = uncompressed, offset = local_offset}
        at = at + 46 + name_length + extra_length + comment_length
    end
    return members
end

-- A member's compressed bytes are fetched in pieces of opt.chunk bytes, each piece appended to the
-- part file on disk by cat, so the bytes never pass through Lua memory whatever the member's size.
-- A deflate member that does not inflate is downloaded again once (MEMBER_ATTEMPTS in all); then
-- the error names the file, the step and gzip's own words for the cause.
local MEMBER_ATTEMPTS = 2
local CHUNK = 64 * 1024 * 1024

-- Inflates the part file (deflate, wrapped in a gzip header and trailer built here) into output.
-- Returns nil on success, or gzip's cause when the stream is damaged.
local function inflate(part, member, output)
    local gzip = part .. ".gz"
    local errors = part .. ".err"
    local sink = io.open(gzip, "wb")
    sink:write("\31\139\8\0\0\0\0\0\0\3")
    sink:close()
    os.vrunv("sh", {"-c", "cat \"$1\" >> \"$2\"", "sh", part, gzip})
    os.tryrm(part)
    sink = io.open(gzip, "ab")
    sink:write(string.pack("<I4I4", member.crc, member.uncompressed & 0xFFFFFFFF))
    sink:close()
    local status = os.execv("sh", {"-c", "gzip -dc \"$1\" > \"$2\" 2> \"$3\"", "sh", gzip, output, errors}, {try = true})
    local cause = os.isfile(errors) and io.readfile(errors):trim() or ""
    os.tryrm(errors)
    os.tryrm(gzip)
    if status == 0 then
        return nil
    end
    os.tryrm(output)
    return cause ~= "" and cause or string.format("gzip exited with status %s", tostring(status))
end

function fetch_member(url, member, output, opt)
    opt = opt or {}
    local transfer = opt.transfer or download
    local chunk = opt.chunk or CHUNK
    local header = remote_range(url, member.offset, 30, opt)
    local name_length, extra_length = string.unpack("<I2I2", header, 27)
    local first = member.offset + 30 + name_length + extra_length
    local part = output .. ".part"
    if member.method ~= 0 and member.method ~= 8 then
        raise("%s stores %s with compression method %d, which is neither stored nor deflate", url, path.filename(output), member.method)
    end
    local cause
    for attempt = 1, MEMBER_ATTEMPTS do
        local piece = part .. ".piece"
        local done = os.isfile(part) and os.filesize(part) or 0
        if done > member.compressed then
            os.tryrm(part)
            done = 0
        end
        while done < member.compressed do
            local count = math.min(chunk, member.compressed - done)
            transfer(url, piece, {range = (first + done) .. "-" .. (first + done + count - 1)})
            if not os.isfile(piece) or os.filesize(piece) ~= count then
                raise("downloading %s from %s (step: download, at byte %d of %d) answered %d bytes for a range of %d",
                      path.filename(output), url, done, member.compressed, os.isfile(piece) and os.filesize(piece) or 0, count)
            end
            os.vrunv("sh", {"-c", "cat \"$1\" >> \"$2\" && rm -f \"$1\"", "sh", piece, part})
            done = done + count
            progress.show(math.floor(done * 100 / member.compressed), "${color.build.object}downloading %s", path.filename(output))
        end
        if member.method == 0 then
            os.mv(part, output)
            return
        end
        cause = inflate(part, member, output)
        if not cause then
            return
        end
        cprint("${color.warning}%s from %s did not inflate (attempt %d of %d):${clear} %s", path.filename(output), url, attempt, MEMBER_ATTEMPTS, cause)
    end
    raise("%s from %s could not be decompressed (step: inflate, after %d attempts; cause: %s)",
          path.filename(output), url, MEMBER_ATTEMPTS, cause)
end

local function plist_values(url, members, name, keypaths)
    if not members[name] then
        return nil
    end
    local file = scratch_file() .. ".plist"
    fetch_member(url, members[name], file)
    local values = {}
    for _, keypath in ipairs(keypaths) do
        local value = try { function () return os.iorunv("plutil", {"-extract", keypath, "raw", "-o", "-", file}) end }
        if value and value:trim() ~= "" then
            table.insert(values, value:trim())
        end
    end
    os.tryrm(file)
    return values
end

local function system_images(url, members)
    local images = plist_values(url, members, "BuildManifest.plist",
                                {"BuildIdentities.0.Manifest.Cryptex1,SystemOS.Info.Path", "BuildIdentities.0.Manifest.OS.Info.Path"})
    if images and #images > 0 then
        return images
    end
    images = plist_values(url, members, "Restore.plist", {"SystemRestoreImages.User"})
    if not images or #images == 0 then
        raise("the firmware at %s names its system image in neither BuildManifest.plist nor Restore.plist", url)
    end
    return images
end

local function filevault_key(firmware, image)
    local search = fetch_json(KEYS .. "?action=query&list=search&srnamespace=2304&format=json&srsearch=" ..
                              ("intitle:%s intitle:%s"):format(firmware.build, firmware.identifier):gsub(" ", "+"))
    for _, hit in ipairs(search.query and search.query.search or {}) do
        if hit.title:find(" " .. firmware.build .. " ", 1, true) and hit.title:find(firmware.identifier, 1, true) then
            local page = fetch_json(KEYS .. "?action=query&prop=revisions&rvprop=content&rvslots=main&format=json&titles=" .. hit.title:gsub(" ", "_"))
            for _, found in pairs(page.query.pages) do
                local content = found.revisions[1].slots.main["*"]
                local name = content:match("|%s*RootFS%s*=%s*([%w%-]+)")
                local key = content:match("|%s*RootFSKey%s*=%s*(%x+)")
                if name and key and image:startswith(name) then
                    return key
                end
            end
        end
    end
    raise("%s lists no key for %s of %s %s", KEYS, image, firmware.identifier, firmware.build)
end

local function plain_image(firmware, file)
    local handle = io.open(file, "rb")
    local magic = handle:read(8)
    handle:close()
    if magic == "encrcdsa" then
        local decrypted = file .. ".decrypted"
        os.vrunv(firmware.tool, {"filevault", file, filevault_key(firmware, path.filename(file)), decrypted})
        os.tryrm(file)
        return decrypted
    elseif magic:startswith("AEA1") then
        local key = os.iorunv(firmware.tool, {"aea-key", file}):trim()
        local decrypted = file:gsub("%.aea$", "")
        os.vrunv("aea", {"decrypt", "-i", file, "-o", decrypted, "-key-value", "base64:" .. key})
        os.tryrm(file)
        return decrypted
    end
    return file
end

local function copy_out(file, target)
    os.vrunv("ditto", {file, target})
end

local function copy_libraries(mount, destination, accept)
    local copied = 0
    for _, top in ipairs(LIBRARY_FOLDERS) do
        for _, file in ipairs(os.files(path.join(mount, top, "**"))) do
            if macho.is_macho(file) and (not accept or accept(file)) then
                local target = path.join(destination, path.relative(file, mount))
                os.mkdir(path.directory(target))
                copy_out(file, target)
                copied = copied + 1
            end
        end
    end
    return copied
end

local function cache_folder(mount)
    for _, root in ipairs(table.join({mount}, os.dirs(path.join(mount, "*")))) do
        if os.isdir(path.join(root, CACHE_FOLDER)) then
            return path.join(root, CACHE_FOLDER)
        end
    end
end

local function shared_library(file)
    local images = try {
        function ()
            return macho.images(macho.read(file))
        end,
        catch {
            function (errors)
                raise("%s: %s", file, tostring(errors))
            end
        }
    }
    for _, image in ipairs(images) do
        if image.identity then
            return true
        end
    end
    return false
end

local function empty_tree(folder)
    os.vrunv("chmod", {"-R", "u+w", folder})
    os.tryrm(folder)
    return not os.exists(folder)
end

local function place_tree(staging, folder)
    if os.exists(folder) and not empty_tree(folder) then
        raise("%s could not be cleared, so %s is not put in place and the store still holds what it held",
              folder, staging)
    end
    os.mv(staging, folder)
    if os.exists(staging) or not os.isdir(folder) then
        raise("cannot move %s into place at %s, so the store holds neither", staging, folder)
    end
end

-- Puts a staged tree at folder, under the lock of folder. When complete is given and says the folder
-- is complete already, it is kept and this copy is discarded; otherwise this copy replaces it. Either
-- way the placing is serialised, so two runs never move into one folder at once. Returns whether this
-- run placed its copy.
local function publish(staging, folder, complete)
    local placed = false
    exclusive.run(folder .. ".lock", "the tree at " .. folder, function ()
        if complete and complete(folder) then
            empty_tree(staging)
        else
            place_tree(staging, folder)
            placed = true
        end
    end)
    return placed
end

local function take_outside(root, folder, architectures)
    for _, architecture in ipairs(architectures) do
        local outside = dyld.outside_source(folder, architecture)
        local staging = workspace.fresh("outside-" .. path.filename(folder) .. "-" .. architecture)
        copy_libraries(root, staging, shared_library)
        publish(staging, outside)
    end
end

local function same_file(first, second)
    return os.filesize(first) == os.filesize(second) and hash.sha256(first) == hash.sha256(second)
end

function harvest(mount, release, firmware, architecture)
    local folder = path.join(dyld.root(), release)
    local caches = cache_folder(mount)
    local wanted = architecture and path.join(folder, "dyld_shared_cache_" .. architecture)
    if wanted and os.isfile(wanted) then
        local carried = caches and path.join(caches, path.filename(wanted))
        if not carried or not os.isfile(carried) then
            return nil, string.format("%s %s carries no %s", firmware.identifier, firmware.build, path.filename(wanted)), "absent"
        elseif not same_file(carried, wanted) then
            return nil, string.format("%s %s carries another %s than the one held for iOS %s (%s), which is kept",
                                      firmware.identifier, firmware.build, path.filename(wanted), release, wanted), "another"
        end
        firmware.carries_held = true
    end
    local found = {}
    for _, file in ipairs(caches and os.files(path.join(caches, "dyld_shared_cache_*")) or {}) do
        local name = path.filename(file)
        if not name:find("%.symbols$") and not name:find("%.map$") and not name:find("%.atlas$") then
            local held = path.join(folder, name)
            local taken = false
            if not os.isfile(held) then
                os.mkdir(folder)
                write_atomically(held, function (temporary) copy_out(file, temporary) end)
                taken = true
            elseif same_file(file, held) then
                taken = true
            end
            local cached = name:match("^dyld_shared_cache_([%w_]+)$")
            if taken and cached then
                write_atomically(held .. ".source", function (temporary) io.writefile(temporary, firmware.identifier .. " " .. firmware.build .. "\n") end)
                table.insert(found, cached)
            end
        end
    end
    take_outside(mount, folder, found)
    return found
end

local DETACH_ATTEMPTS = 5

local function detach_image(mount)
    local errors = nil
    for attempt = 1, DETACH_ATTEMPTS do
        local detached = false
        try {
            function ()
                os.vrunv("hdiutil", {"detach", mount})
                detached = true
            end,
            catch {
                function (raised)
                    errors = tostring(raised)
                end
            }
        }
        if detached then
            return
        end
        if attempt < DETACH_ATTEMPTS then
            print("the image at %s is busy, detach attempt %d of %d failed, retrying", mount, attempt, DETACH_ATTEMPTS)
            os.sleep(attempt * 500)
        end
    end
    raise("%s", errors)
end

local function mount_and_harvest(image, release, architecture, firmware)
    local mount = image .. ".mount"
    os.mkdir(mount)
    os.vrunv("hdiutil", {"attach", "-readonly", "-nobrowse", "-noverify", "-noautoopen", "-mountpoint", mount, image})
    local found, refused, kind, failure
    try {
        function ()
            found, refused, kind = harvest(mount, release, firmware, architecture)
            if refused then
                return
            end
            if #found == 0 and os.isdir(path.join(mount, LIBRARY_FOLDERS[1])) and not cache_folder(mount) then
                local copied = copy_libraries(mount, path.join(dyld.root(), release, "libraries_" .. architecture))
                if copied > 0 then
                    found = {architecture}
                end
            end
        end,
        catch {
            function (errors)
                failure = errors
            end
        },
        finally {
            function ()
                detach_image(mount)
                os.tryrm(mount)
            end
        }
    }
    if failure then
        raise(failure)
    end
    return found, refused, kind
end

local function held_candidates(architecture, release, firmwares, folder, held)
    local recorded = os.isfile(held .. ".source") and io.readfile(held .. ".source"):trim()
    local ordered, seen = {}, {}
    local function add(list)
        for _, firmware in ipairs(list) do
            local key = firmware.identifier .. " " .. firmware.build
            if firmware.version == release and not seen[key] and (not recorded or key == recorded) then
                seen[key] = true
                table.insert(ordered, firmware)
            end
        end
    end
    for _, file in ipairs(os.files(path.join(folder, "dyld_shared_cache_*"))) do
        local other = path.filename(file):match("^dyld_shared_cache_([%w_]+)$")
        if other and other ~= architecture and PLATFORMS[other] then
            local _, more = candidates(other, release)
            add(more)
        end
    end
    add(firmwares)
    return ordered
end

local function rootfs_folder(firmware)
    return path.join(home(), "firmware", "rootfs", firmware.identifier, firmware.version .. "_" .. firmware.build)
end

local function has_system(folder)
    return os.isfile(path.join(folder, "System", "Library", "CoreServices", "SystemVersion.plist"))
end

local function unpacked(firmware)
    local folder = rootfs_folder(firmware)
    return os.isfile(path.join(folder, "System", "Library", "CoreServices", "SystemVersion.plist")) and folder or nil
end

function fetch(architecture, minimum, opt)
    opt = opt or {}
    local release, firmwares = candidates(architecture, minimum)
    local folder = path.join(dyld.root(), release)
    local held = dyld.held_source(folder, architecture)
    if held and (os.isdir(held) or os.isdir(dyld.outside_source(folder, architecture))) then
        return held, release
    end
    if held then
        firmwares = held_candidates(architecture, release, firmwares, folder, held)
        for _, firmware in ipairs(firmwares) do
            local root = unpacked(firmware)
            local caches = root and cache_folder(root)
            local cache = caches and path.join(caches, path.filename(held))
            if cache and os.isfile(cache) and same_file(cache, held) then
                write_atomically(held .. ".source", function (temporary) io.writefile(temporary, firmware.identifier .. " " .. firmware.build .. "\n") end)
                cprint("${bright}taking the libraries of iOS %s for %s outside its shared cache${clear} from the root filesystem of %s %s", release, architecture, firmware.identifier, firmware.build)
                take_outside(root, folder, {architecture})
                return held, release
            end
        end
    end
    local tool = assert(opt.tool, "fetching firmware needs the revenant-firmware tool")
    local failures = {}
    local function failed(firmware, reason)
        table.insert(failures, firmware.identifier .. " " .. firmware.build .. ": " .. reason)
        cprint("${color.warning}%s %s did not yield the %s libraries of iOS %s:${clear} %s", firmware.identifier, firmware.build, architecture, release, reason)
    end
    for _, firmware in ipairs(firmwares) do
        local refusal, broken
        local work = workspace.fresh("firmware-" .. firmware.identifier .. "_" .. firmware.build)
        local ok = try {
            function ()
                firmware.tool = tool
                cprint("${bright}fetching iOS %s for %s from %s %s${clear} (%s)", release, architecture, firmware.identifier, firmware.build, firmware.url)
                cache.reserve(firmware.size or 0, "the iOS " .. release .. " firmware for " .. architecture)
                os.mkdir(work)
                local members = zip_members(firmware.url)
                local harvested = {}
                for _, name in ipairs(system_images(firmware.url, members)) do
                    if members[name] then
                        local file = path.join(work, path.filename(name))
                        if not os.isfile(file) then
                            fetch_member(firmware.url, members[name], file)
                        end
                        local image = plain_image(firmware, file)
                        local taken, refused, kind = mount_and_harvest(image, release, architecture, firmware)
                        os.tryrm(image)
                        if refused then
                            refusal = refused
                            if kind == "another" then
                                return false
                            end
                        end
                        table.join2(harvested, taken or {})
                        if table.contains(harvested, architecture) then
                            break
                        end
                    end
                end
                if refusal and not table.contains(harvested, architecture) then
                    return false
                end
                if not table.contains(harvested, architecture) then
                    raise("%s %s holds %s, not %s", firmware.identifier, firmware.build,
                          #harvested > 0 and table.concat(harvested, ", ") or "no shared cache or libraries", architecture)
                end
                return true
            end,
            catch {
                function (errors)
                    broken = tostring(errors)
                end
            },
            finally {
                function ()
                    os.tryrm(work)
                end
            }
        }
        if ok then
            return dyld.held_source(path.join(dyld.root(), release), architecture), release
        end
        failed(firmware, refusal or broken)
        if broken and firmware.carries_held then
            raise("%s %s carries the cache held for iOS %s and did not yield the %s libraries beside it:\n  %s",
                  firmware.identifier, firmware.build, release, architecture, table.concat(failures, "\n  "))
        end
    end
    raise("no firmware of iOS %s yielded the %s system libraries:\n  %s", release, architecture, table.concat(failures, "\n  "))
end

-- The libraries a build's imports are checked against, when they are held. A build never fetches
-- them: when they are missing, this stops at once, names what is missing and the command that fetches
-- it, and reads no network. Only that command (xmake firmware fetch) downloads.
function ensure(architecture, minimum)
    local command = string.format("xmake firmware --arch=%s fetch %s", architecture, minimum)
    local catalog = local_catalog()
    if not catalog then
        raise("the imports of this %s build are checked against the earliest iOS release of %s or later, and no firmware catalog is on disk at %s, so that release is not known; a build does not download it. Run `%s` once to fetch the catalog and the firmware",
              architecture, minimum, catalog_file(), command)
    end
    local release, firmwares = choose_release(catalog, architecture, minimum)
    if not release then
        raise("the firmware catalog at %s has no %s firmware of release %s or later; a build does not refresh it. Run `%s` to refresh it and fetch the firmware",
              catalog_file(), architecture, minimum, command)
    end
    local folder = path.join(dyld.root(), release)
    local held = dyld.held_source(folder, architecture)
    if held then
        return held, release
    end
    local first = firmwares[1]
    raise("the imports of this %s build are checked against the libraries of iOS %s, which are not under %s, and a build does not download them. Run `%s` to fetch them from Apple's firmware %s %s (%d MB; only its system image is downloaded)",
          architecture, release, folder, command, first.identifier, first.build, math.floor(first.size / 1048576))
end

function architecture(platform)
    return architecture_of(platform)
end

function catalog()
    if not os.isfile(catalog_file()) then
        heavy.provision(CATALOG_FILE, {only = {["catalog.json"] = true}})
    end
    local loaded = os.isfile(catalog_file()) and json.loadfile(catalog_file())
    if not loaded or table.concat(loaded.sources or {}, " ") ~= table.concat(sources(), " ") then
        loaded = refresh_catalog()
    end
    return loaded
end

function device_releases(identifier)
    local listed = catalog()
    for _, device in ipairs(listed.devices) do
        if device.identifier:lower() == identifier:lower() then
            return device
        end
    end
    local known = {}
    for _, device in ipairs(listed.devices) do
        table.insert(known, device.identifier)
    end
    raise("the firmware catalog knows no device %s; it knows %s", identifier, table.concat(known, ", "))
end

function device_firmware(identifier, minimum)
    local device = device_releases(identifier)
    local chosen
    for _, firmware in ipairs(device.firmwares) do
        if dyld.compare_versions(firmware.version, minimum) >= 0 and (not chosen or dyld.compare_versions(firmware.version, chosen.version) < 0) then
            chosen = firmware
        end
    end
    if not chosen then
        raise("%s has no firmware of release %s or later in the catalog", device.identifier, minimum)
    end
    return table.join(chosen, {identifier = device.identifier, platform = device.platform, architecture = architecture_of(device.platform)})
end

local function copy_tree(image, destination)
    local mount = image .. ".mount"
    os.mkdir(mount)
    os.vrunv("hdiutil", {"attach", "-readonly", "-nobrowse", "-noverify", "-noautoopen", "-mountpoint", mount, image})
    try {
        function ()
            os.mkdir(destination)
            os.vrunv("ditto", {mount, destination})
        end,
        finally {
            function ()
                detach_image(mount)
                os.tryrm(mount)
            end
        }
    }
end

function rootfs(identifier, minimum, opt)
    opt = opt or {}
    local firmware = device_firmware(identifier, minimum)
    heavy.provision(ROOTFS, {only = {[entry_of(firmware)] = true}})
    local folder = rootfs_folder(firmware)
    if os.isfile(path.join(folder, "System", "Library", "CoreServices", "SystemVersion.plist")) then
        return folder, firmware
    end
    firmware.tool = assert(opt.tool, "unpacking firmware needs the revenant-firmware tool")
    cprint("${bright}unpacking the root filesystem of %s %s (%s)${clear} from %s", firmware.identifier, firmware.version, firmware.build, firmware.url)
    cache.reserve(ROOTFS_EXPANSION * (firmware.size or 0), "the root filesystem of " .. firmware.identifier .. " " .. firmware.version)
    -- Both folders are made for this run alone; the finished tree is put in place under the lock of
    -- the release, and a copy that loses the race is discarded.
    local work = workspace.fresh("firmware-" .. firmware.identifier .. "_" .. firmware.build)
    local staging = workspace.fresh("rootfs-" .. firmware.identifier .. "_" .. firmware.build)
    local members = zip_members(firmware.url)
    local images = system_images(firmware.url, members)
    for index = #images, 1, -1 do
        local name = images[index]
        if members[name] then
            local file = path.join(work, path.filename(name))
            if not os.isfile(file) then
                fetch_member(firmware.url, members[name], file)
            end
            local image = plain_image(firmware, file)
            local destination = staging
            if index < #images then
                destination = path.join(staging, "System", "Cryptexes", "OS")
            end
            copy_tree(image, destination)
            os.tryrm(image)
        end
    end
    os.tryrm(work)
    if not has_system(staging) then
        raise("the system image of %s %s holds no System/Library/CoreServices/SystemVersion.plist", firmware.identifier, firmware.build)
    end
    publish(staging, folder, has_system)
    if not has_system(folder) then
        raise("the root filesystem of %s %s is not in place at %s after the move, so the store holds a tree nothing can read",
              firmware.identifier, firmware.build, folder)
    end
    return folder, firmware
end

local function kernelcache_folder(firmware)
    return path.join(home(), "firmware", "kernelcache", firmware.identifier, firmware.version .. "_" .. firmware.build)
end

local function kernelcache_image(firmware)
    local held = os.files(path.join(kernelcache_folder(firmware), "kernelcache.release.*"))
    if #held == 1 then
        return held[1]
    end
    local members = zip_members(firmware.url)
    local names = {}
    for name in pairs(members) do
        if name:match("^kernelcache%.release%.%w+$") then
            table.insert(names, name)
        end
    end
    if #names ~= 1 then
        raise("the firmware of %s %s holds %d kernelcache.release files, not one", firmware.identifier, firmware.build, #names)
    end
    local folder = kernelcache_folder(firmware)
    local file = path.join(folder, names[1])
    if not os.isfile(file) then
        cache.reserve(members[names[1]].uncompressed, "the kernelcache of " .. firmware.identifier .. " " .. firmware.version)
        os.mkdir(folder)
        fetch_member(firmware.url, members[names[1]], file)
    end
    return file
end

function kernelcache_keys_in(content, name)
    if content:match("|%s*Kernelcache%s*=%s*([%w%.]+)") ~= name then
        return nil
    end
    local key = content:match("|%s*KernelcacheKey%s*=%s*(%x+)")
    local iv = content:match("|%s*KernelcacheIV%s*=%s*(%x+)")
    if key and iv then
        return key, iv
    end
    return nil
end

local function kernelcache_keys(firmware, name)
    local search = fetch_json(KEYS .. "?action=query&list=search&srnamespace=2304&format=json&srsearch=" ..
                              ("intitle:%s intitle:%s"):format(firmware.build, firmware.identifier):gsub(" ", "+"))
    for _, hit in ipairs(search.query and search.query.search or {}) do
        if hit.title:find(" " .. firmware.build .. " ", 1, true) and hit.title:find(firmware.identifier, 1, true) then
            local page = fetch_json(KEYS .. "?action=query&prop=revisions&rvprop=content&rvslots=main&format=json&titles=" .. hit.title:gsub(" ", "_"))
            for _, found in pairs(page.query.pages) do
                local key, iv = kernelcache_keys_in(found.revisions[1].slots.main["*"], name)
                if key then
                    return key, iv
                end
            end
        end
    end
    raise("%s lists no key for %s of %s %s", KEYS, name, firmware.identifier, firmware.build)
end

function decode_kernelcache(image, key, iv, output)
    local payload, size = img3.data(io.readfile(image, {encoding = "binary"}))
    local container = img3.decrypt(payload, key, iv):sub(1, size)
    if container:sub(1, 8) ~= "complzss" then
        raise("%s decrypts to bytes that start %q and not complzss, so the published key or IV does not fit it",
              image, container:sub(1, 8))
    end
    local bytes = complzss.unwrap(container)
    local partial = output .. ".partial." .. hash.uuid()
    io.writefile(partial, bytes, {encoding = "binary"})
    if not macho.is_macho(partial) then
        os.tryrm(partial)
        raise("%s decodes to bytes that are not a Mach-O file", image)
    end
    os.mv(partial, output)
end

function kernelcache(identifier, minimum)
    local firmware = device_firmware(identifier, minimum)
    heavy.provision(KERNELCACHE, {only = {[entry_of(firmware)] = true}})
    local kernel = path.join(kernelcache_folder(firmware), "kernel.macho")
    if os.isfile(kernel) then
        return kernel, firmware
    end
    local image = kernelcache_image(firmware)
    local key, iv = kernelcache_keys(firmware, path.filename(image))
    cprint("${bright}decrypting and decompressing${clear} %s of %s %s", path.filename(image), firmware.identifier, firmware.build)
    decode_kernelcache(image, key, iv, kernel)
    return kernel, firmware
end
