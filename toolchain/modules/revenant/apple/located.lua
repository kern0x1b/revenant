local TOOLS = {
    ld64 = {tool = {"bin", "ld"}, used = "the -fuse-ld= of every armv7 link"},
    llvm = {tool = {"bin", "clang"}, used = "the compiler of every target"}
}

import("core.project.project")

function strip_program()
    local package = project.required_package("strip")
    local program = package and path.join(package:installdir({readonly = true}), "bin", "strip")
    if not program or not os.isfile(program) then
        raise("the cctools-strip package is required but has no strip in its install folder in this configuration: configure again, so xmake installs it")
    end
    return program
end

local function explanation(name, version, program, used)
    return string.format("the %s %s package is required, but %s does not exist, so the apple-ios toolchain has no tool for %s. "
                         .. "Either this cache does not hold the build of it that this checkout asks for (its key covers the recipe and its patches, "
                         .. "so a cache made before a change to them holds the older key only), or it was registered without being located (--require=n). "
                         .. "Install it first, by a configure that installs requirements, and configure again",
                         name, version, program, used)
end

local function resolve(toolchain, required, strict)
    local found, absent = {}, {}
    for _, name in ipairs({"ld64", "llvm"}) do
        local package = required[name]
        local version = toolchain:config(name)
        if package and version then
            local program = path.join(package:installdir({readonly = true}), TOOLS[name].tool[1], TOOLS[name].tool[2])
            if os.isfile(program) then
                found[name] = program
            else
                absent[name] = version
                if strict then
                    raise("%s", explanation(name, version, program, TOOLS[name].used))
                end
            end
        end
    end
    return found, absent
end

function check_tools(toolchain, required)
    return resolve(toolchain, required, false)
end

function load_tools(toolchain, required)
    return resolve(toolchain, required, true)
end
