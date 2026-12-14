-- The compilation of one Metal library, in the place of the metal and metallib which rules_apple runs from Xcode, and
-- the translation of what it compiled into what the Metal port loads.
--
-- `xmake lua compile_metal.lua --metal PROGRAM --metallib PROGRAM --air2es PROGRAM [--expect-refusal FUNCTION]...
-- LIBRARY FOLDER OPTION... -- INPUT...`, as the Metal action of a build runs it. LIBRARY is the metallib to write and FOLDER the GLSL ES folder to
-- write for it, which the port looks for at `<library>.es2`. The options are the compiler's, and the inputs are the
-- .metal files of the library and the headers they include. A function which air2es refuses fails the action, unless the
-- build expects its refusal; an expected refusal which does not happen fails it too.

-- One target for every application, whatever iOS it is built for: the AIR is never run on a device, which runs the
-- GLSL ES. It is only what air2es reads, so the toolchain chooses its form. ios12.0 is the earliest target whose
-- sampler records (MDSZ) air2es reads, the one its sampler table and its corpus were measured with; it refuses what
-- ios6.0 and ios8.0 write.
local TARGET = "air64-apple-ios12.0"

local TOOLS = {"--metal", "--metallib", "--air2es"}

local function parsed(arguments)
    local values = {options = {}, inputs = {}, expected = {}}
    local index = 1
    while index <= #arguments do
        if table.contains(TOOLS, arguments[index]) then
            values[arguments[index]:sub(3)] = arguments[index + 1]
        elseif arguments[index] == "--expect-refusal" then
            table.insert(values.expected, arguments[index + 1])
        else
            break
        end
        index = index + 2
    end
    values.library, values.folder = arguments[index], arguments[index + 1]
    index = index + 2
    while index <= #arguments and arguments[index] ~= "--" do
        table.insert(values.options, arguments[index])
        index = index + 1
    end
    for position = index + 1, #arguments do
        table.insert(values.inputs, arguments[position])
    end
    if not values.library or not values.folder or index > #arguments then
        raise("compile_metal takes the tools, a library, its folder, the compiler's options, `--` and the sources")
    end
    return values
end

local function check_tools(values)
    for _, option in ipairs(TOOLS) do
        local program = values[option:sub(3)]
        if not program or program == "" then
            raise("the repository was written without the Metal toolchain: set REVENANT_METAL_TOOLCHAIN_DMG to the " ..
                  "exported MetalToolchain .dmg and run `xmake bazel-toolchain` again")
        end
        if not os.isfile(program) then
            raise("%s is not there; run `xmake bazel-toolchain` again", program)
        end
    end
end

local function check_options(options)
    for _, option in ipairs(options) do
        if option == "-target" or option:startswith("-target=") or option:startswith("--target") or
           option:find("^%-%-?m[%w%-]*version%-min") then
            raise("%s: the Metal target is %s for every application, and a build does not change it", option, TARGET)
        end
    end
end

-- air2es writes one line for each function, `<library>: OK <name> <stage>` or `<library>: REFUSED <name>: <reason>`.
-- It exits with 1 when it translated none, after its last line says so, which is no failure when every refusal is
-- expected.
local function translate(air2es, library, folder, work, expected)
    local out, errors = path.join(work, "air2es.out"), path.join(work, "air2es.err")
    local status = os.execv(air2es, {library, folder}, {try = true, stdout = out, stderr = errors})
    local listed = {}
    for _, name in ipairs(expected) do
        listed[name] = true
    end
    local output = io.readfile(out)
    local refused, translated, unexpected = {}, {}, {}
    for line in output:gmatch("[^\n]+") do
        local name = line:match(": REFUSED (.-): ")
        if name then
            refused[name] = true
            if listed[name] then
                print("%s", "expected refusal: " .. line)
            else
                table.insert(unexpected, line)
            end
        else
            name = line:match(": OK (%S+) %a+$")
            if name then
                translated[name] = true
            end
        end
    end
    if #unexpected > 0 then
        raise("air2es refuses %d function(s) of %s, which the Metal port could not run:\n%s", #unexpected, library,
              table.concat(unexpected, "\n"))
    end
    local none_translated = not table.empty(refused) and output:find(": 0 function(s) written to ", 1, true)
    if status ~= 0 and not none_translated then
        raise("air2es failed for %s with %s:\n%s", library, tostring(status), io.readfile(errors))
    end
    local stale = {}
    for _, name in ipairs(expected) do
        if translated[name] then
            table.insert(stale, name .. ": air2es translates it")
        elseif not refused[name] then
            table.insert(stale, name .. ": the library has no such function")
        end
    end
    if #stale > 0 then
        raise("%s: the build expects refusals which do not happen; take them out of its list:\n%s", library,
              table.concat(stale, "\n"))
    end
end

function main(...)
    local values = parsed({...})
    check_tools(values)
    check_options(values.options)
    -- What the compiler caches and its temporary files stay inside the action, in a folder which goes with it.
    local work = path.absolute(values.library .. ".work")
    os.tryrm(work)
    os.mkdir(work)
    local environment = {envs = {TMPDIR = work}}
    local compiled = {}
    -- Relative paths, which the compiler records in what it writes: they are alike on every machine.
    for index, input in ipairs(values.inputs) do
        if path.extension(input) == ".metal" then
            local air = path.join(path.relative(work), tostring(index) .. "-" .. path.basename(input) .. ".air")
            os.vrunv(values.metal, table.join({"-c", "-target", TARGET,
                                               "-fmodules-cache-path=" .. path.join(work, "modules")},
                                              values.options, {input, "-o", air}), environment)
            table.insert(compiled, air)
        end
    end
    if #compiled == 0 then
        raise("%s has no .metal source", values.library)
    end
    os.vrunv(values.metallib, table.join({"-o", values.library}, compiled), environment)
    translate(values.air2es, values.library, values.folder, work, values.expected)
    os.rm(work)
end
