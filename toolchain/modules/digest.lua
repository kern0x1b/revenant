import("byteorder", {rootdir = os.scriptdir()})

local function long_bracket(source, at)
    return source:match("^%[(=*)%[", at)
end

local KEY_POLICIES = {["set_policy(\"package.links_dependencies\", true)"] = true}
local KEY_MARK = "^,[ \t]*images_only[ \t]*=[ \t]*true"

function stripped(source)
    local out, line = {}, {}
    local at, size = 1, #source
    local function flush()
        local text = table.concat(line):gsub("^%s+", ""):gsub("%s+$", "")
        if text ~= "" and not KEY_POLICIES[text] then
            table.insert(out, text)
        end
        line = {}
    end
    while at <= size do
        local char = source:sub(at, at)
        if source:sub(at, at + 1) == "--" then
            local level = source:match("^%-%-%[(=*)%[", at)
            if level then
                local close = "]" .. level .. "]"
                local found = source:find(close, at, true)
                at = found and found + #close or size + 1
            else
                at = source:find("\n", at, true) or size + 1
            end
        elseif char == '"' or char == "'" then
            local cursor = at + 1
            while cursor <= size do
                local next = source:sub(cursor, cursor)
                if next == "\\" then
                    cursor = cursor + 2
                elseif next == char then
                    break
                else
                    cursor = cursor + 1
                end
            end
            table.insert(line, source:sub(at, cursor))
            at = cursor + 1
        elseif char == "[" and long_bracket(source, at) then
            local close = "]" .. long_bracket(source, at) .. "]"
            local found = source:find(close, at, true)
            local last = found and found + #close - 1 or size
            table.insert(line, source:sub(at, last))
            at = last + 1
        elseif char == "," and source:match(KEY_MARK .. "%f[^%w_]", at) then
            at = at + #source:match(KEY_MARK, at)
        elseif char == "\n" then
            flush()
            at = at + 1
        else
            table.insert(line, char)
            at = at + 1
        end
    end
    flush()
    return table.concat(out, "\n")
end

local RECIPES = {
    {folder = "packages/s/swift-runtime", variable = "swift_runtime_sources_digest",
     inputs = {"packages/s/swift-runtime/xmake.lua", "toolchain/modules/apple/shared_runtime.lua",
               "toolchain/modules/apple/compat.lua", "toolchain/modules/apple/dyld.lua", "toolchain/modules/apple/flat_classes.lua",
               "toolchain/modules/apple/lowered.lua", "toolchain/modules/apple/runtime_guards.lua", "toolchain/modules/apple/swift_interface.lua",
               "toolchain/modules/apple/runtime_reads.lua",
               "toolchain/modules/apple/library_versions.lua",
               "toolchain/src/swift-runtime/**",
               "toolchain/modules/apple/gyb.lua",
               "packages/s/swift-runtime/patches/**.patch", "packages/s/swift/xmake.lua", "packages/s/swift/patches/**.patch",
               "toolchain/src/apple-compat/src/*.c", "toolchain/src/apple-compat/src/*.h", "toolchain/src/apple-compat/include/revenant/*.h"},
     computed = "runtime_reads"},
    {folder = "packages/f/ffmpeg-hevc", variable = "ffmpeg_hevc_sources_digest",
     inputs = {"packages/f/ffmpeg-hevc/xmake.lua", "toolchain/modules/apple/shared_runtime.lua"}},
    {folder = "packages/l/libcxx", variable = "libcxx_sources_digest",
     inputs = {"packages/l/libcxx/xmake.lua", "packages/l/libcxx/patches/*.patch", "toolchain/modules/apple/shared_runtime.lua",
               "toolchain/src/apple-compat/src/*.c", "toolchain/src/apple-compat/src/*.h", "toolchain/src/apple-compat/include/revenant/*.h"}},
    {folder = "packages/b/boringssl", variable = "boringssl_sources_digest",
     inputs = {"packages/b/boringssl/xmake.lua", "packages/b/boringssl/patches/*.patch"}},
    {folder = "packages/s/swiftui", variable = "swiftui_sources_digest",
     inputs = {"packages/s/swiftui/xmake.lua", "frameworks/SwiftUI/xmake.lua", "frameworks/SwiftUI/src/*"}},
    {folder = "packages/a/appintents", variable = "appintents_sources_digest",
     inputs = {"packages/a/appintents/xmake.lua", "frameworks/Backports/src/Swift/xmake.lua", "toolchain/modules/apple/wrapper.lua", "toolchain/modules/apple/library_versions.lua", "frameworks/Backports/src/AppIntents/*"}},
    {folder = "packages/a/activitykit", variable = "activitykit_sources_digest",
     inputs = {"packages/a/activitykit/xmake.lua", "frameworks/Backports/src/Swift/xmake.lua", "toolchain/modules/apple/wrapper.lua", "toolchain/modules/apple/library_versions.lua", "frameworks/Backports/src/ActivityKit/*"}},
    {folder = "packages/t/tipkit", variable = "tipkit_sources_digest",
     inputs = {"packages/t/tipkit/xmake.lua", "frameworks/Backports/src/Swift/xmake.lua", "toolchain/modules/apple/wrapper.lua", "toolchain/modules/apple/library_versions.lua", "frameworks/Backports/src/TipKit/*"}},
    {folder = "packages/s/storekit", variable = "storekit_sources_digest",
     inputs = {"packages/s/storekit/xmake.lua", "frameworks/Backports/src/Swift/xmake.lua", "toolchain/modules/apple/wrapper.lua", "toolchain/modules/apple/library_versions.lua", "frameworks/Backports/src/StoreKit/*"}},
    {folder = "packages/a/authenticationservices", variable = "authenticationservices_sources_digest",
     inputs = {"packages/a/authenticationservices/xmake.lua", "frameworks/Backports/src/Swift/xmake.lua", "toolchain/modules/apple/wrapper.lua", "toolchain/modules/apple/library_versions.lua", "frameworks/Backports/src/AuthenticationServices/Updater/*"}},
    {folder = "packages/w/widgetkit", variable = "widgetkit_sources_digest",
     inputs = {"packages/w/widgetkit/xmake.lua", "frameworks/Backports/src/Swift/xmake.lua", "toolchain/modules/apple/wrapper.lua", "toolchain/modules/apple/library_versions.lua", "frameworks/Backports/src/WidgetKit/*"}},
    {folder = "packages/c/createml", variable = "createml_sources_digest",
     inputs = {"packages/c/createml/xmake.lua", "frameworks/Backports/src/Swift/xmake.lua", "toolchain/modules/apple/wrapper.lua", "toolchain/modules/apple/library_versions.lua", "frameworks/Backports/src/TabularData/*",
               "frameworks/Backports/src/CoreML/*.swift", "frameworks/Backports/src/CoreML/RevenantCoreML.h",
               "frameworks/Backports/src/CreateMLComponents/*", "frameworks/Backports/src/CreateML/*"}},
    {folder = "packages/m/musickit", variable = "musickit_sources_digest",
     inputs = {"packages/m/musickit/xmake.lua", "frameworks/Backports/src/Swift/xmake.lua", "toolchain/modules/apple/wrapper.lua", "toolchain/modules/apple/library_versions.lua", "frameworks/Backports/src/MusicKit/*",
               "frameworks/Backports/src/MusicKit/include/*"}},
    {folder = "packages/s/swift-data", variable = "swift_data_sources_digest",
     inputs = {"packages/s/swift-data/xmake.lua", "frameworks/Backports/src/Swift/xmake.lua", "toolchain/modules/apple/wrapper.lua", "toolchain/modules/apple/library_versions.lua", "frameworks/Backports/src/SwiftData/*"}},
    {folder = "packages/a/apple-compat", variable = "apple_compat_sources_digest",
     inputs = {"packages/a/apple-compat/xmake.lua", "toolchain/src/apple-compat/xmake.lua", "toolchain/src/apple-compat/src/*",
               "toolchain/src/apple-compat/include/revenant/*", "toolchain/modules/apple/compat.lua", "toolchain/modules/package_recipes.lua"}},
    {folder = "packages/s/swift-embedded", variable = "swift_embedded_sources_digest",
     inputs = {"packages/s/swift-embedded/xmake.lua", "toolchain/src/swift-embedded/xmake.lua", "toolchain/modules/apple/swift.lua", "toolchain/modules/apple/gyb.lua", "toolchain/modules/apple/wrapper.lua", "toolchain/modules/apple/library_versions.lua",
               "packages/s/swift/xmake.lua", "packages/s/swift/patches/**.patch"}},
    {folder = "packages/s/swift-crypto", variable = "swift_crypto_sources_digest",
     inputs = {"packages/s/swift-crypto/xmake.lua", "packages/s/swift-crypto/patches/*.patch", "packages/s/swift-crypto/patches/swift-asn1/*.patch",
               "toolchain/src/apple-compat/src/memset_s.c", "toolchain/src/apple-compat/src/objc_opt_self.c",
               "toolchain/src/apple-compat/src/objc_allocWithZone.c", "toolchain/src/apple-compat/include/revenant/*.h"}},
    {folder = "packages/s/swift-system", variable = "swift_system_sources_digest",
     inputs = {"packages/s/swift-system/xmake.lua", "packages/s/swift-system/patches/*.patch",
               "toolchain/src/apple-compat/src/openat.c", "toolchain/src/apple-compat/src/unlinkat.c",
               "toolchain/src/apple-compat/src/fdopendir.c", "toolchain/src/apple-compat/src/fstatat.c",
               "toolchain/src/apple-compat/include/revenant/*.h"}},
    {folder = "packages/i/iphoneos-sdk", variable = "iphoneos_sdk_additions_digest",
     -- the crt objects are linked with ld64 at install, so an ld64 change must rebuild the sdk too
     inputs = {"packages/i/iphoneos-sdk/xmake.lua", "packages/l/ld64/xmake.lua", "packages/l/ld64/patches/**", "toolchain/modules/apple/sdk.lua", "toolchain/modules/apple/sdkstubs.lua", "toolchain/src/iphoneos-sdk/usr/**",
               "toolchain/src/iphoneos-sdk/arclite/*", "toolchain/src/iphoneos-sdk/blocks/*", "toolchain/src/iphoneos-sdk/markers/*",
               "toolchain/src/iphoneos-sdk/inventory/*"}},
    {folder = "packages/r/realityfoundation", variable = "realityfoundation_sources_digest",
     inputs = {"packages/r/realityfoundation/xmake.lua", "frameworks/Backports/src/Swift/xmake.lua", "toolchain/modules/apple/wrapper.lua", "toolchain/modules/apple/library_versions.lua",
               "frameworks/Backports/tools/apinotes.lua", "frameworks/Backports/src/RealityFoundation/*.swift"}},
    {folder = "packages/r/realitykit", variable = "realitykit_sources_digest",
     inputs = {"packages/r/realitykit/xmake.lua", "frameworks/Backports/src/Swift/xmake.lua", "toolchain/modules/apple/wrapper.lua", "toolchain/modules/apple/library_versions.lua",
               "frameworks/Backports/tools/apinotes.lua", "frameworks/Backports/src/RealityKit/*.swift"}},
    {folder = "packages/s/spatial", variable = "spatial_sources_digest",
     inputs = {"packages/s/spatial/xmake.lua", "frameworks/Backports/src/Swift/xmake.lua", "toolchain/modules/apple/wrapper.lua", "toolchain/modules/apple/library_versions.lua",
               "frameworks/Backports/src/Spatial/*.swift", "frameworks/Backports/tools/spatial_float.lua"}},
    {folder = "packages/c/cloudkit", variable = "cloudkit_sources_digest",
     inputs = {"packages/c/cloudkit/xmake.lua", "frameworks/Backports/src/Swift/xmake.lua", "toolchain/modules/apple/wrapper.lua", "toolchain/modules/apple/library_versions.lua",
               "frameworks/Backports/src/CloudKit/*.swift"}},
    {folder = "packages/i/iosurface", variable = "iosurface_sources_digest",
     inputs = {"packages/i/iosurface/xmake.lua", "frameworks/Backports/src/Swift/xmake.lua", "toolchain/modules/apple/wrapper.lua", "toolchain/modules/apple/library_versions.lua",
               "frameworks/Backports/src/IOSurface/*.swift"}},
    {folder = "packages/w/weatherkit", variable = "weatherkit_sources_digest",
     inputs = {"packages/w/weatherkit/xmake.lua", "frameworks/Backports/src/Swift/xmake.lua", "toolchain/modules/apple/wrapper.lua", "toolchain/modules/apple/library_versions.lua",
               "frameworks/Backports/src/WeatherKit/*.swift"}},
    {folder = "packages/n/network", variable = "network_sources_digest",
     inputs = {"packages/n/network/xmake.lua", "frameworks/Backports/src/Swift/xmake.lua", "frameworks/Backports/src/Swift/cmodule_flags.lua", "toolchain/modules/apple/wrapper.lua", "toolchain/modules/apple/library_versions.lua",
               "frameworks/Backports/src/Network/*.swift", "frameworks/Backports/src/Network/RevenantNetworkC/*"}},
    {folder = "packages/t/translation", variable = "translation_sources_digest",
     inputs = {"packages/t/translation/xmake.lua", "frameworks/Backports/src/Swift/xmake.lua", "toolchain/modules/apple/wrapper.lua", "toolchain/modules/apple/library_versions.lua",
               "frameworks/Backports/src/Translation/*.swift"}},
    {folder = "packages/u/uniformtypeidentifiers", variable = "uniformtypeidentifiers_sources_digest",
     inputs = {"packages/u/uniformtypeidentifiers/xmake.lua", "frameworks/Backports/src/Swift/xmake.lua", "frameworks/Backports/src/Swift/uti_stub.lua",
               "toolchain/modules/apple/wrapper.lua", "toolchain/modules/apple/library_versions.lua", "frameworks/Backports/src/UniformTypeIdentifiers/*.swift"}},
    {folder = "packages/c/cryptokit", variable = "cryptokit_sources_digest",
     inputs = {"packages/c/cryptokit/xmake.lua", "frameworks/Backports/src/Swift/xmake.lua", "toolchain/modules/apple/wrapper.lua", "toolchain/modules/apple/library_versions.lua",
               "frameworks/Backports/src/CryptoKit/*.swift"}},
    {folder = "packages/b/backports", variable = "backports_sources_digest",
     inputs = {"packages/b/backports/xmake.lua", "toolchain/modules/apple/wrapper.lua", "toolchain/modules/apple/library_versions.lua", "toolchain/modules/apple/backports_package.lua",
               "toolchain/modules/apple/webkit_engine_package.lua",
               "frameworks/Backports/xmake.lua", "frameworks/Backports/tools/**", "frameworks/Backports/src/**", "toolchain/modules/package_recipes.lua"}}
}

-- Every other recipe with a patches/ or port/ folder gets an entry by this rule: its xmake.lua, the
-- bytes of its patches and of its port folder, except its digest.lua, which is the output. An explicit
-- entry above lists extra inputs of its own and wins. The variable is the folder's name with
-- "sources_digest" after it, which is the name the recipe's readonly sources config reads.
local function derived(root, explicit)
    local entries = {}
    for _, xmake in ipairs(os.files(path.join(root, "packages", "*", "*", "xmake.lua"))) do
        local folder = path.relative(path.directory(xmake), root)
        local name = path.filename(folder)
        if not explicit[folder] then
            local inputs = {folder .. "/xmake.lua"}
            local extra = {}
            for _, file in ipairs(os.files(path.join(root, folder, "patches", "*"))) do
                table.insert(extra, path.relative(file, root))
            end
            for _, file in ipairs(os.files(path.join(root, folder, "port", "*"))) do
                if path.filename(file) ~= "digest.lua" then
                    table.insert(extra, path.relative(file, root))
                end
            end
            if #extra > 0 then
                byteorder.sort(extra)
                for _, input in ipairs(extra) do
                    table.insert(inputs, input)
                end
                table.insert(entries, {folder = folder, variable = name:gsub("-", "_") .. "_sources_digest", inputs = inputs})
            end
        end
    end
    table.sort(entries, function (left, right) return byteorder.less(left.folder, right.folder) end)
    return entries
end

-- opt.explicit = false: derive the entries of root only, for a fixture root that holds none of the explicit recipes
function recipes(root, opt)
    root = root or path.join(os.scriptdir(), "..", "..")
    local explicit = {}
    for _, recipe in ipairs(RECIPES) do
        explicit[recipe.folder] = true
    end
    local all = {}
    if not (opt and opt.explicit == false) then
        for _, recipe in ipairs(RECIPES) do
            -- an entry whose recipe is gone is a stale digest: fail here, do not skip it
            assert(os.isfile(path.join(root, recipe.folder, "xmake.lua")), "digest entry " .. recipe.folder .. " has no recipe: remove the entry or restore the recipe")
            table.insert(all, recipe)
        end
    end
    for _, recipe in ipairs(derived(root, explicit)) do
        table.insert(all, recipe)
    end
    return all
end

local function computed_text(name)
    if name == "runtime_reads" then
        local reads = import("apple.runtime_reads", {anonymous = true})
        return reads.digest(import("workspace", {anonymous = true}).sdk())
    end
    raise("%s is not a computed digest input", name)
end

function recipe_digest(root, recipe)
    return sources(root, recipe.inputs, recipe.computed and computed_text(recipe.computed) or nil)
end

function sources(root, inputs, computed)
    local digests = {}
    for _, input in ipairs(inputs) do
        local files = {path.join(root, input)}
        if input:find("*", 1, true) then
            files = os.files(path.join(root, input))
            byteorder.sort(files)
        end
        for _, file in ipairs(files) do
            local text = io.readfile(file)
            if file:endswith(".lua") then
                text = stripped(text)
            end
            local name = input:find("*", 1, true) and path.relative(file, root) or input
            table.insert(digests, name .. "=" .. hash.strhash128(#text > 0 and text or "\0empty"))
        end
    end
    if computed then
        table.insert(digests, "computed=" .. computed)
    end
    return hash.strhash128(table.concat(digests, ";"))
end

function digest_file(recipe, value)
    return string.format("%s = \"%s\"\n", recipe.variable, value)
end
