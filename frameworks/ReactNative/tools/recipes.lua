function root(checkout)
    return path.join(checkout, "packages")
end

function folder(checkout, name)
    return path.join(root(checkout), name:sub(1, 1), name)
end

function recipe(checkout, name)
    return path.join(folder(checkout, name), "xmake.lua")
end
