local root = path.absolute(path.directory(os.scriptdir()))

local layout = {
    top = {"AGENTS.md", "README.md", "CONTRIBUTING.md", "SECURITY.md", "LICENSES", "REUSE.toml",
           "xmake.lua", "xmakew", "tools", "docs", "toolchain", "packages", "addons", "emulator", "neon", "recompiler",
           "agent-skills", "frameworks", ".claude", ".claude-plugin",".editorconfig", ".gitattributes",
           ".gitignore"},
    component = {"xmake.lua", "README.md", "LICENSE", "src", "include", "tests", "examples", "tools"},
    plugin = {"README.md", "tests", ".claude-plugin", "skills", "LICENSE", "THIRD-PARTY.md"},
    docs = {"README.md", "tutorials", "guides", "reference", "explanation"},
    agentfiles = {"AGENTS.md", "CLAUDE.md", ".claude", ".agents"},
    addon = {"addon.lua", "includes", "modules", "plugins", "rules", "toolchains"}
}

local addon = {
    plugins = {depth = 4, files = {"xmake.lua", "main.lua"}},
    rules = {depth = 4, files = {"xmake.lua"}},
    toolchains = {depth = 4, files = {"xmake.lua"}},
    includes = {depth = 4, files = {"xmake.lua"}}
}

local COMPONENTS = {"frameworks", "toolchain", "emulator", "recompiler", "agent-skills"}

local UNCONVERTED = {"webkit-engine"}

-- Recipes which install from a file the user names, as nothing may download it: they have no url to give.
local FROM_THE_USER = {"metal-toolchain"}

-- the checks that name the addon mechanism to find it are not uses of it
local ADDON_CHECK_EXEMPT = {["tools/layout.lua"] = true, ["toolchain/tests/addon/llvm_inputs_test.lua"] = true}
-- libc++ packaging and the Swift runtime sharing are the platform's decision: only this include sets them
local PLATFORM_EXEMPT = {["toolchain/includes/apple-ios/xmake.lua"] = true, ["tools/layout.lua"] = true}
local ADDON_PATH = '"toolchain", "' .. "modules" .. '"'

local REACHING = {"swift-runtime"}

local function set_of(list)
    local set = {}
    for _, name in ipairs(list) do
        set[name] = true
    end
    return set
end

local function thin_wrapper(text)
    if text:find('apple.wrapper', 1, true) then
        return true
    end
    return text:find('includes(\\"', 1, true) ~= nil and text:find('"install"', 1, true) ~= nil
end

local function reaches_into_component(text)
    for line in text:gmatch("[^\n]+") do
        if line:find('".."', 1, true) then
            for _, component in ipairs(COMPONENTS) do
                if line:find('"' .. component .. '"', 1, true) then
                    return true
                end
            end
        end
    end
    return false
end

local function has(list, name)
    for _, entry in ipairs(list) do
        if entry == name then
            return true
        end
    end
    return false
end

local function addon_fault(parts, first)
    local kind, last = parts[first], parts[#parts]
    if kind == "addon.lua" then
        return #parts > first and "addon.lua is a file" or nil
    elseif kind == "modules" then
        if not last:endswith(".lua") then
            return "modules/ holds Lua files only"
        end
    elseif kind == "includes" and #parts == first + 1 and last == "revenant.lua" then
        -- the in-tree include every project loads for the toolchain: toolchain/includes/revenant.lua
        return nil
    else
        local shape = addon[kind]
        if #parts ~= shape.depth or not has(shape.files, last) then
            return kind .. " folders hold " .. table.concat(shape.files, " and ") .. " only"
        end
    end
end

local function patches_fault(parts)
    if not parts[#parts]:endswith(".patch") then
        return "patches/ holds .patch files only"
    end
end

local function port_fault(parts)
    local name = parts[#parts]
    if #parts ~= 5 then
        return "port/ holds files, not folders: the sources a package builds are in their component's src/"
    elseif name == "project.lua" or name == "config.h" or name:endswith(".lua") or name:endswith(".exp") then
        return nil
    end
    return "port/ holds build files only (project.lua, config.h, generated Lua and .exp lists): the sources a package builds are in their component's src/"
end

local function recipe_fault(parts)
    local kind = parts[1]
    if #parts < 3 then
        return kind .. " holds one folder per recipe, under the first letter of its name"
    elseif #parts[2] ~= 1 or parts[2] ~= parts[3]:sub(1, 1) then
        return kind .. " folders are named <first letter>/<name>"
    elseif kind == "addons" then
        if #parts ~= 4 or parts[4] ~= "xmake.lua" then
            return "addons/<letter>/<name> holds xmake.lua only"
        end
        return nil
    elseif #parts == 4 and parts[4] == "xmake.lua" then
        return nil
    elseif #parts > 4 and parts[4] == "patches" then
        return patches_fault(parts)
    elseif #parts > 4 and parts[4] == "port" then
        return port_fault(parts)
    end
    return "packages/<letter>/<name> holds xmake.lua, patches/ and port/ only"
end

function main()
    local allowed = {}
    for name, list in pairs(layout) do
        allowed[name] = {}
        for _, entry in ipairs(list) do
            allowed[name][entry] = true
        end
    end
    local errors = {}
    local function wrong(file, why)
        table.insert(errors, file .. ": " .. why)
    end
    local files = os.iorunv("git", {"-C", root, "-c", "core.quotepath=false", "ls-files"})
    -- Home folders, mounted volumes and temporary folders of a machine; the CI logs kept as test data hold the runner's,
    -- and this file holds the patterns.
    local grep = {"-C", root, "-c", "core.quotepath=false", "grep", "-n", "-I", "-E",
        "-e", "(~|\\$HOME|\\$\\{HOME\\})\"?/(Git|Downloads|Desktop)/", "-e", "(^|[^A-Za-z])/Volumes/[A-Za-z]",
        "-e", "/Users/[A-Za-z]", "-e", "/var/folders/", "--", ".", ":(exclude)tools/ci/data", ":(exclude)tools/layout.lua"}
    local listing = os.tmpfile()
    local status = os.execv("git", grep, {try = true, stdout = listing})
    if status ~= 0 and status ~= 1 then
        raise("git grep for paths of this machine failed with %d", status)
    end
    for line in io.readfile(listing):gmatch("[^\n]+") do
        local file, number = line:match("^([^:]+):(%d+):")
        wrong(file .. ":" .. number, "names a path of this machine: name the upstream and its version, or a path inside the repository")
    end
    os.rm(listing)
    local launcher = io.readfile(path.join(root, "xmakew"))
    if launcher:find("LC_COLLATE", 1, true) then
        wrong("xmakew", "pins a collation: the build hash sorts by byte (xmake patch 0025), so no locale may be needed to compute a key")
    end
    local indexed = {}
    local index = io.readfile(path.join(root, "docs", "README.md"))
    for target in index:gmatch("%]%((.-)%)") do
        local destination = target:match("^<([^>]+)>") or target:match("^(%S+)")
        if destination and destination:endswith(".md") and not destination:match("^%a[%w+.-]*:") and not destination:match("^//") then
            local resolved = path.normalize(path.join(root, "docs", destination))
            indexed[path.relative(resolved, root)] = true
        end
    end
    local present = {}
    local folders = {}
    local recipes = {}
    local has_inputs = {}
    for file in files:gmatch("[^\n]+") do
        present[file] = true
        local parts = path.split(file)
        if parts[1] == "packages" and #parts > 4 and (parts[4] == "patches" or parts[4] == "port") then
            has_inputs[parts[1] .. "/" .. parts[2] .. "/" .. parts[3]] = true
        end
        if file:match("^frameworks/[^/]+/tools/lib/tree%.lua$") then
            local text = io.readfile(path.join(root, file))
            if not text:find('"member"', 1, true) then
                wrong(file, "a member's tree helper binds the shared helpers from member, not its own copy")
            end
            if text:find("function arguments(", 1, true) and not text:find("return shared.arguments(", 1, true) then
                wrong(file, "the argument parser is defined once, in toolchain/modules/member.lua; a member delegates to it")
            end
        end
        if file:endswith(".md") then
            local text = io.readfile(path.join(root, file))
            for target in text:gmatch("%]%((.-)%)") do
                local destination = target:match("^<([^>]+)>") or target:match("^(%S+)")
                if destination and not destination:match("^%a[%w+.-]*:") and not destination:match("^//") then
                    local relative = destination:match("^([^#]*)")
                    local linked = relative ~= "" and path.normalize(path.join(root, path.directory(file), relative)) or path.join(root, file)
                    if linked ~= root and not linked:startswith(root .. "/") then
                        wrong(file, "links outside the repository: " .. destination)
                    elseif not os.isfile(linked) and not os.isdir(linked) then
                        wrong(file, "broken local link: " .. destination)
                    end
                end
            end
            if parts[1] == "docs" and file ~= "docs/README.md" and not indexed[file] then
                wrong(file, "is missing from docs/README.md")
            end
        end
        if file:lower():find("telegram", 1, true) then
            wrong(file, "the test app's source is not in the repository: see docs/explanation/platform.md")
        end
        if file:endswith(".py") then
            wrong(file, "Lua only: the repository has no Python")
        elseif file:endswith(".sh") or parts[#parts] == "Makefile" then
            wrong(file, "one entry point, ./xmakew: no shell scripts or Makefiles")
        end
        if file:endswith(".lua") and parts[1] ~= "toolchain" and io.readfile(path.join(root, file)):find(ADDON_PATH, 1, true) then
            wrong(file, "reaches the addon's modules by path: import them as <module>")
        end
        if file:endswith(".lua") and not ADDON_CHECK_EXEMPT[file] and (io.readfile(path.join(root, file)):find("@addon", 1, true) or io.readfile(path.join(root, file)):find("add_addons", 1, true)) then
            wrong(file, "names the addon mechanism that #261 removed: include toolchain/includes/revenant.lua and import modules by their name")
        end
        if file:endswith(".lua") and not PLATFORM_EXEMPT[file] then
            local lines = io.readfile(path.join(root, file)):split("\n")
            for index = 1, #lines do
                -- one call: the line, and the next one only when this line continues its arguments
                local window = {lines[index]}
                if lines[index]:match(",%s*$") and lines[index + 1] then
                    table.insert(window, lines[index + 1])
                end
                local near = table.concat(window, "\n")
                local named = near:find('swift%-runtime"') or near:find('libcxx"')
                local configured = near:find("configs%s*=%s*{[^}]*packaged%s*=") or near:find("configs%s*=%s*{[^}]*shared%s*=")
                if named and configured then
                    wrong(file, "sets libc++ packaging or the Swift runtime's sharing outside toolchain/includes/apple-ios: the platform decides both, so include that file (every apple-ios project does) and give the requirement no such config")
                    break
                end
            end
        end
        local handle = io.open(path.join(root, file), "rb")
        if handle then
            local head = handle:read(2)
            handle:close()
            if head == "#!" and file ~= "xmakew" and not file:match("/DEBIAN/[%w_-]+$") then
                wrong(file, "is a script: the one entry point is ./xmakew, and only the Debian maintainer scripts run beside it (see AGENTS.md)")
            end
        end
        local component
        if parts[1] == "frameworks" then
            component = #parts > 2 and 2 or nil
        elseif parts[1] == "toolchain" or parts[1] == "emulator" or parts[1] == "recompiler" or parts[1] == "agent-skills" then
            component = 1
        end
        local members, listed = allowed.component, layout.component
        if parts[1] == "agent-skills" then
            members, listed = allowed.plugin, layout.plugin
        end
        for i = 2, #parts do
            if allowed.agentfiles[parts[i]] then
                wrong(file, "agent files live only at the top")
            end
        end
        if not allowed.top[parts[1]] then
            wrong(file, "not part of the top layout")
        elseif parts[1] == "frameworks" and #parts == 2 then
            wrong(file, "frameworks/ holds framework folders only")
        elseif parts[1] == "packages" or parts[1] == "addons" then
            local why = recipe_fault(parts)
            if why then
                wrong(file, why)
            end
            if #parts >= 3 then
                recipes[parts[1] .. "/" .. parts[2] .. "/" .. parts[3]] = true
            end
        elseif (parts[1] == "toolchain" and allowed.addon[parts[2]]) or addon[parts[1]] then
            local first = parts[1] == "toolchain" and 2 or 1
            local shape = addon[parts[first]]
            if shape and #parts >= shape.depth then
                folders[table.concat(parts, "/", 1, shape.depth - 1)] = shape.files
            end
            local why = addon_fault(parts, first)
            if why then
                wrong(file, why)
            end
        elseif component and #parts > component and not members[parts[component + 1]] then
            wrong(file, "a component holds only " .. table.concat(listed, ", "))
        elseif parts[1] == "docs" and not allowed.docs[parts[2]] then
            wrong(file, "docs/ holds only " .. table.concat(layout.docs, ", "))
        end
    end
    for _, folder in ipairs(table.orderkeys(folders)) do
        for _, name in ipairs(folders[folder]) do
            if not present[folder .. "/" .. name] then
                wrong(folder, "has no " .. name)
            end
        end
    end
    local unconverted, reaching, from_the_user = set_of(UNCONVERTED), set_of(REACHING), set_of(FROM_THE_USER)
    for _, recipe in ipairs(table.orderkeys(recipes)) do
        if not present[recipe .. "/xmake.lua"] then
            wrong(recipe, "has no xmake.lua")
        else
            local name = path.filename(recipe)
            local text = io.readfile(path.join(root, recipe, "xmake.lua"))
            -- A recipe whose patches/ or port/ can change its package must give the package a digest config, so a
            -- changed patch or port file is a different install (see toolchain/modules/digest.lua).
            if has_inputs[recipe] and not (text:find('path.join(os.scriptdir(), "port", "digest.lua")', 1, true)
                and text:find("readonly = true", 1, true)) then
                wrong(recipe, "has patches/ or port/ but no digest config: include port/digest.lua and add a readonly sources or digest config with its variable")
            end
            if text:find("add_urls", 1, true) then
                if from_the_user[name] then
                    wrong(recipe, "has a url, so it is not listed in FROM_THE_USER any more: remove it from the list")
                end
                if unconverted[name] then
                    wrong(recipe, "has a url, so it is not listed in UNCONVERTED any more: remove it from the list")
                end
                local into = reaches_into_component(text)
                if into and not reaching[name] then
                    wrong(recipe, "reaches into a component folder by a relative path: a component's sources are built through the build graph, not a path into its folder")
                elseif reaching[name] and not into then
                    wrong(recipe, "no longer reaches into a component folder: remove it from REACHING")
                end
            elseif text:find("local bundles = {", 1, true) then
                -- the official release bundles, pinned by sha256 in the recipe's bundles table, downloaded by xmakew
            elseif thin_wrapper(text) then
                if unconverted[name] then
                    wrong(recipe, "is a thin wrapper of its component now: remove it from UNCONVERTED")
                end
            elseif not unconverted[name] and not from_the_user[name] then
                wrong(recipe, "has no url and is not a thin wrapper: it generates a project that includes one component and installs its targets, and holds no sources of its own")
            end
        end
    end
    for _, line in ipairs(errors) do
        print(line)
    end
    assert(#errors == 0, #errors .. " paths break the layout of AGENTS.md")
end
