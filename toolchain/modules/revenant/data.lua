local TOOLCHAIN = path.directory(path.directory(os.scriptdir()))

function toolchain()
    return TOOLCHAIN
end

function licence()
    return path.join(TOOLCHAIN, "LICENSE")
end

function src(...)
    return path.join(TOOLCHAIN, "src", ...)
end

function modules(...)
    return path.join(TOOLCHAIN, "modules", "revenant", ...)
end
