local ROOT = os.scriptdir()

function root()
    return ROOT
end

function of(module)
    return path.join(ROOT, (module:gsub("%.", "/")) .. ".lua")
end
