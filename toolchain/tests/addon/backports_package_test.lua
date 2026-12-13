import("fixtures")
local layout = import("@addon.revenant.apple.device_layout", {anonymous = true})

local NAME = "org.revenant.backports"
local FOLDER = layout.lib_root() .. "/" .. NAME
local BASE = "org.example.base-11111111"
local REVENANT = "usr/share/doc/" .. NAME .. "/licenses/revenant/LICENSE"

local function members(deb)
    local content = io.readfile(deb, {encoding = "binary"})
    assert(content:startswith("!<arch>\n"), deb .. " is not an ar archive")
    local found, order, offset = {}, {}, 8
    while offset < #content do
        local header = content:sub(offset + 1, offset + 60)
        local name = header:sub(1, 16):trim():gsub("/$", "")
        local size = tonumber(header:sub(49, 58):trim())
        found[name] = content:sub(offset + 61, offset + 60 + size)
        table.insert(order, name)
        offset = offset + 60 + size + size % 2
    end
    return found, order
end

local function target(name, file)
    return {name = function () return name end, targetfile = function () return file end}
end

local function unpack(deb, folder)
    local parts = members(deb)
    os.mkdir(folder)
    io.writefile(path.join(folder, "control.tar.gz"), parts["control.tar.gz"], {encoding = "binary"})
    io.writefile(path.join(folder, "data.tar.gz"), parts["data.tar.gz"], {encoding = "binary"})
    os.runv("tar", {"-xzf", path.join(folder, "control.tar.gz"), "-C", folder})
    os.runv("tar", {"-xzf", path.join(folder, "data.tar.gz"), "-C", folder})
end

function failures(opt)
    local backports = import("apple.backports_package", {rootdir = opt.modules, anonymous = true})
    local shared = import("apple.shared_runtime", {rootdir = opt.modules, anonymous = true})
    local found = {}
    local folder = fixtures.scratch()
    io.writefile(path.join(folder, "libSystem.tbd"), fixtures.system_stub())
    io.writefile(path.join(folder, "base.c"), "int base(void) { return 1; }\n")
    io.writefile(path.join(folder, "foo.c"), "extern int base(void);\nint foo(void) { return base() + 1; }\n")
    io.writefile(path.join(folder, "bar.c"), "int bar(void) { return 3; }\n")
    fixtures.link(folder, opt.ld64, "libbase.1.dylib", "armv7-apple-ios6.0", "base.c",
                  {"-dynamiclib", "-install_name", "@rpath/libbase.1.dylib"})
    shared.stage({packages = {{name = BASE, version = "1.0+11111111", title = "Base", description = "The base library",
                               libraries = {path.join(folder, "libbase.1.dylib")}}},
                  root = path.join(folder, "shared-root"), metadata = path.join(folder, "shared-packages"), strip = {"-x"}})
    local base = path.join(layout.within(path.join(folder, "shared-root"), layout.lib(BASE)), "libbase.1.dylib")
    fixtures.link(folder, opt.ld64, "libFooBackports.dylib", "armv7-apple-ios6.0", "foo.c",
                  {"-dynamiclib", "-install_name", "@rpath/libFooBackports.dylib", "-L.", "-lbase.1"})
    fixtures.link(folder, opt.ld64, "libBarBackports.dylib", "armv7-apple-ios6.0", "bar.c",
                  {"-dynamiclib", "-install_name", "@rpath/libBarBackports.dylib"})

    local held = layout.lib_root() .. "/" .. BASE .. "/libbase.1.dylib"
    local packages = {{name = BASE, version = "1.0+11111111", held = {[held] = true}}}
    local provided = {["libbase.1.dylib"] = held}
    local targets = {target("FooBackports", path.join(folder, "libFooBackports.dylib")),
                     target("BarBackports", path.join(folder, "libBarBackports.dylib"))}
    local outputs = path.join(folder, "debs")
    local written = backports.write({targets = targets, ldid = opt.ldid, packages = packages, provided = provided,
                                     workdir = path.join(folder, "work"), outputdir = outputs})

    if written.name ~= NAME or written.relation ~= "=" or not written.version:find("^%d[%d%.]*%+%x%x%x%x%x%x%x%x$") then
        table.insert(found, "the package is named " .. NAME .. " and pinned by an exact version with the build's hash, got " ..
                     tostring(written.name) .. " " .. tostring(written.relation) .. " " .. tostring(written.version))
    end
    if table.concat(written.depends, ", ") ~= BASE .. " (= 1.0+11111111)" then
        table.insert(found, "the package needs the shared package whose library it names, and no other: " .. table.concat(written.depends, ", "))
    end
    if #written.shared ~= 1 or written.shared[1] ~= packages[1] then
        table.insert(found, "the package hands the shared package it needs to the program that writes it beside the package: " .. tostring(#written.shared))
    end
    if path.filename(written.deb) ~= NAME .. "_" .. written.version .. "_iphoneos-arm.deb" or not os.isfile(written.deb) then
        table.insert(found, "the package is written as Package_Version_Architecture.deb: " .. written.deb)
    end
    if os.isdir(path.join(folder, "work")) then
        table.insert(found, "the staging folder is removed once the package is written")
    end

    local parts, order = members(written.deb)
    if table.concat(order, ",") ~= "debian-binary,control.tar.gz,data.tar.gz" then
        table.insert(found, "dpkg reads debian-binary, control and data in that order, got " .. table.concat(order, ","))
    end
    local extracted = path.join(folder, "extracted")
    os.mkdir(extracted)
    io.writefile(path.join(extracted, "control.tar.gz"), parts["control.tar.gz"], {encoding = "binary"})
    io.writefile(path.join(extracted, "data.tar.gz"), parts["data.tar.gz"], {encoding = "binary"})
    os.runv("tar", {"-xzf", path.join(extracted, "control.tar.gz"), "-C", extracted})
    os.runv("tar", {"-xzf", path.join(extracted, "data.tar.gz"), "-C", extracted})
    local control = io.readfile(path.join(extracted, "control"))
    for _, expected in ipairs({"Package: " .. NAME, "Architecture: iphoneos-arm", "\nVersion: " .. written.version .. "\n",
                               "\nDepends: " .. BASE .. " (= 1.0+11111111)\n", "\nInstalled-Size: ", "\nMaintainer: kern0x1b\n"}) do
        if not control:find(expected, 1, true) then
            table.insert(found, "the control file carries " .. expected:gsub("\n", "") .. ": " .. control)
        end
    end

    local files = {}
    for _, file in ipairs(os.files(path.join(extracted, "usr", "**"))) do
        table.insert(files, path.relative(file, extracted))
    end
    table.sort(files)
    local expected = {layout.lib_root():sub(2) .. "/" .. NAME .. "/libBarBackports.dylib", layout.lib_root():sub(2) .. "/" .. NAME .. "/libFooBackports.dylib", REVENANT}
    table.sort(expected)
    if table.concat(files, ",") ~= table.concat(expected, ",") then
        table.insert(found, "the package holds the libraries, the revenant licence and nothing else: " .. table.concat(files, ","))
    end
    if not control:find("\nDescription: the Backports libraries of revenant", 1, true) or control:find("Vision", 1, true)
            or control:find("FFmpeg", 1, true) then
        table.insert(found, "a package that carries no Vision model and no FFmpeg decoder does not describe them: " .. control)
    end

    local foo = path.join(layout.within(extracted, layout.lib(NAME)), "libFooBackports.dylib")
    local names = fixtures.run(folder, "xcrun", {"otool", "-L", foo}) .. fixtures.run(folder, "xcrun", {"otool", "-D", foo})
    if not names:find(layout.lib_root() .. "/" .. NAME .. "/libFooBackports.dylib", 1, true) or
       not names:find(layout.lib_root() .. "/" .. BASE .. "/libbase.1.dylib", 1, true) or names:find("@rpath", 1, true) then
        table.insert(found, "a library of the package is named by its folder and names the shared library by its package's folder: " .. names)
    end
    if not fixtures.run(extracted, "xcrun", {"otool", "-l", foo}):find("LC_CODE_SIGNATURE", 1, true) then
        table.insert(found, "the libraries of a written package are signed")
    end
    local staged_names = fixtures.run(folder, "xcrun", {"otool", "-L", path.join(folder, "libFooBackports.dylib")})
    if staged_names:find("LC_CODE_SIGNATURE", 1, true) or staged_names:find(layout.lib_root() .. "/" .. NAME, 1, true) then
        table.insert(found, "the built library is left as the build made it: signing and naming are the package's")
    end

    local errors = fixtures.refusal(function ()
        backports.write({targets = targets, ldid = opt.ldid, packages = {}, provided = provided, workdir = path.join(folder, "refused"), outputdir = outputs})
    end)
    if not errors or not errors:find("which no package of the platform holds", 1, true) then
        table.insert(found, "a library that names a shared library no package holds must be refused: " .. tostring(errors))
    end
    errors = fixtures.refusal(function ()
        backports.write({targets = targets, ldid = opt.ldid, packages = packages, provided = {}, workdir = path.join(folder, "unnamed"), outputdir = outputs})
    end)
    if not errors or not errors:find("still depends on @rpath/libbase.1.dylib", 1, true) then
        table.insert(found, "a library that names a shared library by @rpath, which the package cannot resolve, must be refused: " .. tostring(errors))
    end
    local unbuilt = fixtures.refusal(function ()
        backports.write({targets = {target("MissingBackports", path.join(folder, "missing.dylib"))}, ldid = opt.ldid, packages = {},
                         provided = {}, workdir = path.join(folder, "unbuilt"), outputdir = outputs})
    end)
    if not unbuilt or not unbuilt:find("is not built", 1, true) then
        table.insert(found, "a target that is not built must be refused, not packaged as nothing: " .. tostring(unbuilt))
    end

    io.writefile(path.join(folder, "abi.c"), "int abi(void) { return 5; }\n")
    io.writefile(path.join(folder, "cxx.c"), "extern int abi(void);\nint cxx(void) { return abi() + 1; }\n")
    io.writefile(path.join(folder, "vision.c"), "extern int cxx(void);\nint vision(void) { return cxx() + 1; }\n")
    fixtures.link(folder, opt.ld64, "libc++abi.1.0.dylib", "armv7-apple-ios6.0", "abi.c",{"-dynamiclib", "-install_name", "@rpath/libc++abi.1.dylib"})
    fixtures.link(folder, opt.ld64, "libc++.1.0.dylib", "armv7-apple-ios6.0", "cxx.c", {"-dynamiclib", "-install_name", "@rpath/libc++.1.dylib", "-L.", "-lc++abi.1.0"})
    fixtures.link(folder, opt.ld64, "libVisionFixture.dylib", "armv7-apple-ios6.0", "vision.c", {"-dynamiclib", "-install_name", "@rpath/libVisionFixture.dylib", "-L.", "-lc++.1.0"})
    local runtime = path.join(folder, "runtime", "lib")
    os.mkdir(runtime)
    os.cp(path.join(folder, "libc++.1.0.dylib"), runtime .. "/")
    os.cp(path.join(folder, "libc++abi.1.0.dylib"), runtime .. "/")
    os.ln(path.join(runtime, "libc++.1.0.dylib"), path.join(runtime, "libc++.1.dylib"))
    os.ln(path.join(runtime, "libc++abi.1.0.dylib"), path.join(runtime, "libc++abi.1.dylib"))
    local libcxx = {installdir = function () return path.join(folder, "runtime") end}
    local carried = backports.carried_runtime(libcxx)
    local pairs_found = {}
    for _, library in ipairs(carried) do
        table.insert(pairs_found, library.leaf .. "=" .. path.filename(library.file))
    end
    if table.concat(pairs_found, ",") ~= "libc++.1.dylib=libc++.1.0.dylib,libc++abi.1.dylib=libc++abi.1.0.dylib" then
        table.insert(found, "the carried runtime is the libc++ and libc++abi of the C++ runtime by their real files, not their links: " .. table.concat(pairs_found, ","))
    end

    local vision = path.join(folder, "libVisionFixture.dylib")
    local withRuntime = backports.write({targets = {target("VisionBackports", vision)}, ldid = opt.ldid, packages = {}, provided = {},
                                        carried = carried, workdir = path.join(folder, "runtime-work"), outputdir = path.join(folder, "runtime-debs")})
    local unpacked = path.join(folder, "runtime-unpacked")
    unpack(withRuntime.deb, unpacked)
    local dir = layout.within(unpacked, layout.lib(NAME))
    local listed = {}
    for _, file in ipairs(os.files(path.join(unpacked, "usr", "**"))) do
        table.insert(listed, path.relative(file, unpacked))
    end
    table.sort(listed)
    local expected = {layout.lib_root():sub(2) .. "/" .. NAME .. "/libVisionFixture.dylib", layout.lib_root():sub(2) .. "/" .. NAME .. "/libc++.1.dylib", layout.lib_root():sub(2) .. "/" .. NAME .. "/libc++abi.1.dylib", REVENANT}
    table.sort(expected)
    if table.concat(listed, ",") ~= table.concat(expected, ",") then
        table.insert(found, "the package carries the runtime's pair beside the libraries, under the package's folder: " .. table.concat(listed, ","))
    end
    local vision_names = fixtures.run(folder, "xcrun", {"otool", "-L", path.join(dir, "libVisionFixture.dylib")})
    if vision_names:find("@rpath", 1, true) or not vision_names:find(FOLDER .. "/libc++.1.dylib", 1, true) then
        table.insert(found, "a Backports library that links the C++ runtime names the carried libc++ in the package's folder, not @rpath: " .. vision_names)
    end
    local libcxx_names = fixtures.run(folder, "xcrun", {"otool", "-D", path.join(dir, "libc++.1.dylib")}) ..
                         fixtures.run(folder, "xcrun", {"otool", "-L", path.join(dir, "libc++.1.dylib")})
    if not libcxx_names:find(FOLDER .. "/libc++.1.dylib", 1, true) or not libcxx_names:find(FOLDER .. "/libc++abi.1.dylib", 1, true) or libcxx_names:find("@rpath", 1, true) then
        table.insert(found, "the carried libc++ is named by the package's folder and names the carried libc++abi there: " .. libcxx_names)
    end
    local abi_names = fixtures.run(folder, "xcrun", {"otool", "-D", path.join(dir, "libc++abi.1.dylib")})
    if not abi_names:find(FOLDER .. "/libc++abi.1.dylib", 1, true) then
        table.insert(found, "the carried libc++abi is named by the package's folder: " .. abi_names)
    end
    for _, file in ipairs({"libVisionFixture.dylib", "libc++.1.dylib", "libc++abi.1.dylib"}) do
        if not fixtures.run(unpacked, "xcrun", {"otool", "-l", path.join(dir, file)}):find("LC_CODE_SIGNATURE", 1, true) then
            table.insert(found, "the carried runtime is signed like the libraries: " .. file)
        end
    end
    local unlicensed = fixtures.refusal(function ()
        backports.write({targets = {target("VisionBackports", vision)}, ldid = opt.ldid, packages = {}, provided = {},
                         notices = {{component = "fixture-static", files = {}}}, workdir = path.join(folder, "unlicensed"), outputdir = outputs})
    end)
    if not unlicensed or not unlicensed:find("fixture-static is built into the Backports libraries and installs no licence", 1, true) then
        table.insert(found, "a third-party package built into a library that installs no licence must be refused by name: " .. tostring(unlicensed))
    end
    -- the third-party packages built in: a package names its dependencies as get("deps") does, and xmake resolves them to
    -- the instances plaindeps() returns, with the alias applied and the kind of each (binary, library)
    local recipes = path.join(folder, "recipes")
    local function recipe(name, needs, licences, kind)
        local root = path.join(recipes, name)
        os.mkdir(path.join(root, "lib"))
        io.writefile(path.join(root, "lib", "lib" .. name .. ".a"), "archive, not a licence")
        for _, relative in ipairs(licences) do
            os.mkdir(path.directory(path.join(root, "licenses", relative)))
            io.writefile(path.join(root, "licenses", relative), name .. " licence")
        end
        local package = {name = function () return name end, get = function (_, key) return key == "deps" and needs or nil end,
                         installdir = function () return root end, kind = function () return kind end,
                         is_library = function () return kind == nil or kind == "library" end, plain = {}}
        package.plaindeps = function (self) return self.plain end
        return package
    end
    local function names(notices)
        local got = {}
        for _, notice in ipairs(notices) do
            local files = {}
            for _, file in ipairs(notice.files) do
                table.insert(files, file.name)
            end
            table.insert(got, notice.component .. "=" .. table.concat(files, "|"))
        end
        return table.concat(got, ",")
    end
    -- app links lib, extra and a skipped ffmpeg-hevc, and needs the build tools cmake and ninja, which are binaries
    -- and are not built into it: they are neither visited nor refused
    local cmake, ninja = recipe("cmake", {}, {}, "binary"), recipe("ninja", {}, {}, "binary")
    local lib, extra = recipe("lib", {}, {"nested/LICENSE"}), recipe("extra", {}, {"LICENSE"})
    local ffmpeg = recipe("ffmpeg-hevc", {"not-held"}, {})
    local app = recipe("app", {"lib", "ffmpeg-hevc", "extra", "cmake", "ninja"}, {"LICENSE"})
    app.plain = {lib, ffmpeg, extra, cmake, ninja}
    local notices
    local refused = fixtures.refusal(function ()
        notices = backports.built_in_notices({app = app, lib = lib, ["ffmpeg-hevc"] = ffmpeg}, {"ffmpeg-hevc"})
    end)
    if refused then
        table.insert(found, "a binary build tool of a built-in package is neither built in nor refused: " .. refused)
    elseif names(notices) ~= "app=LICENSE,lib=nested/LICENSE,extra=LICENSE" then
        table.insert(found, "the packages built in are the library dependencies, transitively, with their licences by their folders, and a skipped or binary one is not visited: " .. names(notices))
    end
    -- a dependency declared under a repository name and an alias is the instance xmake resolved, named by the alias
    local libcxx = recipe("libcxx", {}, {"LICENSE"})
    local aliased = recipe("aliased", {"revenant@libcxx"}, {"LICENSE"})
    aliased.plain = {libcxx}
    refused = fixtures.refusal(function ()
        notices = backports.built_in_notices({aliased = aliased}, {})
    end)
    if refused or names(notices) ~= "aliased=LICENSE,libcxx=LICENSE" then
        table.insert(found, "a dependency declared as revenant@libcxx under the alias libcxx is the resolved libcxx, built in: " .. (refused or names(notices)))
    end
    -- a package that declares a dependency xmake did not resolve is refused by name, not dropped
    local unresolved = recipe("unresolved", {"ghost"}, {"LICENSE"})
    unresolved.plaindeps = function () return nil end
    refused = fixtures.refusal(function ()
        backports.built_in_notices({unresolved = unresolved}, {})
    end)
    if not refused or not refused:find("unresolved declares dependencies that xmake has not resolved", 1, true) then
        table.insert(found, "a dependency xmake did not resolve must be refused by name: " .. tostring(refused))
    end
    local bare = backports.built_in_notices({bare = recipe("bare", {}, {})}, {})
    if #bare[1].files ~= 0 then
        table.insert(found, "a package with no licence folder has no licence files, so the write refuses it: " .. #bare[1].files)
    end

    local collision = fixtures.refusal(function ()
        backports.write({targets = {target("VisionBackports", vision)}, ldid = opt.ldid, packages = {}, provided = {},
                         carried = {{leaf = "libVisionFixture.dylib", file = carried[1].file}}, workdir = path.join(folder, "collision"), outputdir = outputs})
    end)
    if not collision or not collision:find("already is", 1, true) then
        table.insert(found, "a carried runtime that names a library of the package must be refused: " .. tostring(collision))
    end

    io.writefile(path.join(folder, "fake.c"), "int fake(void) { return 7; }\n")
    fixtures.link(folder, opt.ld64, "libavcodec.1.dylib", "armv7-apple-ios6.0", "fake.c",
                  {"-dynamiclib", "-install_name", layout.lib("org.example.ffmpeg-22222222") .. "/libavcodec.1.dylib"})
    io.writefile(path.join(folder, "decoder.c"), "extern int fake(void);\nint decoder(void) { return fake() + 1; }\n")
    fixtures.link(folder, opt.ld64, "libDecoderBackports.dylib", "armv7-apple-ios6.0", "decoder.c",
                  {"-dynamiclib", "-install_name", "@rpath/libDecoderBackports.dylib", "-L.", "-lavcodec.1"})
    local models = path.join(folder, "models")
    os.mkdir(path.join(models, "best"))
    io.writefile(path.join(models, "best", "eng.traineddata"), "eng model")
    io.writefile(path.join(models, "LICENSE"), "tessdata license")
    local decoded = backports.write({targets = {target("DecoderBackports", path.join(folder, "libDecoderBackports.dylib"))},
                                     ldid = opt.ldid, packages = {}, provided = {},
                                     carried = {{leaf = "libavcodec.1.dylib", file = path.join(folder, "libavcodec.1.dylib")}},
                                     models = {{source = path.join(models, "best", "eng.traineddata"), destination = "var/lib/revenant/tessdata/best/eng.traineddata"}},
                                     licenses = {{component = "tessdata", file = path.join(models, "LICENSE")}},
                                     notices = {{component = "fixture-static", files = {{file = path.join(models, "LICENSE"), name = "nested/LICENSE"}}}},
                                     workdir = path.join(folder, "data-work"), outputdir = path.join(folder, "data-debs")})
    local data = path.join(folder, "data-unpacked")
    unpack(decoded.deb, data)
    if decoded.depends[1] ~= nil then
        table.insert(found, "the FFmpeg decoder and the Vision models add no Depends, got " .. table.concat(decoded.depends, ", "))
    end
    local listed = {}
    for _, file in ipairs(table.join(os.files(path.join(data, "usr", "**")), os.files(path.join(data, "var", "**")))) do
        table.insert(listed, path.relative(file, data))
    end
    table.sort(listed)
    local wanted = {layout.lib_root():sub(2) .. "/" .. NAME .. "/libDecoderBackports.dylib", layout.lib_root():sub(2) .. "/" .. NAME .. "/libavcodec.1.dylib",
                    "usr/share/doc/" .. NAME .. "/licenses/tessdata/LICENSE", "var/lib/revenant/tessdata/best/eng.traineddata",
                    REVENANT, "usr/share/doc/" .. NAME .. "/licenses/fixture-static/nested/LICENSE"}
    table.sort(wanted)
    if table.concat(listed, ",") ~= table.concat(wanted, ",") then
        table.insert(found, "the package carries the FFmpeg decoder, the Vision model and the tessdata license in its own folders: " .. table.concat(listed, ","))
    end
    local control_data = io.readfile(path.join(data, "control"))
    if not control_data:find("with the Vision text models in /var/lib/revenant/tessdata", 1, true) or control_data:find("FFmpeg", 1, true) then
        table.insert(found, "a package that carries the Vision models describes them, and no FFmpeg decoder it does not carry: " .. control_data)
    end
    if control_data:find("\nDepends:", 1, true) then
        table.insert(found, "the package names no Depends for a library it carries: " .. control_data)
    end
    local decoder_names = fixtures.run(folder, "xcrun", {"otool", "-L", path.join(layout.within(data, layout.lib(NAME)), "libDecoderBackports.dylib")})
    if not decoder_names:find(FOLDER .. "/libavcodec.1.dylib", 1, true) or decoder_names:find("org.example.ffmpeg", 1, true) then
        table.insert(found, "a Backports library names the FFmpeg decoder it carries in the package's folder: " .. decoder_names)
    end

    os.tryrm(folder)
    return found
end
