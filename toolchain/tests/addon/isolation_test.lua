local PRODUCTS = {Backports = true, SwiftUI = true, WebKit = true, ReactNative = true}
local SELF = "toolchain/tests/addon/isolation_test.lua"

local ALLOWED = {
    "frameworks/Backports/tests/attributed_string_markdown_test.lua|toolchain",
    "frameworks/Backports/tests/compression_roundtrip_test.lua|packages",
    "frameworks/Backports/tests/date_format_style_test.lua|toolchain",
    "frameworks/Backports/tests/emulate/networktls/networktls.lua|toolchain",
    "frameworks/Backports/tests/emulate/networktls/networktls.lua|toolchain",
    "frameworks/Backports/tests/emulate/networktls/xmake.lua|toolchain",
    "frameworks/Backports/tests/emulate/networktls/xmake.lua|toolchain",
    "frameworks/Backports/tests/emulate/networktls/xmake.lua|toolchain",
    "frameworks/Backports/tests/emulate/tlsprobe/tlsprobe.lua|toolchain",
    "frameworks/Backports/tests/emulate/tlsprobe/xmake.lua|toolchain",
    "frameworks/Backports/tests/emulate/tlsprobe/xmake.lua|toolchain",
    "frameworks/Backports/tests/emulate/tlsprobe/xmake.lua|toolchain",
    "frameworks/Backports/tests/file_handle_swift_test.lua|toolchain",
    "frameworks/Backports/tests/libsystem_at_test.lua|toolchain",
    "frameworks/Backports/tests/libsystem_dispatch_test.lua|toolchain",
    "frameworks/Backports/tests/libsystem_unfair_test.lua|toolchain",
    "frameworks/Backports/tests/locale_language_test.lua|toolchain",
    "frameworks/Backports/tests/presentation_intent_test.lua|toolchain",
    "frameworks/Backports/tests/symbol_effects_oracle_test.lua|toolchain",
    "frameworks/Backports/tests/url_percent_encoded_test.lua|toolchain",
    "frameworks/Backports/tests/url_percent_encoded_test.lua|toolchain",
    "frameworks/Backports/tools/memo.lua|toolchain/modules",
    "frameworks/ReactNative/examples/host.lua|toolchain",
    "frameworks/ReactNative/examples/host.lua|toolchain",
    "frameworks/ReactNative/src/host/xmake.lua|packages/r/react-native/patches/ios6-weak-guards.patch",
    "frameworks/ReactNative/tools/host_install.lua|\"$1\"/xmake-global/.xmake/packages/l/ldid/*/*/bin/ldid",
    "frameworks/ReactNative/tools/host_install.lua|\"$1\"/xmake-global/.xmake/packages/l/ldid/*/*/bin/ldid",
    "frameworks/ReactNative/tools/inputs.lua|toolchain",
    "frameworks/ReactNative/tools/inputs.lua|toolchain",
    "frameworks/ReactNative/tools/inputs.lua|toolchain",
    "frameworks/ReactNative/tools/inputs.lua|toolchain",
    "frameworks/ReactNative/tools/inputs.lua|toolchain",
    "frameworks/ReactNative/tools/inputs.lua|toolchain",
    "frameworks/ReactNative/tools/isolate.lua|toolchain",
    "frameworks/ReactNative/tools/isolate.lua|toolchain",
    "frameworks/ReactNative/tools/isolate.lua|packages",
    "frameworks/ReactNative/tools/isolate.lua|packages",
    "frameworks/ReactNative/tools/isolate.lua|packages",
    "frameworks/ReactNative/tools/isolate.lua|packages",
    "frameworks/ReactNative/tools/isolate.lua|packages",
    "frameworks/ReactNative/tools/isolate.lua|packages",
    "frameworks/ReactNative/tools/isolate.lua|toolchain",
    "frameworks/ReactNative/tools/module_build.lua|packages",
    "frameworks/ReactNative/tools/module_build_measure.lua|packages",
    "frameworks/ReactNative/tools/module_build_measure.lua|packages/",
    "frameworks/ReactNative/tools/patch_wire.lua|packages",
    "frameworks/ReactNative/tools/patch_wire.lua|packages/<first",
    "frameworks/SwiftUI/tools/device.lua|toolchain",
    "frameworks/SwiftUI/tools/device.lua|toolchain",
    "frameworks/WebKit/src/platform/safari/xmake.lua|toolchain",
    "frameworks/WebKit/src/platform/safari/xmake.lua|toolchain",
    "frameworks/WebKit/tools/lib/tree.lua|packages",
    "frameworks/WebKit/tools/lib/tree.lua|packages",
    "frameworks/WebKit/tools/port_delta.lua|packages/w/webkit/patches",
    "toolchain/modules/revenant/apple/backports.lua|Backports",
    "toolchain/modules/revenant/apple/backports.lua|Backports",
    "toolchain/modules/revenant/apple/backports.lua|frameworks",
    "toolchain/modules/revenant/apple/backports.lua|frameworks",
    "toolchain/modules/revenant/apple/lowered.lua|Backports",
    "toolchain/modules/revenant/apple/lowered.lua|Backports",
    "toolchain/modules/revenant/apple/lowered.lua|Backports",
    "toolchain/modules/revenant/apple/lowered.lua|Backports",
    "toolchain/modules/revenant/apple/lowered.lua|WebKit",
    "toolchain/modules/revenant/apple/lowered.lua|WebKit",
    "toolchain/modules/revenant/apple/lowered.lua|WebKit",
    "toolchain/modules/revenant/apple/lowered.lua|WebKit",
    "toolchain/modules/revenant/apple/lowered.lua|WebKit.framework",
    "toolchain/modules/revenant/apple/lowered.lua|WebKit.framework",
    "toolchain/modules/revenant/apple/lowered.lua|WebKit.framework",
    "toolchain/modules/revenant/apple/lowered.lua|WebKit.framework",
    "toolchain/modules/revenant/apple/lowered.lua|frameworks",
    "toolchain/modules/revenant/apple/lowered.lua|frameworks",
    "toolchain/modules/revenant/apple/lowered.lua|frameworks",
    "toolchain/modules/revenant/apple/lowered.lua|frameworks",
    "toolchain/modules/revenant/apple/lowered.lua|frameworks/Backports/src:",
    "toolchain/modules/revenant/apple/lowered.lua|frameworks/Backports/tests/device_members_test.lua",
    "toolchain/modules/revenant/apple/lowered.lua|frameworks/Backports/tests/lowered_members_test.lua",
    "toolchain/modules/revenant/apple/lowered.lua|frameworks/Backports/tests/lowered_members_test.lua",
    "toolchain/modules/revenant/apple/lowered.lua|frameworks/Backports/tools/device_members.lua;",
    "toolchain/modules/revenant/apple/lowered.lua|frameworks/Backports/tools/lowered_members.lua;",
    "toolchain/modules/revenant/apple/lowered.lua|frameworks/Backports/tools/shadowed_classes.lua",
    "toolchain/modules/revenant/apple/platform.lua|Backports",
    "toolchain/modules/revenant/apple/platform.lua|Backports",
    "toolchain/modules/revenant/apple/platform.lua|Backports",
    "toolchain/modules/revenant/apple/platform.lua|frameworks/WebKit",
    "toolchain/modules/revenant/apple/requirements.lua|Backports",
    "toolchain/modules/revenant/apple/runtime_guards.lua|(frameworks/Backports/src/Photos/PHPickerConfiguration14.m),",
    "toolchain/modules/revenant/apple/runtime_guards.lua|(frameworks/Backports/src/Photos/PHPickerFilter14.m),",
    "toolchain/modules/revenant/apple/runtime_guards.lua|(frameworks/Backports/src/Photos/PHPickerResult14.m),",
    "toolchain/modules/revenant/apple/runtime_reads.lua|Backports",
    "toolchain/modules/revenant/apple/runtime_reads.lua|frameworks",
    "toolchain/modules/revenant/cache.lua|frameworks",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/**",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/ActivityKit/*",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/AppIntents/*",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/AuthenticationServices/Updater/*",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/CloudKit/*.swift",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/CoreML/*.swift",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/CoreML/RevenantCoreML.h",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/CreateML/*",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/CreateMLComponents/*",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/CryptoKit/*.swift",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/IOSurface/*.swift",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/MusicKit/*",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/MusicKit/include/*",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Network/*.swift",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Network/RevenantNetworkC/*",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/RealityFoundation/*.swift",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/RealityKit/*.swift",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Spatial/*.swift",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/StoreKit/*",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Swift/cmodule_flags.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Swift/uti_stub.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Swift/xmake.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Swift/xmake.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Swift/xmake.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Swift/xmake.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Swift/xmake.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Swift/xmake.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Swift/xmake.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Swift/xmake.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Swift/xmake.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Swift/xmake.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Swift/xmake.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Swift/xmake.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Swift/xmake.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Swift/xmake.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Swift/xmake.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Swift/xmake.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Swift/xmake.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Swift/xmake.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Swift/xmake.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/SwiftData/*",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/TabularData/*",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/TipKit/*",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/Translation/*.swift",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/UniformTypeIdentifiers/*.swift",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/WeatherKit/*.swift",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/src/WidgetKit/*",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/tools/**",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/tools/apinotes.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/tools/apinotes.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/tools/spatial_float.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/Backports/xmake.lua",
    "toolchain/modules/revenant/digest.lua|frameworks/SwiftUI/src/*",
    "toolchain/modules/revenant/digest.lua|frameworks/SwiftUI/xmake.lua",
    "toolchain/rules/apple-ios/xmake.lua|Backports",
    "toolchain/rules/apple-ios/xmake.lua|frameworks",
    "toolchain/src/guest/xmake.lua|Backports",
    "toolchain/src/guest/xmake.lua|SwiftUI",
    "toolchain/src/guest/xmake.lua|frameworks",
    "toolchain/src/guest/xmake.lua|frameworks",
    "toolchain/tests/addon/callkit_screen_test.lua|Backports",
    "toolchain/tests/addon/callkit_screen_test.lua|frameworks",
    "toolchain/tests/addon/nested_project_test.lua|frameworks",
    "toolchain/tests/addon/webkit_engine_package_test.lua|WebKit",
    "toolchain/tests/addon/webkit_engine_package_test.lua|frameworks",
    "toolchain/tests/addon/wrapper_test.lua|frameworks",
    "toolchain/tests/addon/wrapper_test.lua|frameworks",
    "toolchain/tests/addon/wrapper_test.lua|frameworks",
    "toolchain/tests/emulate/baseline/xmake.lua|../../../../frameworks/Backports/src/CoreText/CTDrawBaselineOffset7.m",
    "toolchain/tests/emulate/baseline/xmake.lua|../../../../frameworks/Backports/src/UIKit/NSAttributedString+BaselineOffset7.m",
    "toolchain/tests/packages/backports_install.lua|frameworks/Backports/README.md",
    "toolchain/tests/swiftui/consumer/run.lua|SwiftUI.swiftinterface",
    "toolchain/tests/swiftui/consumer/run.lua|SwiftUI.swiftmodule",
}

local function literals(source)
    local found = {}
    local position = 1
    while true do
        local start = source:find("[%-\"'%[%a_]", position)
        if not start then
            break
        end
        local character = source:sub(start, start)
        if source:sub(start, start + 1) == "--" then
            local level = source:match("^%[(=*)%[", start + 2)
            if level then
                local _, closing = source:find("]" .. level .. "]", start + 4 + #level, true)
                position = (closing or #source) + 1
            else
                position = (source:find("\n", start, true) or #source) + 1
            end
        elseif character == "\"" or character == "'" then
            local index = start + 1
            local finish
            while true do
                local hit = source:find("[\\\n" .. character .. "]", index)
                if not hit then
                    break
                end
                local hitchar = source:sub(hit, hit)
                if hitchar == "\\" then
                    index = hit + 2
                elseif hitchar == "\n" then
                    break
                else
                    finish = hit
                    break
                end
            end
            if finish then
                table.insert(found, {value = (source:sub(start + 1, finish - 1):gsub("\\(.)", "%1")), tail = source:sub(finish + 1, finish + 60)})
                position = finish + 1
            else
                position = start + 1
            end
        elseif character == "[" then
            local level = source:match("^%[(=*)%[", start)
            if level then
                local body = start + 2 + #level
                local _, closing = source:find("]" .. level .. "]", body, true)
                table.insert(found, {value = source:sub(body, (closing or #source + 1) - 1), tail = ""})
                position = (closing or #source) + 1
            else
                position = start + 1
            end
        else
            local name = source:match("^[%a_][%w_]*", start)
            if name then
                if PRODUCTS[name] then
                    table.insert(found, {value = name, tail = ""})
                end
                position = start + #name
            else
                position = start + 1
            end
        end
    end
    return found
end

local function crosses(scope, literal)
    local value = literal.value
    if scope == "frameworks" and value == "packages" and (literal.tail:match("^%s*,%s*[\"']%l[\"']") or literal.tail:match("^%s*,%s*[%w_%.:]+:sub%(%s*1%s*,%s*1%s*%)")) then
        return value
    end
    local spaced = value:find("%s") ~= nil
    for token in value:gmatch("%S+") do
        if not spaced or token:find("/", 1, true) then
            local words = {}
            for word in token:gmatch("[^/]+") do
                table.insert(words, word)
            end
            for index, word in ipairs(words) do
                local base = word:match("^[^%.]+")
                if scope == "toolchain" then
                    if word == "frameworks" or PRODUCTS[base] then
                        return token
                    end
                elseif word == "toolchain" or (word == "packages" and (words[index + 1] and (words[index + 1]:match("^%l$") or words[index + 1]:match("^<")) or not words[index + 1] and token:sub(-1) == "/")) then
                    return token
                end
            end
        end
    end
    return nil
end

function failures()
    local found = {}
    local root = os.projectdir()
    local actual = {}
    local allowed = {}
    local keys = {}
    for _, entry in ipairs(ALLOWED) do
        allowed[entry] = (allowed[entry] or 0) + 1
    end
    for _, scope in ipairs({"toolchain", "frameworks"}) do
        for _, file in ipairs(os.files(path.join(root, scope, "**.lua"))) do
            local relative = path.relative(file, root)
            if relative ~= SELF then
                for _, literal in ipairs(literals(io.readfile(file))) do
                    local token = crosses(scope, literal)
                    if token then
                        local key = relative .. "|" .. token
                        actual[key] = (actual[key] or 0) + 1
                    end
                end
            end
        end
    end
    for key in pairs(actual) do
        keys[key] = true
    end
    for key in pairs(allowed) do
        keys[key] = true
    end
    local sorted = {}
    for key in pairs(keys) do
        table.insert(sorted, key)
    end
    table.sort(sorted)
    for _, key in ipairs(sorted) do
        local relative, value = key:match("^(.-)|(.*)$")
        local seen = actual[key] or 0
        local listed = allowed[key] or 0
        if seen > listed then
            table.insert(found, string.format("%s reaches another product through %q, %d time(s), and the allow-list has %d: a product takes another only through its released interface, never its folder or its packages", relative, value, seen, listed))
        elseif seen < listed then
            table.insert(found, string.format("%s: the allow-list has %q %d time(s) but the code reaches the other product there %d time(s): delete the entry", relative, value, listed, seen))
        end
    end
    return found
end
