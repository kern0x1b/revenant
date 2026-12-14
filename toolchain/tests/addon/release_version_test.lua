import("fixtures")

function failures(opt)
    local shared = import("apple.shared_runtime", {rootdir = opt.modules, anonymous = true})
    local found = {}
    local folder = fixtures.scratch()
    local installed = path.join(folder, "VERSION")
    if not fixtures.refusal(function () shared.released_version(installed) end) then
        table.insert(found, "without an installed VERSION the toolchain names no release, and the package is refused")
    end
    io.writefile(installed, "0.11.0\n")
    if shared.released_version(installed) ~= "0.11.0" then
        table.insert(found, "an installed VERSION is the release")
    end
    os.tryrm(folder)
    return found
end
