import("core.package.repository")

function root()
    for _, repo in ipairs(repository.repositories() or {}) do
        if repo:name() == "revenant" then
            return path.join(repo:directory(), "packages")
        end
    end
    raise("the revenant package repository is not registered in this project")
end

function folder(name)
    return path.join(root(), name:sub(1, 1), name)
end

function recipe(name)
    return path.join(folder(name), "xmake.lua")
end
