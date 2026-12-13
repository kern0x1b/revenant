import("core.base.json")
import("bazel_fixture")
local layout = import("@addon.revenant.apple.device_layout", {anonymous = true})

-- No action runs Xcode's selector or names a developer directory to it. For an action whose environment names an Xcode
-- or an SDK version, Bazel runs the selector itself, which aquery does not list.
local UNWANTED_IN_ACTIONS = {"xcrun", "xcode-select", "xcode-locator", "DEVELOPER_DIR", "XCODE_VERSION_OVERRIDE",
                             "APPLE_SDK_VERSION_OVERRIDE"}
-- What a target action may not name, being built by the store alone; an exec action may only under a recorded path.
local HOST = {"Xcode.app", "XcodeDefault", "CommandLineTools", "MacOSX.sdk"}
-- The repositories that run Xcode's tools, or configure this machine's toolchain behind the toolchain's back.
local HOST_REPOSITORIES = {"local_config_xcode", "local_config_apple_cc", "local_config_cc"}
-- What a link of GNU's or of the toolchain rules_swift assumes would carry.
local UNWANTED_IN_LINKS = {"swiftrt.o", "--start-group", "--defsym", "--as-needed", "-static-libgcc"}
-- What the fixture application's executable loads from its bundle: libswiftCore, the overlays its Swift takes and the
-- ones those load, and the C++ runtime which the thread-local variable and libswiftCore need.
local CARRIED = {"libc++.1.dylib", "libc++abi.1.dylib", "libswiftCore.dylib", "libswiftCoreFoundation.dylib",
                 "libswiftCoreGraphics.dylib", "libswiftDarwin.dylib", "libswiftDispatch.dylib",
                 "libswiftFoundation.dylib", "libswiftObjectiveC.dylib", "libswift_Concurrency.dylib"}
-- The binary of the framework the application imports prebuilt, in its Frameworks/.
local IMPORTED = "Prebuilt.framework/Prebuilt"
-- Where the phone's own libraries are, the installed Backports among them.
local PHONE = {"/usr/lib/", "/System/Library/"}
local BACKPORTS = layout.lib("org.revenant.backports") .. "/libFoundationBackports.dylib"
local EMUTLS = "___emutls_get_address"
-- The overlays whose own symbols the fixture's Swift takes, which the SDK's Foundation and CoreGraphics export too.
local OVERLAYS = {["_$s10Foundation"] = "@rpath/libswiftFoundation.dylib",
                  ["_$s12CoreGraphics"] = "@rpath/libswiftCoreGraphics.dylib"}
-- URLComponents.encodedHost, for which the SDK holds no $ld$previous$ marker.
local UNMARKED = "_$s10Foundation13URLComponentsV11encodedHostSSSgvg"
-- The two libraries of the C++ runtime, which every link names, and which of them each binary of the fixture loads:
-- C and Objective-C which take nothing from it neither, and the others libc++ alone, which a link names first and which
-- re-exports what libc++abi defines.
local LIBCXX, LIBCXXABI = "@rpath/libc++.1.dylib", "@rpath/libc++abi.1.dylib"
local RUNTIME_OF = {plain_app = {}, app = {LIBCXX}, cxx_app = {LIBCXX}}

-- aquery prints the template of a TemplateExpand, which is the text of the file the action writes and no command. The
-- text of a file which no action reads is never run by the build, so it is left out: ios_application writes the script
-- `bazel run` starts, which asks xcode-select for the tools which reach a device. A runfiles tree only links the files
-- it takes in, so it is no reader. A template any other action reads stays.
local function without_unread_templates(listing)
    local read = {}
    local blocks = (listing .. "\naction '"):split("\naction '", {plain = true, strict = true})
    for _, block in ipairs(blocks) do
        local inputs = block:match("\n  Inputs: %[([^\n]*)%]")
        if inputs and not block:find("Mnemonic: RunfilesTree\n", 1, true) then
            for file in inputs:gmatch("[^,%s]+") do
                read[file] = true
            end
        end
    end
    for index, block in ipairs(blocks) do
        local written = block:match("\n  Outputs: %[([^\n]*)%]")
        if block:find("Mnemonic: TemplateExpand\n", 1, true) and written and not read[written] then
            blocks[index] = block:gsub("\n  Template: .-\n  Substitutions: %[", "\n  Substitutions: [")
        end
    end
    return table.concat(blocks, "\naction '")
end

-- The blocks of `aquery`'s text output, one per action, split by whether the action is for the exec platform.
local function actions_of(listing)
    local target, exec = {}, {}
    for block in (listing .. "\naction '"):gmatch("(.-)\naction '") do
        if block:find("Mnemonic:", 1, true) then
            local configuration = block:match("Configuration: ([^\n]*)") or ""
            table.insert(configuration:find("-exec", 1, true) and exec or target, block)
        end
    end
    return target, exec
end

-- The host paths the task wrote for the exec toolchain.
local function recorded_paths(file)
    local recorded = {}
    for value in io.readfile(file):gmatch("\n[%u_]+ = ([^\n]+)") do
        for _, one in ipairs(table.wrap(json.decode(value))) do
            if one:startswith("/") then
                table.insert(recorded, path.normalize(one))
            end
        end
    end
    return recorded
end

local function under(file, recorded)
    for _, one in ipairs(recorded) do
        if file == one or file:startswith(one .. "/") then
            return true
        end
    end
    return false
end

-- The words of an action which name the host, each with whether it is a recorded path or lies inside one. A word is
-- a path, or a path glued to the flag which takes it.
local function host_words(block, recorded)
    local words = {}
    for word in block:gmatch("[^%s'\"=,:%[%]%(%)]+") do
        for _, name in ipairs(HOST) do
            if word:find(name, 1, true) then
                local flag, file = word:match("^([^/]*)(/.*)$")
                local inside = file ~= nil and (flag == "" or flag:find("^%-[%a%-]*$") ~= nil)
                               and under(path.normalize(file), recorded)
                table.insert(words, {text = word, inside = inside})
                break
            end
        end
    end
    return words
end

function failures(opt)
    local found = {}
    if bazel_fixture.missing() then
        return {bazel_fixture.missing()}
    end
    local macho = import("apple.macho", {rootdir = opt.modules, anonymous = true})
    -- The library each symbol the image binds at load or at its first call is to come from.
    local function bound_libraries(data, image)
        local libraries = {}
        for _, stream in ipairs({{image.bind, false}, {image.lazy_bind, true}}) do
            for _, entry in ipairs(macho.bind_stream(data, image, stream[1], stream[2])) do
                libraries[entry.name] = image.libraries[entry.ordinal]
            end
        end
        return libraries
    end

    -- Every Swift symbol an executable binds comes from a library of the Swift runtime it carries, none from a system
    -- framework, and those of an overlay's own module from that overlay.
    local function check_swift_bindings(file)
        local data = macho.read(file)
        local bound = bound_libraries(data, macho.images(data)[1])
        local name = path.filename(file)
        for symbol, library in pairs(bound) do
            if symbol:startswith("_$s") then
                local expected
                for prefix, overlay in pairs(OVERLAYS) do
                    if symbol:startswith(prefix) then
                        expected = overlay
                    end
                end
                if not library:startswith("@rpath/libswift") or (expected and library ~= expected) then
                    table.insert(found, string.format("%s must bind %s to %s, and binds it to %s", name, symbol,
                                                      expected or "a library of the Swift runtime", library))
                end
            end
        end
        for prefix, overlay in pairs(OVERLAYS) do
            local taken = false
            for symbol, _ in pairs(bound) do
                taken = taken or symbol:startswith(prefix)
            end
            if not taken then
                table.insert(found, string.format("%s binds no symbol of %s, so the check of its bindings proves nothing",
                                                  name, overlay))
            end
        end
        if bound[UNMARKED] ~= OVERLAYS["_$s10Foundation"] then
            table.insert(found, string.format("%s must bind %s, which no marker of Apple's moves, to %s, and binds it to %s",
                                              name, UNMARKED, OVERLAYS["_$s10Foundation"], tostring(bound[UNMARKED])))
        end
    end

    local made = bazel_fixture.prepare(opt)
    local folder, fixture, workspace, out = made.folder, made.fixture, made.workspace, made.out
    local task, run = made.task, made.run

    local function refused(what, directory, application, message)
        local done, log = task(directory, application)
        if done or not log:find(message, 1, true) then
            table.insert(found, string.format("%s must be refused with \"%s\", and the task %s: %s", what, message,
                                              done and "succeeded" or "failed otherwise", log))
        end
        if os.isfile(path.join(directory, "revenant.bazelrc")) then
            table.insert(found, what .. " must leave no rc file")
        end
    end

    local function copy_without(module)
        local application = path.join(folder, "without-" .. module)
        os.cp(fixture, application)
        local declared = path.join(application, "MODULE.bazel")
        local kept = {}
        for line in io.readfile(declared):gmatch("[^\n]*\n") do
            if not line:find("bazel_dep(name = \"" .. module .. "\"", 1, true) then
                table.insert(kept, line)
            end
        end
        local text = table.concat(kept):gsub("# [^\n]*\ngit_override%b()\n", function (override)
            if override:find("module_name = \"" .. module .. "\"", 1, true) then
                return ""
            end
        end)
        io.writefile(declared, text)
        return application
    end

    local function without(module)
        local application = copy_without(module)
        refused("a root module without " .. module, application .. ".toolchain", application,
                "does not name " .. module .. " as its own dependency")
    end

    local function describe(file, expected, described)
        if #described == 0 then
            table.insert(found, string.format("%s holds no armv7 image", file))
        end
        for _, one in ipairs(described) do
            if one.minimum ~= expected then
                table.insert(found, string.format("%s %s must record LC_VERSION_MIN_IPHONEOS 6.0, and records %s",
                                                  file, one.member or "", macho.version_text(one.minimum)))
            end
        end
    end

    -- No action of a build may use Xcode, and only an exec action may name the host, under a recorded path.
    local function check_actions(label, expected)
        local actions = without_unread_templates(run({"aquery", "deps(" .. label .. ")", "--include_param_files",
                                                      "--config=revenant"}))
        for _, word in ipairs(UNWANTED_IN_ACTIONS) do
            if actions:find(word, 1, true) then
                table.insert(found, string.format("no action of %s may name %s", label, word))
            end
        end
        local target_actions, exec_actions = actions_of(actions)
        local mnemonics = {}
        for _, block in ipairs(target_actions) do
            local mnemonic = block:match("Mnemonic: (%S+)")
            mnemonics[mnemonic] = true
            for _, word in ipairs(HOST) do
                if block:find(word, 1, true) then
                    table.insert(found, string.format("the target action %s must not name %s:\n%s", mnemonic, word, block))
                end
            end
            for _, word in ipairs(UNWANTED_IN_LINKS) do
                if (mnemonic == "CppLink" or mnemonic == "ObjcLink") and block:find(word, 1, true) then
                    table.insert(found, "no link of " .. label .. " may name " .. word)
                end
            end
        end
        for _, mnemonic in ipairs(expected) do
            if not mnemonics[mnemonic] then
                table.insert(found, string.format("aquery must list a target action %s of %s, or the check of the target actions proves nothing",
                                                  mnemonic, label))
            end
        end
        if #exec_actions == 0 then
            table.insert(found, "aquery must list the exec actions of " .. label)
        end
        local recorded = recorded_paths(path.join(out, "repository", "exec", "paths.bzl"))
        local named, strays = 0, {}
        for _, block in ipairs(exec_actions) do
            for _, word in ipairs(host_words(block, recorded)) do
                named = named + 1
                if not word.inside and not strays[word.text] then
                    strays[word.text] = true
                    table.insert(found, string.format("the exec action %s names %s, which is under no path of exec/paths.bzl",
                                                      block:match("Mnemonic: (%S+)"), word.text))
                end
            end
        end
        if named == 0 then
            table.insert(found, "an exec action must name a tool or the SDK of the host, or the check of the exec actions proves nothing")
        end
    end

    -- A binary loads of the C++ runtime what it takes symbols from. An emulated thread-local variable is libc++abi's,
    -- which an image reaches through either library.
    local function check_cxx_runtime(binary)
        local data = macho.read(binary)
        local image = macho.images(data)[1]
        local name = path.filename(binary)
        local loaded = {}
        for _, library in ipairs(image.libraries) do
            if library == LIBCXX or library == LIBCXXABI then
                table.insert(loaded, library)
            end
        end
        table.sort(loaded)
        if table.concat(loaded, " ") ~= table.concat(RUNTIME_OF[name], " ") then
            table.insert(found, string.format("//lib:%s must load of the C++ runtime [%s], and loads [%s]", name,
                                              table.concat(RUNTIME_OF[name], " "), table.concat(loaded, " ")))
        end
        local from = bound_libraries(data, image)[EMUTLS]
        if name == "app" and from ~= LIBCXX and from ~= LIBCXXABI then
            table.insert(found, string.format("//lib:app must bind %s to the C++ runtime, and binds it to %s", EMUTLS,
                                              tostring(from)))
        end
    end

    -- The images of the bundle's Frameworks/ are the ones the application loads, and nothing else is a copy.
    local function check_runtime(bundle)
        local frameworks = path.join(bundle, "Frameworks")
        local carried = {}
        for _, file in ipairs(os.files(path.join(bundle, "**.dylib"))) do
            table.insert(carried, path.relative(file, frameworks))
        end
        table.sort(carried)
        if table.concat(carried, " ") ~= table.concat(CARRIED, " ") then
            table.insert(found, string.format("app.ipa must carry %s in Frameworks/ and no other library, and carries %s",
                                              table.concat(CARRIED, " "), table.concat(carried, " ")))
            return
        end
        local executable = path.join(bundle, "app")
        local loaded = {}
        for _, file in ipairs(table.join({executable}, os.files(path.join(frameworks, "*.dylib")))) do
            local image = macho.images(macho.read(file))[1]
            for _, name in ipairs(image.libraries) do
                local relative = name:match("^@rpath/(.+)$")
                local phone = false
                for _, prefix in ipairs(PHONE) do
                    phone = phone or name:startswith(prefix)
                end
                if relative and (table.contains(CARRIED, relative) or relative == IMPORTED) then
                    loaded[relative] = true
                elseif not phone then
                    table.insert(found, string.format("%s of app.ipa loads %s, which is neither the phone's nor in Frameworks/",
                                                      path.filename(file), name))
                end
            end
            if file ~= executable and image.identity ~= "@rpath/" .. path.filename(file) then
                table.insert(found, string.format("%s of app.ipa must be installed as @rpath/ and its name, and is %s",
                                                  path.filename(file), tostring(image.identity)))
            end
        end
        for _, name in ipairs(table.join(CARRIED, {IMPORTED})) do
            if not loaded[name] then
                table.insert(found, "no image of app.ipa loads " .. name .. ", which it carries")
            end
        end
        local data = macho.read(executable)
        local image = macho.images(data)[1]
        if not table.contains(image.libraries, BACKPORTS) then
            table.insert(found, "the executable of app.ipa must link the installed Backports at " .. BACKPORTS)
        end
        local from = bound_libraries(data, image)[EMUTLS]
        local abi = macho.read(path.join(frameworks, "libc++abi.1.dylib"))
        if (from ~= LIBCXX and from ~= LIBCXXABI) or macho.symbol(data, image, EMUTLS) or
           not macho.symbol(abi, macho.images(abi)[1], EMUTLS) then
            table.insert(found, "the executable of app.ipa must import " .. EMUTLS .. " from the C++ runtime, and " ..
                                LIBCXXABI .. " of the bundle define it")
        end
    end

    -- ld64 signs no armv7 image, so a signature of the executable is the build's own. The libraries have one too.
    local function check_signature(bundle)
        local signing = import("apple.signing", {rootdir = opt.modules, anonymous = true})
        local executable = path.join(bundle, "app")
        for _, file in ipairs(table.join({executable, path.join(bundle, "Frameworks", IMPORTED)},
                                         os.files(path.join(bundle, "Frameworks", "*.dylib")))) do
            -- ldid fails on an image without a signature.
            if not try { function () os.iorunv(opt.ldid, {"-h", file}); return true end } then
                table.insert(found, path.filename(file) .. " of app.ipa must be signed")
                return
            end
        end
        -- What rules_apple declares for an application built for debugging.
        if signing.signed_entitlements(opt.ldid, executable)["get-task-allow"] ~= true then
            table.insert(found, "the signature of app.ipa's executable must carry the entitlements rules_apple declares")
        end
    end

    -- The framework the application imports, made as another build would hand it over: one binary for armv7 and armv7s.
    local function prebuild_framework(workspace)
        local sources = path.join(workspace, "app", "imported")
        local framework = path.join(workspace, "app", "Prebuilt.framework")
        os.mkdir(path.join(framework, "Headers"))
        os.cp(path.join(sources, "Prebuilt.h"), path.join(framework, "Headers", "Prebuilt.h"))
        os.cp(path.join(sources, "Info.plist"), path.join(framework, "Info.plist"))
        local slices = {}
        for _, architecture in ipairs({"armv7", "armv7s"}) do
            local slice = path.join(folder, "Prebuilt-" .. architecture)
            os.vrunv(opt.clang, {"-target", architecture .. "-apple-ios6.0", "-isysroot", opt.sdk, "-Wno-incompatible-sysroot",
                                 "-fuse-ld=" .. opt.ld64, "-nostdlib", "-lSystem", "-dynamiclib", "-install_name",
                                 "@rpath/" .. IMPORTED, "-o", slice, path.join(sources, "prebuilt.c")})
            table.insert(slices, slice)
        end
        os.vrunv(opt.lipo, table.join({"-create"}, slices, {"-output", path.join(framework, "Prebuilt")}))
    end

    -- The imported framework is thinned to the architecture built for, and keeps its headers out of the bundle.
    local function check_imported(bundle)
        local binary = path.join(bundle, "Frameworks", IMPORTED)
        if not os.isfile(binary) then
            table.insert(found, "app.ipa must carry " .. IMPORTED .. " in Frameworks/")
            return false
        end
        local described = os.iorunv(opt.lipo, {"-info", binary}):trim()
        if not described:startswith("Non-fat file:") or not described:endswith("is architecture: armv7") then
            table.insert(found, "the imported framework of app.ipa must be thinned to armv7, and lipo says: " .. described)
        end
        return true
    end

    -- The processing runs xcrun from inside its tool, which aquery does not list, so the action must name both tools.
    local function check_import_action()
        local action = run({"aquery", "mnemonic(ImportedDynamicFrameworkProcessor, deps(//app:app))",
                            "--include_param_files", "--config=revenant"})
        local recorded = io.readfile(path.join(out, "repository", "apple", "paths.bzl"))
        for _, tool in ipairs({"lipo", "bitcode_strip"}) do
            local program = recorded:match("\n" .. tool:upper() .. " = \"([^\"]+)\"")
            if not program or not os.isexec(program) or not action:find(program, 1, true) then
                table.insert(found, string.format("the processing of the imported framework must run the %s of apple/paths.bzl:\n%s",
                                                  tool, action))
            end
        end
    end

    -- The application as it is handed over: the archive, its executable, its libraries and its Info.plist.
    local function check_application()
        local unpacked = path.join(folder, "ipa")
        os.mkdir(unpacked)
        os.runv("unzip", {"-q", path.join(workspace, "bazel-bin", "app", "app.ipa"), "-d", unpacked})
        local bundle = path.join(unpacked, "Payload", "app.app")
        local six = macho.encoded_version("6.0")
        local executable = path.join(bundle, "app")
        local image = macho.images(macho.read(executable))[1]
        if image.architecture ~= "armv7" or image.minimum ~= six then
            table.insert(found, string.format("the executable of app.ipa must be an armv7 image for iOS 6.0, and is %s for %s",
                                              image.architecture, macho.version_text(image.minimum)))
        end
        if not macho.read(executable):find("hello_length", 1, true) then
            table.insert(found, "the executable of app.ipa must carry the function of the Swift library")
        end
        local info = json.decode(os.iorunv("plutil", {"-convert", "json", "-o", "-", path.join(bundle, "Info.plist")}))
        for key, value in pairs({MinimumOSVersion = "6.0", CFBundleIdentifier = "org.example.fixture",
                                 DTPlatformName = "iphoneos"}) do
            if info[key] ~= value then
                table.insert(found, string.format("the Info.plist of app.ipa must say %s %s, and says %s", key, value,
                                                  tostring(info[key])))
            end
        end
        for _, key in ipairs({"DTXcode", "DTXcodeBuild", "BuildMachineOSBuild"}) do
            if info[key] ~= nil then
                table.insert(found, "the Info.plist of app.ipa must not name " .. key .. ", which is of an Xcode or the build machine")
            end
        end
        if os.isfile(path.join(bundle, "embedded.mobileprovision")) then
            table.insert(found, "app.ipa, built without a provisioning profile, must embed none")
        end
        check_swift_bindings(executable)
        -- The PNG file of the fixture is copied into the bundle as it is, with no pngcrush over it.
        local source = path.join(workspace, "app", "Plain.png")
        local copied = path.join(bundle, "Plain.png")
        if not os.isfile(copied) then
            table.insert(found, "app.ipa must carry Plain.png")
        elseif io.readfile(copied, {encoding = "binary"}) ~= io.readfile(source, {encoding = "binary"}) then
            table.insert(found, "the Plain.png of app.ipa must be the PNG file of the fixture, copied as it is")
        end
        if check_imported(bundle) then
            check_runtime(bundle)
            check_signature(bundle)
        end
    end

    -- The icons, launch images and images of an application's asset catalog are loose files of its bundle, which the
    -- build's own tool wrote in the place of actool.
    local function check_catalog_application()
        run({"build", "//assets:catalog_app", "--config=revenant", "--norun_validations"})
        check_actions("//assets:catalog_app", {"AssetCatalogCompile", "ObjcLink", "BundleApp", "ProcessAndSign"})
        local unpacked = path.join(folder, "catalog-ipa")
        os.mkdir(unpacked)
        os.runv("unzip", {"-q", path.join(workspace, "bazel-bin", "assets", "catalog_app.ipa"), "-d", unpacked})
        local bundle = path.join(unpacked, "Payload", "catalog_app.app")
        for _, name in ipairs({"AppIcon57x57.png", "AppIcon57x57@2x.png", "AppIcon72x72~ipad.png", "Art@2x.png",
                               "Group/Circle.png", "Photo.png", "Default.png", "Default-568h@2x.png", "Plain.png",
                               "Plain@2x.png"}) do
            if not os.isfile(path.join(bundle, name)) then
                table.insert(found, "catalog_app.ipa must carry " .. name)
            end
        end
        if os.isfile(path.join(bundle, "Assets.car")) then
            table.insert(found, "catalog_app.ipa must carry no compiled catalog")
        end
        local info = json.decode(os.iorunv("plutil", {"-convert", "json", "-o", "-", path.join(bundle, "Info.plist")}))
        local icons = info.CFBundleIcons or {}
        local primary = (icons.CFBundlePrimaryIcon or {}).CFBundleIconFiles
        local alternate = ((icons.CFBundleAlternateIcons or {}).Plain or {}).CFBundleIconFiles
        if table.concat(primary or {}, " ") ~= "AppIcon29x29 AppIcon57x57" or table.concat(alternate or {}, " ") ~= "Plain" then
            table.insert(found, "the Info.plist of catalog_app.ipa must name its icons, and says " .. json.encode(icons))
        end
    end

    local function check()
        os.cp(fixture, workspace)
        local assets = path.join(os.scriptdir(), "..", "data", "asset_catalog")
        for _, name in ipairs({"Fixture.xcassets", "Plain.alticon"}) do
            os.cp(path.join(assets, name), path.join(workspace, "assets", name))
        end
        -- The one app icon set an application's catalog holds beside its alternate icon folders.
        os.rm(path.join(workspace, "assets", "Fixture.xcassets", "Small.appiconset"))
        prebuild_framework(workspace)
        refused("a folder inside the workspace", path.join(workspace, "out"), workspace, "is inside the application's workspace")
        refused("a folder inside .cache/sources", path.join(folder, ".cache", "sources", "out"), workspace,
                "is inside .cache/sources/")
        without("rules_cc")
        without("platforms")
        local unsupported = copy_without("apple_support")
        refused("a root module with rules_apple and without apple_support", unsupported .. ".toolchain", unsupported,
                "names rules_apple and not apple_support")

        local plain = path.join(folder, "plain.toolchain")
        local served, written = task(plain, copy_without("rules_swift"))
        if not served then
            table.insert(found, "a root module without rules_swift must be served: " .. written)
        elseif os.isdir(path.join(plain, "repository", "swift")) or
               io.readfile(path.join(plain, "revenant.bazelrc")):find("rules_swift", 1, true) then
            table.insert(found, "a root module without rules_swift must get no Swift toolchain")
        end

        local done, log = task(out, workspace)
        if not done then
            table.insert(found, "the task must write the toolchain of the fixture workspace: " .. log)
            return
        end
        local repository_files = table.join(os.files(path.join(out, "repository", "*.bzl")),
                                            os.files(path.join(out, "repository", "swift", "*.bzl")),
                                            os.files(path.join(out, "repository", "apple", "*")),
                                            os.files(path.join(out, "repository", "check", "*")),
                                            {path.join(out, "revenant.bazelrc")})
        for _, file in ipairs(repository_files) do
            local text = io.readfile(file)
            for _, word in ipairs(table.join(UNWANTED_IN_ACTIONS, HOST)) do
                if text:find(word, 1, true) then
                    table.insert(found, string.format("%s must not name %s", path.relative(file, out), word))
                end
            end
        end

        -- A -Wincompatible-sysroot warning becomes an error of the build: the SDK lists the 32-bit architectures.
        run({"build", "//lib:all", "--config=revenant", "--norun_validations", "--copt=-Werror=incompatible-sysroot",
             "--objccopt=-Werror=incompatible-sysroot", "--linkopt=-Werror=incompatible-sysroot"})
        check_actions("//lib:all", {"ObjcCompile", "CppCompile", "SwiftCompile", "CppLink", "CheckImports"})

        local base = run({"info", "output_base", "--config=revenant"}):trim()
        local external = os.dirs(path.join(base, "external", "*"))
        local injected = false
        for _, one in ipairs(external) do
            local name = path.filename(one)
            injected = injected or name:endswith("+revenant_ios")
            for _, unwanted in ipairs(HOST_REPOSITORIES) do
                if name:endswith("+" .. unwanted) then
                    table.insert(found, "the build must not load the repository " .. name)
                end
            end
        end
        if not injected then
            table.insert(found, "the output base " .. base .. " must hold the injected repository")
        end

        local six = macho.encoded_version("6.0")
        local binaries = path.join(workspace, "bazel-bin", "lib")
        for _, name in ipairs({"libcounter.a", "libgreeter.lo"}) do
            describe(name, six, macho.recorded_minimums(path.join(binaries, name), "armv7"))
        end
        local counter = macho.read(path.join(binaries, "libcounter.a"))
        if not counter:find("___emutls_get_address", 1, true) or counter:find("__thread_vars", 1, true) then
            table.insert(found, "the thread-local variable of libcounter.a must be emulated: a call of __emutls_get_address and no __thread_vars section")
        end
        for name, _ in pairs(RUNTIME_OF) do
            check_cxx_runtime(path.join(binaries, name))
        end
        local app = macho.read(path.join(binaries, "app"))
        local image = macho.images(app)[1]
        if image.architecture ~= "armv7" or image.minimum ~= six then
            table.insert(found, string.format("app must be an armv7 image for iOS 6.0, and is %s for %s",
                                              image.architecture, macho.version_text(image.minimum)))
        end
        local swift_app = path.join(binaries, "swift_app")
        describe("swift_app", six, macho.recorded_minimums(swift_app, "armv7"))
        describe("libhello.a", six, macho.recorded_minimums(path.join(binaries, "libhello.a"), "armv7"))
        if not macho.read(swift_app):find("hello_length", 1, true) then
            table.insert(found, "swift_app must carry the function of the Swift library")
        end
        check_swift_bindings(swift_app)
        if not app:find("Greeter", 1, true) then
            table.insert(found, "app must carry the Objective-C class of the alwayslink library")
        end

        -- fastbuild has the link drop the debug symbols, so -x, which takes the local ones, shows the strip at work.
        run({"build", "//lib:app.stripped", "--stripopt=-x", "--config=revenant", "--norun_validations"})
        local stripped = path.join(binaries, "app.stripped")
        describe("app.stripped", six, macho.recorded_minimums(stripped, "armv7"))
        local method = "-[Greeter greeting]"
        if not macho.read(path.join(binaries, "app")):find(method, 1, true) or macho.read(stripped):find(method, 1, true) then
            table.insert(found, "app must name the local symbol " .. method .. " and app.stripped, stripped with -x, must not")
        end

        -- Last: ios_application builds in a configuration of its own, which takes bazel-bin with it.
        run({"build", "//app:app", "--config=revenant", "--norun_validations"})
        check_actions("//app:app", {"ObjcCompile", "SwiftCompile", "ObjcLink", "CompileRootInfoPlist", "BundleApp",
                                    "ProcessAndSign", "ImportedDynamicFrameworkProcessor", "SwiftStdlibCopy",
                                    "CheckImports", "CopyPng"})
        check_import_action()
        check_application()
        check_catalog_application()
    end

    made.run_checks(check)
    return found
end
