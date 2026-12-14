local lowered = import("revenant.apple.lowered", {anonymous = true})
local workspace = import("revenant.workspace", {anonymous = true})
local data = import("revenant.data", {anonymous = true})
local byteorder = import("revenant.byteorder", {anonymous = true})
local facts = import("facts", {rootdir = os.scriptdir(), anonymous = true})

local function corpus_of(src)
    local parts = {}
    for _, folder in ipairs(os.dirs(path.join(src, "*"))) do
        for _, pattern in ipairs({"**.m", "**.mm", "**.h", "**.c"}) do
            for _, file in ipairs(os.files(path.join(folder, pattern))) do
                table.insert(parts, io.readfile(file))
            end
        end
    end
    return table.concat(parts, "\n")
end

local function consulted_selectors(src)
    local found = {}
    for selector in corpus_of(src):gmatch("@selector%(%s*([%w_:]+)%s*%)") do
        found[selector] = true
    end
    return byteorder.keys(found)
end

function main(mode)
    local src = path.absolute(path.join(os.scriptdir(), "..", "src"))
    local lowering = data.src("lowering")
    if mode ~= "consulted" then
        local sdk = workspace.sdk()
        local file = path.join(lowering, "lowered-members.txt")
        io.writefile(file, lowered.members_text(src, sdk, facts.constant_intros(sdk)))
        print(file)
    end
    local file = path.join(lowering, "consulted-selectors.txt")
    io.writefile(file, table.concat(consulted_selectors(src), "\n") .. "\n")
    print(file)
end
