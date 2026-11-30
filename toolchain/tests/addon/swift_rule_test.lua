function failures(opt)
    local found = {}
    local text = io.readfile(path.join(opt.modules, "..", "rules", "swift", "xmake.lua"))
    local guard = text:find("if not package then", 1, true)
    local indexed = text:find("local swiftc = table.wrap((package:envs()", 1, true)
    if not guard or not indexed or guard > indexed
        or not text:find("needs swift-runtime or swift-embedded installed", 1, true) then
        table.insert(found, "a Swift target with neither swift-runtime nor swift-embedded installed must raise a message that names the package, before the rule indexes the package's envs")
    end
    if not text:find('target:add("scarflags", "-cr"', 1, true) then
        table.insert(found, "a static library of Swift is archived by the Swift language's archiver, whose flags (scarflags) are empty: given the library's path and no -cr, ar reads the path as options")
    end
    local hook = text:match("before_link%(function %(target%)(.-)\n    end%)") or ""
    if not hook:find("target:orderdeps()", 1, true) or not hook:find("swift.objectfile", 1, true) then
        table.insert(found, "a program whose Swift is all in a library must name the runtime libraries that library imports, or they come after the frameworks on the link line and bind to the system's Foundation")
    end
    if not hook:find("if not runtime then", 1, true) or hook:find('requireconf("configs", "shared")) then\n            return', 1, true) then
        table.insert(found, "a program that carries the runtime links what it imports as one that shares it does: before_link must not return for a runtime that is not shared, or the package names every library for it and it carries the ones it never imports")
    end
    if not hook:find(":objectfiles()", 1, true) then
        table.insert(found, "before_link must read the imports of the objects added with add_files, which Swift compiled outside the build is")
    end
    if not text:find('target:set("policy", "build.fence", true)', 1, true) or not text:find("-emit-objc-header", 1, true) then
        table.insert(found, "a target that has the compiler write an Objective-C header must be built before what depends on it compiles, or the Objective-C finds no header")
    end
    local search = io.readfile(path.join(opt.modules, "apple", "swift_search.lua"))
    local loop = search:match("for _, dependency in ipairs%(target:orderpkgs%(%)%) do(.-)\n    end") or ""
    if not text:find('import("@self.apple.swift_search").search_flags(target)', 1, true) then
        table.insert(found, "the rule must take the dependencies' Swift modules and plugins from apple/swift_search.lua, which the Swift SDK bundle reads too")
    end
    if not loop:find("REVENANT_SWIFT_MODULES", 1, true) then
        table.insert(found, "a port compiles against every dependency's Swift modules, read from the dependencies' REVENANT_SWIFT_MODULES")
    end
    if not loop:find("REVENANT_SWIFT_PLUGINS", 1, true) then
        table.insert(found, "a port cannot expand a macro a dependency ships: the rule must read every dependency's REVENANT_SWIFT_PLUGINS and pass each as a -plugin-path, the way it passes REVENANT_SWIFT_MODULES as -I, or @Model and every other macro of ours is unreachable from a port")
    end
    if not search:find('{"-plugin-path", folder}', 1, true) then
        table.insert(found, "a collected plugin directory must reach the compiler as -plugin-path, which is what a #externalMacro's module: name is resolved against")
    end
    local runtime = io.readfile(path.join(opt.modules, "..", "..", "packages", "s", "swift-runtime", "xmake.lua"))
    if not runtime:find("compiler:version_str() ~= package:version_str()", 1, true) then
        table.insert(found, "a swift-runtime must be built with the compiler of its own Swift version, and a mismatch must stop the install")
    end
    local digest = import("digest", {rootdir = opt.modules, anonymous = true})
    for _, folder in ipairs({"packages/s/swift-runtime", "packages/s/swift-embedded"}) do
        local inputs = {}
        for _, recipe in ipairs(digest.recipes()) do
            if recipe.folder == folder then
                inputs = recipe.inputs
            end
        end
        if not table.contains(inputs, "packages/s/swift/xmake.lua") or not table.contains(inputs, "packages/s/swift/patches/**.patch") then
            table.insert(found, folder .. " is built by the compiler of the swift package, so its digest must name the recipe and patches of packages/s/swift: a changed compiler then gives a new install, rather than one that keeps the compiler it replaced")
        end
    end
    return found
end
