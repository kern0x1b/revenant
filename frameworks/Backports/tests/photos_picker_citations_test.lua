local SRC = path.absolute(path.join(os.scriptdir(), "..", "src", "Photos"))

local CITATIONS = {
    {file = "PHPickerConfiguration14.m", class = "PHPickerConfiguration"},
    {file = "PHPickerFilter14.m", class = "PHPickerFilter"},
    {file = "PHPickerResult14.m", class = "PHPickerResult"},
}

function main()
    local found = {}
    for _, citation in ipairs(CITATIONS) do
        local file = path.join(SRC, citation.file)
        local text = io.readfile(file)
        if not text then
            table.insert(found, "the Backports picker source " .. citation.file .. " that the runtime guards cite is missing")
        elseif not text:find("@implementation " .. citation.class .. " {", 1, true) and not text:find("@implementation " .. citation.class .. "\n", 1, true) then
            table.insert(found, citation.file .. " no longer implements " .. citation.class .. ", which the runtime guards cite as the class of the Backports")
        end
    end
    assert(#found == 0, table.concat(found, "\n"))
end
