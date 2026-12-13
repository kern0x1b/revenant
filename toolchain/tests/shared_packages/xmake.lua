includes("../../includes/revenant.lua")
set_project("shared-packages")
set_version("0.0.1")
local root = os.getenv("SHARED_PACKAGES_ROOT") or path.join(os.scriptdir(), "../../..")
add_repositories("revenant " .. root)
set_config("apple_minimum", "6.0")
includes("../../includes/apple-ios")
set_allowedplats("iphoneos")
set_allowedarchs("iphoneos|armv7")
set_defaultplat("iphoneos")
set_defaultarchs("iphoneos|armv7")
add_requires("revenant@swift-runtime", {alias = "swift-runtime"})
add_requires("revenant@libcxx", {alias = "libcxx"})
local PACKAGES = {"swift-crypto", "cryptokit", "uniformtypeidentifiers", "swiftui"}
for _, name in ipairs(PACKAGES) do
    add_requires("revenant@" .. name, {alias = name, configs = {shared = true}})
end

target("probe")
    set_kind("phony")
    for _, name in ipairs(PACKAGES) do
        add_packages(name)
    end
    on_config(function (target)
        local lines = {}
        for _, name in ipairs(PACKAGES) do
            table.insert(lines, name .. "=" .. target:pkg(name):installdir())
        end
        io.writefile(os.getenv("SHARED_PACKAGES_PROBE"), table.concat(lines, "\n") .. "\n")
    end)
