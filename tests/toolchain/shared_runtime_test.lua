local shared = import("shared", {rootdir = path.join(os.projectdir(), "tests", "toolchain"), anonymous = true})
local fixtures = import("fixtures", {rootdir = shared.folder("tests", "addon"), anonymous = true})

function failures(opt)
    local shared = import("apple.shared_runtime", {rootdir = opt.modules, anonymous = true})
    local found = {}
    local folder = fixtures.scratch()
    io.writefile(path.join(folder, "libSystem.tbd"), fixtures.system_stub())
    io.writefile(path.join(folder, "base.c"), "int base(void) { return 1; }\n")
    io.writefile(path.join(folder, "top.c"), "extern int base(void);\nint top(void) { return base() + 1; }\n")
    fixtures.link(folder, opt.ld64, "libbase.1.dylib", "armv7-apple-ios6.0", "base.c",
                  {"-dynamiclib", "-install_name", "@rpath/libbase.1.dylib"})
    fixtures.link(folder, opt.ld64, "libtop.1.dylib", "armv7-apple-ios6.0", "top.c",
                  {"-dynamiclib", "-install_name", "@rpath/libtop.1.dylib", "-L.", "-lbase.1"})
    local first, second = "org.example.base-11111111", "org.example.top-11111111"
    local root, described = path.join(folder, "root"), path.join(folder, "shared-packages")
    io.writefile(path.join(folder, "LICENSE.md"), "the licence text\n")
    shared.stage({packages = {
                      {name = first, version = "1.0+11111111", title = "Base", description = "The base library",
                       libraries = {path.join(folder, "libbase.1.dylib")}},
                      {name = second, version = "1.0+11111111", title = "Top", description = "The library above it",
                       depends = {first .. " (= 1.0+11111111)"}, libraries = {path.join(folder, "libtop.1.dylib")},
                       note = "a replaceable library, its licence beside it", licenses = {path.join(folder, "LICENSE.md")}}},
                  root = root, metadata = described, strip = {"-x"}})

    local top = path.join(root, "private", "var", "revenant", "lib", second, "libtop.1.dylib")
    local names = fixtures.run(folder, "xcrun", {"otool", "-L", top}) .. fixtures.run(folder, "xcrun", {"otool", "-D", top})
    if not names:find("/private/var/revenant/lib/" .. first .. "/libbase.1.dylib", 1, true) or
       not names:find("/private/var/revenant/lib/" .. second .. "/libtop.1.dylib", 1, true) or names:find("@rpath", 1, true) then
        table.insert(found, "a staged library must be named by its package's folder and reach the library of another package by that one's folder: " .. names)
    end
    local description = shared.metadata(described, second)
    if description.version ~= "1.0+11111111" or description.folder ~= "/private/var/revenant/lib/" .. second or
       description.depends[1] ~= first .. " (= 1.0+11111111)" then
        table.insert(found, "what a staged package is must be left for the program that writes its Debian package: " .. table.concat(table.keys(description), " "))
    end
    if #os.files(path.join(root, "**", "*.deb")) > 0 then
        table.insert(found, "staging writes no Debian package: that is the program's, which signs the libraries")
    end

    local embedded = import("apple.embedded", {rootdir = opt.modules, anonymous = true})
    local requires = {
        cryptokit = {envs = function () return {REVENANT_EMBEDDABLE = "1"} end},
        ["swift-runtime"] = {envs = function () return {} end},
    }
    local target = {name = function () return "app" end, pkg = function (_, alias) return requires[alias] end}
    local installed = {{name = first, alias = "swift-runtime", root = root}, {name = second, alias = "cryptokit", root = root, needs = first}}
    local carried, taken = embedded.libraries(target, installed, {"cryptokit"})
    if #carried ~= 1 or carried[1].source ~= top or not taken[second] or taken[first] then
        table.insert(found, "an application that embeds a package carries that package's libraries and leaves the package it needs on the device")
    end
    local none, kept = embedded.libraries(target, installed, {})
    if #none ~= 0 or kept[first] or kept[second] then
        table.insert(found, "an application that embeds nothing carries nothing and leaves every package on the device")
    end
    local swift = fixtures.refusal(function () embedded.libraries(target, installed, {"swift-runtime"}) end)
    if not swift or not swift:find("names revenant.embed swift-runtime, which the target does not require as a package an application can carry", 1, true) then
        table.insert(found, "the Swift runtime is not carried by an application, and the refusal names the package: " .. tostring(swift))
    end
    local linked = {{name = second, alias = "cryptokit", root = root}, {name = "org.example.kept-11111111", alias = "uniformtypeidentifiers", root = root, needs = second}}
    local stays = fixtures.refusal(function () embedded.libraries(target, linked, {"cryptokit"}) end)
    if not stays or not stays:find("stays on the device and is linked against it", 1, true) then
        table.insert(found, "a package left on the device that is linked against an embedded one must be refused: " .. tostring(stays))
    end
    local cxx = fixtures.refusal(function () embedded.libraries(target, installed, {"libcxx"}) end)
    if not cxx or not cxx:find("libcxx", 1, true) then
        table.insert(found, "a name that cannot be embedded must be refused by name: " .. tostring(cxx))
    end

    local outputs = path.join(folder, "debs")
    local written = shared.deb(description, root, opt.ldid, path.join(folder, "work"), outputs)
    local extracted = path.join(folder, "extracted")
    os.mkdir(extracted)
    fixtures.run(extracted, "ar", {"x", written})
    local members = fixtures.run(extracted, "tar", {"tzf", "data.tar.gz"})
    if not members:find("private/var/revenant/lib/" .. second .. "/libtop.1.dylib", 1, true) or members:find(first, 1, true) then
        table.insert(found, "a package holds its own folder and nothing of another's: " .. members)
    end
    if not members:find("usr/share/doc/" .. second .. "/LICENSE.md", 1, true) then
        table.insert(found, "a package ships the licence it names beside its library, in its own documents: " .. members)
    end
    fixtures.run(extracted, "tar", {"xzf", "data.tar.gz"})
    fixtures.run(extracted, "tar", {"xzf", "control.tar.gz"})
    local control = io.readfile(path.join(extracted, "control"))
    if not control:find("Package: " .. second, 1, true) or not control:find("Depends: " .. first .. " (= 1.0+11111111)", 1, true) then
        table.insert(found, "the control file names the package and the exact package it needs: " .. control)
    end
    if not control:find("; a replaceable library, its licence beside it", 1, true) or control:find("cannot be replaced", 1, true) then
        table.insert(found, "the control file says what the package names, and not the runtime's default: " .. control)
    end
    local inside = path.join(extracted, "private", "var", "revenant", "lib", second, "libtop.1.dylib")
    local signed = fixtures.run(extracted, "xcrun", {"otool", "-l", inside})
    if not signed:find("LC_CODE_SIGNATURE", 1, true) then
        table.insert(found, "the library of a written package must be signed")
    end
    local staged = fixtures.run(folder, "xcrun", {"otool", "-l", top})
    if staged:find("LC_CODE_SIGNATURE", 1, true) then
        table.insert(found, "the staged tree stays unsigned: signing is the program's")
    end

    for _, recipe in ipairs({"packages/l/libcxx/xmake.lua", "packages/s/swift-runtime/xmake.lua"}) do
        local text = io.readfile(path.join(os.projectdir(), recipe))
        if text:find("revenant@ldid", 1, true) then
            table.insert(found, recipe .. " must not depend on ldid: a host tool's dependencies (openssl) reach every package that depends on this one")
        end
    end

    io.writefile(path.join(folder, "idle.c"), "int idle(void) { return 3; }\n")
    fixtures.link(folder, opt.ld64, "libidle.1.dylib", "armv7-apple-ios6.0", "idle.c",
                  {"-dynamiclib", "-install_name", "@rpath/libidle.1.dylib"})
    fixtures.link(folder, opt.ld64, "libwide.1.dylib", "armv7-apple-ios6.0", "top.c",
                  {"-dynamiclib", "-install_name", "@rpath/libwide.1.dylib", "-L.", "-lbase.1", "-lidle.1"})
    local tight = table.concat(shared.unbound_dependencies(path.join(folder, "libtop.1.dylib"), "armv7"), " ")
    if tight ~= "" then
        table.insert(found, "a library whose code binds every library it names has none that are not, and this one was told " .. tight)
    end
    local wide = table.concat(shared.unbound_dependencies(path.join(folder, "libwide.1.dylib"), "armv7"), " ")
    if wide ~= "libidle.1.dylib" then
        table.insert(found, "a library that names a second library its code never calls is told which: libidle.1.dylib, and it was told '" .. wide .. "'")
    end
    os.tryrm(folder)
    return found
end
