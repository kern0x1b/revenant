local byteorder = import("byteorder", {rootdir = path.join(os.scriptdir(), ".."), anonymous = true})

local FOLDER = path.join(os.scriptdir(), "..", "..", "..", "src", "swift-runtime", "reads")
local RECORD = "REVENANT_RUNTIME_READS_RECORD"

function record_variable()
    return RECORD
end

function recording()
    local folder = os.getenv(RECORD)
    return folder ~= nil and folder ~= ""
end

function headers_file()
    return path.join(FOLDER, "lowered-reads.txt")
end

function lookups_file()
    return path.join(FOLDER, "swift-overlay-reads.txt")
end

local function lines_of(file)
    local found = {}
    if os.isfile(file) then
        for line in io.lines(file) do
            if line ~= "" then
                table.insert(found, line)
            end
        end
    end
    return found
end

function headers()
    return lines_of(headers_file())
end

function allowed_headers()
    local allowed = {}
    for _, relative in ipairs(headers()) do
        allowed[relative] = true
    end
    return allowed
end

function lookups()
    return lines_of(lookups_file())
end

function lookup_check(keys)
    local listed = keys or lookups()
    local allowed = {}
    for _, key in ipairs(listed) do
        allowed[key] = true
    end
    local record = recording() and os.getenv(RECORD) or nil
    local seen = {}
    local check = {}
    function check.note(key)
        if not seen[key] then
            seen[key] = true
            if not allowed[key] and not record then
                raise("the Swift overlay lowering looks up %s, which %s does not list: run the runtime build once with %s=<folder>, copy swift-overlay-reads.txt from it", key, lookups_file(), RECORD)
            end
        end
    end
    function check.finish(complete)
        if record then
            local recorded = table.orderkeys(seen)
            byteorder.sort(recorded)
            os.mkdir(record)
            io.writefile(path.join(record, "swift-overlay-reads.txt"), table.concat(recorded, "\n") .. "\n")
            print("recorded %d Swift overlay lookups in %s; this install was not checked: build it again without %s", #recorded, path.join(record, "swift-overlay-reads.txt"), RECORD)
            return
        end
        if complete then
            local unused = {}
            for _, key in ipairs(listed) do
                if not seen[key] then
                    table.insert(unused, key)
                end
            end
            if #unused > 0 then
                raise("%s lists %d lookups this build never made (the first is %s), so the list holds answers that nothing reads: record the lookups again with %s=<folder> and copy swift-overlay-reads.txt from it",
                      lookups_file(), #unused, unused[1], RECORD)
            end
        end
    end
    return check
end
