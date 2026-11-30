import("lib.detect.find_tool")

function expand(swift_source, template, output, define)
    local python = assert(find_tool("python3"), "python3 runs Swift's gyb")
    os.vrunv(python.program, {"-B", path.join(swift_source, "utils", "gyb"), "-D" .. define, "--line-directive", "", "-o", output, template})
end
