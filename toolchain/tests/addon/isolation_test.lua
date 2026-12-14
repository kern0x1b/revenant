local PRODUCTS = {Backports = true, SwiftUI = true, WebKit = true, ReactNative = true}
local SELF = "toolchain/tests/addon/isolation_test.lua"

local ALLOWED = {}

local function literals(source)
    local found = {}
    local position = 1
    while true do
        local start = source:find("[%-\"'%[%a_]", position)
        if not start then
            break
        end
        local character = source:sub(start, start)
        if source:sub(start, start + 1) == "--" then
            local level = source:match("^%[(=*)%[", start + 2)
            if level then
                local _, closing = source:find("]" .. level .. "]", start + 4 + #level, true)
                position = (closing or #source) + 1
            else
                position = (source:find("\n", start, true) or #source) + 1
            end
        elseif character == "\"" or character == "'" then
            local index = start + 1
            local finish
            while true do
                local hit = source:find("[\\\n" .. character .. "]", index)
                if not hit then
                    break
                end
                local hitchar = source:sub(hit, hit)
                if hitchar == "\\" then
                    index = hit + 2
                elseif hitchar == "\n" then
                    break
                else
                    finish = hit
                    break
                end
            end
            if finish then
                table.insert(found, {value = (source:sub(start + 1, finish - 1):gsub("\\(.)", "%1")), tail = source:sub(finish + 1, finish + 60)})
                position = finish + 1
            else
                position = start + 1
            end
        elseif character == "[" then
            local level = source:match("^%[(=*)%[", start)
            if level then
                local body = start + 2 + #level
                local _, closing = source:find("]" .. level .. "]", body, true)
                table.insert(found, {value = source:sub(body, (closing or #source + 1) - 1), tail = ""})
                position = (closing or #source) + 1
            else
                position = start + 1
            end
        else
            local name = source:match("^[%a_][%w_]*", start)
            if name then
                if PRODUCTS[name] then
                    table.insert(found, {value = name, tail = ""})
                end
                position = start + #name
            else
                position = start + 1
            end
        end
    end
    return found
end

local function crosses(scope, literal)
    local value = literal.value
    if scope == "frameworks" and value == "packages" and (literal.tail:match("^%s*,%s*[\"']%l[\"']") or literal.tail:match("^%s*,%s*[%w_%.:]+:sub%(%s*1%s*,%s*1%s*%)")) then
        return value
    end
    local spaced = value:find("%s") ~= nil
    for token in value:gmatch("%S+") do
        if not spaced or token:find("/", 1, true) then
            local words = {}
            for word in token:gmatch("[^/]+") do
                table.insert(words, word)
            end
            for index, word in ipairs(words) do
                local base = word:match("^[^%.]+")
                if scope == "toolchain" then
                    if word == "frameworks" or PRODUCTS[base] then
                        return token
                    end
                elseif word == "toolchain" or (word == "packages" and (words[index + 1] and (words[index + 1]:match("^%l$") or words[index + 1]:match("^<")) or not words[index + 1] and token:sub(-1) == "/")) then
                    return token
                end
            end
        end
    end
    return nil
end

function failures()
    local found = {}
    local root = os.projectdir()
    local actual = {}
    local allowed = {}
    local keys = {}
    for _, entry in ipairs(ALLOWED) do
        allowed[entry] = (allowed[entry] or 0) + 1
    end
    for _, scope in ipairs({"toolchain", "frameworks"}) do
        for _, file in ipairs(os.files(path.join(root, scope, "**.lua"))) do
            local relative = path.relative(file, root)
            if relative ~= SELF then
                for _, literal in ipairs(literals(io.readfile(file))) do
                    local token = crosses(scope, literal)
                    if token then
                        local key = relative .. "|" .. token
                        actual[key] = (actual[key] or 0) + 1
                    end
                end
            end
        end
    end
    for key in pairs(actual) do
        keys[key] = true
    end
    for key in pairs(allowed) do
        keys[key] = true
    end
    local sorted = {}
    for key in pairs(keys) do
        table.insert(sorted, key)
    end
    table.sort(sorted)
    for _, key in ipairs(sorted) do
        local relative, value = key:match("^(.-)|(.*)$")
        local seen = actual[key] or 0
        local listed = allowed[key] or 0
        if seen > listed then
            table.insert(found, string.format("%s reaches another product through %q, %d time(s), and the allow-list has %d: a product takes another only through its released interface, never its folder or its packages", relative, value, seen, listed))
        elseif seen < listed then
            table.insert(found, string.format("%s: the allow-list has %q %d time(s) but the code reaches the other product there %d time(s): delete the entry", relative, value, listed, seen))
        end
    end
    return found
end
