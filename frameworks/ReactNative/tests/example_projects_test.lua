local ROOT = path.absolute(path.join(os.scriptdir(), "..", "..", ".."))
local EXAMPLES = path.join(ROOT, "frameworks", "ReactNative", "examples")
local SCRATCH = path.join(ROOT, ".cache", "scratch", "286-part2", "front", "example-projects")

local function expect(name, condition, detail)
    if not condition then
        raise("%s: %s", name, detail)
    end
    print(name .. ": passes")
end

local function loads(example)
    os.mkdir(SCRATCH)
    local folder = path.join(SCRATCH, example .. "-" .. os.time())
    os.tryrm(folder)
    os.mkdir(folder)
    local source = path.join(EXAMPLES, example)
    os.vrunv("rsync", {"-aL", path.join(source, "xmake.lua"), path.join(source, "host.json"), folder .. "/"})
    local outfile = path.join(folder, "configure.txt")
    local status = os.execv(os.programfile(), {"f", "-P", folder, "-p", "iphoneos", "-a", "armv7", "-y"}, {try = true, envs = {REVENANT_PATH = ROOT}, stdout = outfile, stderr = outfile})
    local output = io.readfile(outfile)
    expect("the " .. example .. " example configures for iphoneos armv7", status == 0, output)
    os.tryrm(folder)
    return output
end

for _, example in ipairs({"paseo", "rn-probe"}) do
    local output = loads(example)
    expect("the " .. example .. " example's project files are read without an error of their own", output:find("%.lua:%d+:") == nil, output)
end
