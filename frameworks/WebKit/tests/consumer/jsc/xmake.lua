includes("../../../../../toolchain/includes/revenant.lua")
set_project("webkit-jsc-consumer")
set_version("0.0.1")
local root = os.getenv("REVENANT_ROOT") or path.join(os.scriptdir(), "../../../../..")
add_repositories("revenant " .. root)
add_moduledirs(path.join(root, "toolchain") .. "/modules")
add_requires("revenant@webkit-engine", {alias = "webkit-engine-jsc", configs = {variant = "prefixed", carried = "jsc"}})
add_requires("revenant@libcxx", {alias = "libcxx"})
set_config("apple_minimum", "6.0")
includes("../../../../../toolchain/includes/apple-ios")
set_allowedplats("iphoneos")
set_allowedarchs("iphoneos|armv7")
set_defaultplat("iphoneos")
set_defaultarchs("iphoneos|armv7")

target("jsc-consumer")
    add_rules("apple-ios")
    set_kind("binary")
    add_files("consumer/main.c")
    add_packages("webkit-engine-jsc", "libcxx")
    add_frameworks("JavaScriptCore")
    add_ldflags("-Wl,-rpath,@executable_path/Frameworks", {force = true})
    on_config(function (target)
        local engine = target:pkg("webkit-engine-jsc"):installdir()
        target:add("frameworkdirs", path.join(engine, "frameworks"))
    end)
    after_build(function (target)
        local jsc = "@executable_path/Frameworks/JavaScriptCore.framework/JavaScriptCore"
        local engine = target:pkg("webkit-engine-jsc"):installdir()
        local bundled = path.join(engine, "bundle", "Frameworks", "JavaScriptCore.framework", "JavaScriptCore")
        local exported = {}
        for line in os.iorunv("nm", {"-gU", bundled}):gmatch("[^\n]+") do
            local symbol = line:match("(%S+)$")
            if symbol then
                exported[(symbol:gsub("^_", ""))] = true
            end
        end
        local missing = {}
        for line in os.iorunv("nm", {"-u", target:targetfile()}):gmatch("[^\n]+") do
            local symbol = line:match("(%S+)$")
            if symbol then
                local name = (symbol:gsub("^_", ""))
                assert(not name:find("^xpc_"), target:targetfile() .. " imports " .. name .. ", which iOS 6 does not export")
                if name:find("^JS") and not exported[name] then
                    table.insert(missing, name)
                end
            end
        end
        assert(#missing == 0, "the bundled JavaScriptCore does not export " .. table.concat(missing, ", "))
        assert(os.iorunv("otool", {"-L", target:targetfile()}):find(jsc, 1, true), target:targetfile() .. " does not name " .. jsc)
        assert(os.iorunv("otool", {"-D", bundled}):find(jsc, 1, true), bundled .. " is not installed as " .. jsc)
    end)
