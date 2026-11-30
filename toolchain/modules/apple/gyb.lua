import("lib.detect.find_tool")

function python()
    return assert(find_tool("python3"), "python3 runs Swift's gyb").program
end

function expand(swift_source, template, output, define, modules)
    os.vrunv(python(), {"-B", path.join(swift_source, "utils", "gyb"), "-D" .. define, "--line-directive", "", "-o", output, template},
             {envs = {PYTHONPATH = modules or ""}})
end
