import("fixtures")

local OWN = "void newer(void) __attribute__((availability(ios, introduced=9.0)));\n"
local SYSTEM = "void platform(void) __attribute__((availability(ios, introduced=7.0)));\n"

local FLOOR = "-fapplication-availability-floor="

local function compile(folder, opt, source, extra)
    return fixtures.run(folder, opt.clang, table.join({"-target", "armv7-apple-ios6.0", "-isysroot", opt.sdk, "-Wno-incompatible-sysroot",
                                                       "-Werror=unguarded-availability", "-I", "own", "-isystem", "system", "-c"},
                                                      extra or {}, {source, "-o", source .. ".o"}))
end

local function refused(action)
    return fixtures.refusal(action) or ""
end

function failures(opt)
    local found = {}
    local folder = fixtures.scratch()
    io.writefile(path.join(folder, "own", "own.h"), OWN)
    io.writefile(path.join(folder, "system", "platform.h"), SYSTEM)
    io.writefile(path.join(folder, "app.c"), "#include <own.h>\nvoid call(void) { newer(); }\n")
    io.writefile(path.join(folder, "system.c"), "#include <platform.h>\nvoid call(void) { platform(); }\n")
    io.writefile(path.join(folder, "again.c"), "#include <platform.h>\nvoid platform(void);\nvoid call(void) { platform(); }\n")

    local floored = refused(function () compile(folder, opt, "app.c", {FLOOR .. "9.0"}) end)
    if floored ~= "" then
        table.insert(found, "a project declaration introduced in iOS 9.0 must compile with an application floor of 9.0: " .. floored)
    else
        local symbols = fixtures.run(folder, "xcrun", {"nm", "-m", "app.c.o"})
        if not symbols:find("(undefined) weak external _newer", 1, true) then
            table.insert(found, "the floor must leave the reference weak for the iOS 6.0 deployment target: " .. symbols)
        end
    end
    for _, case in ipairs({
            {"app.c", {}, "newer", "without an application floor"},
            {"app.c", {FLOOR .. "8.0"}, "newer", "with an application floor older than the declaration"},
            {"system.c", {FLOOR .. "9.0"}, "platform", "from a system header, whatever the application floor is"},
            {"again.c", {FLOOR .. "9.0"}, "platform", "from a system header and declared again outside it"}}) do
        local errors = refused(function () compile(folder, opt, case[1], case[2]) end)
        if not errors:find("'" .. case[3] .. "' is only available on iOS", 1, true) then
            table.insert(found, "an unguarded call must fail " .. case[4] .. ": " .. errors)
        end
    end
    local unreadable = refused(function () compile(folder, opt, "app.c", {FLOOR .. "nine"}) end)
    if not unreadable:find("invalid value 'nine'", 1, true) then
        table.insert(found, "a floor that is not a version must be an error naming it: " .. unreadable)
    end
    os.tryrm(folder)
    return found
end
