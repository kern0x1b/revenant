-- The compilation of one Metal library, in the place of the metal and metallib which rules_apple runs from Xcode, and
-- the translation of what it compiled into what the Metal port loads.
--
-- `xmake lua compile_metal.lua --metal PROGRAM --metallib PROGRAM --air2es PROGRAM LIBRARY FOLDER OPTION... --
-- INPUT...`, as the Metal action of a build runs it. LIBRARY is the metallib to write and FOLDER the GLSL ES folder to
-- write for it, which the port looks for at `<library>.es2`. The options are the compiler's, and the inputs are the
-- .metal files of the library and the headers they include. A function which air2es refuses fails the action.

-- One target for every application, whatever iOS it is built for: the AIR is never run on a device, which runs the
-- GLSL ES. It is only what air2es reads, so the toolchain chooses its form. ios12.0 is the earliest target whose
-- sampler records (MDSZ) air2es reads, the one its sampler table and its corpus were measured with; it refuses what
-- ios6.0 and ios8.0 write.
local TARGET = "air64-apple-ios12.0"

local TOOLS = {"--metal", "--metallib", "--air2es"}

local function parsed(arguments)
    local values = {options = {}, inputs = {}}
    local index = 1
    while index <= #arguments and table.contains(TOOLS, arguments[index]) do
        values[arguments[index]:sub(3)] = arguments[index + 1]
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

local function translate(air2es, library, folder, work)
    local out, errors = path.join(work, "air2es.out"), path.join(work, "air2es.err")
    local status = os.execv(air2es, {library, folder}, {try = true, stdout = out, stderr = errors})
    local refused = {}
    for line in io.readfile(out):gmatch("[^\n]+") do
        if line:find(": REFUSED ", 1, true) then
            table.insert(refused, line)
        end
    end
    if #refused > 0 then
        raise("air2es refuses %d function(s) of %s, which the Metal port could not run:\n%s", #refused, library,
              table.concat(refused, "\n"))
    end
    if status ~= 0 then
        raise("air2es failed for %s with %s:\n%s", library, tostring(status), io.readfile(errors))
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
    translate(values.air2es, values.library, values.folder, work)
    os.rm(work)
end
