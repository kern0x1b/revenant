function main(folder)
    local function emit(name, value)
        print(name .. "\t" .. tostring(value))
    end

    local function read(file)
        if not os.isfile(file) then
            return ""
        end
        return io.readfile(file):trim()
    end

    local function link_state(file)
        if not os.islink(file) then
            return "no"
        end
        return "yes:" .. tostring(os.readlink(file))
    end

    local function copy(src, dst)
        local ok = true
        try {
            function ()
                os.cp(src, dst)
            end,
            catch {
                function ()
                    ok = false
                end
            }
        }
        return ok
    end

    local same = path.join(folder, "same.txt")
    io.writefile(same, "keep\n")
    emit("same_result", copy(same, same))
    emit("same_content", read(same))

    local source = path.join(folder, "source.txt")
    local target = path.join(folder, "target.txt")
    local link = path.join(folder, "link.txt")
    io.writefile(source, "payload\n")
    io.writefile(target, "old\n")
    os.ln("target.txt", link)
    emit("link_before", link_state(link))
    emit("link_result", copy(source, link))
    emit("link_after", link_state(link))
    emit("link_target", read(target))

    local tree = path.join(folder, "tree")
    os.mkdir(tree)
    for index = 1, 12 do
        io.writefile(path.join(tree, string.format("entry%02d", index)), "good\n")
    end
    local ordered = {}
    for _, file in ipairs(os.files(path.join(tree, "**"))) do
        table.insert(ordered, path.filename(file))
    end
    for index = 1, #ordered - 1 do
        local file = path.join(tree, ordered[index])
        os.rm(file)
        os.ln("missing", file)
    end
    emit("walk_last", ordered[#ordered])
    emit("walk_result", copy(tree, path.join(folder, "dest")))
end
