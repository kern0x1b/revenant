local workspace = import("revenant.workspace", {anonymous = true})
local lowered = import("@addon.toolchain.revenant.apple.lowered", {anonymous = true})

local function ios6(sdk)
    return {"-target", "armv7-apple-ios6.0", "-miphoneos-version-min=6.0", "-Wno-incompatible-sysroot", "-isysroot", sdk}
end

local function clang(args, log)
    return os.execv("xcrun", table.join({"clang"}, args), {try = true, stdout = log, stderr = log})
end

local function failures(sdk)
    local output = workspace.fresh("sincospi-header")
    os.rm(output)
    os.mkdir(output)
    local found = {}
    local probe = path.join(output, "simd_probe.cpp")
    io.writefile(probe, "#include <simd/simd.h>\nint main() { return 0; }\n")
    local before_log = path.join(output, "before.log")
    local before = clang(table.join(ios6(sdk), {"-x", "c++", "-c", probe, "-o", path.join(output, "before.o")}), before_log)
    local diagnostic = io.readfile(before_log) or ""
    if before == 0 or not diagnostic:find("no member named '__sincospif' in the global namespace", 1, true) then
        table.insert(found, "the armv7 iOS 6 SIMD probe did not reproduce the __sincospif declaration failure: " .. diagnostic)
    end
    local vfs = lowered.overlay(sdk, path.join(output, "overlay"))
    local after_log = path.join(output, "after.log")
    local after = clang(table.join(ios6(sdk), {"-ivfsoverlay", vfs, "-I" .. lowered.include_directory(path.join(output, "overlay")),
                                               "-x", "c++", "-c", probe, "-o", path.join(output, "after.o")}), after_log)
    if after ~= 0 then
        table.insert(found, "the armv7 iOS 6 SIMD probe still fails with the lowered math header: " .. (io.readfile(after_log) or ""))
    end
    local module_probe = path.join(output, "simd_module_probe.mm")
    io.writefile(module_probe, table.concat({
        "@import simd;",
        "int main(int argc, char **argv) {",
        "    simd_float4 x = {0.25f, 0.5f, 1.0f, (float)argc * 0.5f};",
        "    simd_float4 s, c;",
        "    simd::sincospi(x, &s, &c);",
        "    double sd, cd;",
        "    __sincospi(argc / 3.0, &sd, &cd);",
        "    return (int)(sd + cd + s[0] + c[0]);",
        "}", ""}, "\n"))
    local module_before_log = path.join(output, "module_before.log")
    local module_before = clang(table.join(ios6(sdk), {"-fsyntax-only", "-fmodules", "-fcxx-modules", "-fmodules-cache-path=" .. path.join(output, "module-before"),
                                                       "-x", "objective-c++", module_probe}), module_before_log)
    local module_diagnostic = io.readfile(module_before_log) or ""
    if module_before == 0 or not module_diagnostic:find("no member named '__sincospif' in the global namespace", 1, true) then
        table.insert(found, "the armv7 iOS 6 simd module probe did not reproduce the __sincospif declaration failure: " .. module_diagnostic)
    end
    local module_after_log = path.join(output, "module_after.log")
    local module_after = clang(table.join(ios6(sdk), {"-fsyntax-only", "-fmodules", "-fcxx-modules", "-fmodules-cache-path=" .. path.join(output, "module-after"),
                                                     "-ivfsoverlay", vfs, "-x", "objective-c++", module_probe}), module_after_log)
    if module_after ~= 0 then
        table.insert(found, "the armv7 iOS 6 simd module probe still fails with the lowered header through the VFS alone: " .. (io.readfile(module_after_log) or ""))
    end
    return found
end

function main()
    local found = failures(workspace.sdk())
    assert(#found == 0, table.concat(found, "\n"))
end
