-- The name of a shared package changes when anything it links changes: its own build hash, or the build hash of a
-- dependency in package:deps(). xmake 3.1.3 keeps dependencies out of a package's build hash, so a dependency's
-- version must reach the deb name through shared_library.key_of.

function failures(arguments)
    local found = {}
    local shared = import("shared_library", {rootdir = path.join(arguments.modules, "apple"), anonymous = true})
    local runtime = import("shared_runtime", {rootdir = path.join(arguments.modules, "apple"), anonymous = true})

    local function package(own, dependencies)
        return {
            buildhash = function () return own end,
            deps = function ()
                local out = {}
                for name, build in pairs(dependencies) do
                    out[name] = {buildhash = function () return build end}
                end
                return out
            end
        }
    end

    local before = shared.key_of(package("own", {["swift-runtime"] = "runtime-1.0"}))
    local again = shared.key_of(package("own", {["swift-runtime"] = "runtime-1.0"}))
    local dependency_changed = shared.key_of(package("own", {["swift-runtime"] = "runtime-1.1"}))
    local own_changed = shared.key_of(package("other", {["swift-runtime"] = "runtime-1.0"}))

    if before ~= again then
        table.insert(found, "the same package and dependencies give two names")
    end
    if before == dependency_changed then
        table.insert(found, "a dependency's version does not change the name of the shared package")
    end
    if before == own_changed then
        table.insert(found, "the package's own build hash does not change the name of the shared package")
    end
    if runtime.package_name("cryptokit", before) == runtime.package_name("cryptokit", dependency_changed) then
        table.insert(found, "the deb name is the same for a changed dependency")
    end
    return found
end
