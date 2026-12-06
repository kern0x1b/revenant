-- A MEASUREMENT, not a gate. It builds each real React Native and Expo SDK row of
-- frameworks/ReactNative/src/coverage.json that is not core, for armv7 iOS 6, through the module's own
-- package, and prints every row as PASS or FAIL with its reason. The counter is computed from these
-- results and written to build/react-native/module-build.json; nothing here changes a status in
-- coverage.json. This check exits 0 when the measurement completes and its own integrity checks hold;
-- it does not exit non-zero because a row fails. A row's FAIL is the data, not a failure of the check.
-- The "stub", "os.rm" and "add_patches" searches below are HEURISTICS: text matches on a recipe, not a
-- parse of it. Lua comments in a recipe (line and block) are not searched; a "--" inside a string is cut too.
-- Each row is compiled as its package ships it: no header is forced into the sources, so a row that uses a
-- UIKit type without importing UIKit fails with the compiler's own error.
import("core.base.json")

local workspace = import("@addon.revenant.workspace", {anonymous = true})
local ROOT = path.absolute(path.join(os.scriptdir(), "..", "..", ".."))
local SRC = path.join(ROOT, "frameworks", "ReactNative", "src")
local RESULTS = path.join(ROOT, "build", "react-native", "module-build.json")
-- The packages every module is built on, the way the app builds it. A base that applies a patch is core work:
-- every row built on it fails with that patch as its reason, even when the row compiles.
local BASES = {"react-native"}
local SOURCE_EXTENSIONS = {m = true, mm = true, c = true, cpp = true, swift = true}
local PROBE_PROJECT = [[
set_project("module-probe")
set_version("0.0.1")
local root = os.getenv("REVENANT_REPO")
add_repositories("revenant " .. root)
add_addons("revenant", {sourcedir = path.join(root, "toolchain")})
set_config("apple_minimum", "6.0")
includes("@addon/revenant/apple-ios")
set_allowedplats("iphoneos")
set_allowedarchs("iphoneos|armv7")
set_defaultplat("iphoneos")
set_defaultarchs("iphoneos|armv7")
add_requires("revenant@%s", {alias = "module"})
target("probe")
    set_kind("phony")
    add_packages("module")
    on_config(function (target)
        io.writefile(os.getenv("MODULE_PROBE"), target:pkg("module"):installdir())
    end)
]]
local BUILD_PROJECT = [[
set_project("module-build")
set_version("0.0.1")
local root = os.getenv("REVENANT_REPO")
add_repositories("revenant " .. root)
add_addons("revenant", {sourcedir = path.join(root, "toolchain")})
set_config("apple_minimum", "6.0")
includes("@addon/revenant/apple-ios")
set_allowedplats("iphoneos")
set_allowedarchs("iphoneos|armv7")
set_defaultplat("iphoneos")
set_defaultarchs("iphoneos|armv7")
add_requires("revenant@%s", {alias = "module"})
add_requires("revenant@swift-runtime 6.4.0", {alias = "swift-runtime"})
add_requires("revenant@libcxx 23.1.1", {alias = "libcxx"})
add_requires("revenant@react-native 0.86.3", {alias = "react-native"})
target("module")
    add_rules("@addon/revenant/swift")
    set_kind("static")
    add_packages("module", "swift-runtime", "libcxx", "react-native")
    add_includedirs(%s)
    add_files(%s)
target_end()
]]

local function expect(name, condition, detail)
    if not condition then
        raise("%s: %s", name, detail)
    end
    print(name .. ": passes")
end

local function recipe_file(id)
    if id:startswith("@") then
        return nil
    end
    return path.join(ROOT, "packages", id:sub(1, 1), id, "xmake.lua")
end

local function patch_files(file)
    return #os.files(path.join(path.directory(file), "patches", "*")) > 0
end

-- HEURISTIC: the problems a recipe's text and folder raise, by plain text search (not a parse of the recipe).
-- set_description and set_homepage are text for the reader, and Lua comments (block comments first, then
-- line comments) are notes, so none of them are searched.
local function recipe_problems(text, has_patch_files)
    local problems = {}
    local body = text:gsub("set_description%b()", ""):gsub("set_homepage%b()", "")
        :gsub("%-%-%[(=*)%[.-%]%1%]", ""):gsub("%-%-[^\n]*", "")
    if has_patch_files then
        table.insert(problems, "applies a patch from its patches/ folder")
    end
    if body:find("add_patches", 1, true) then
        table.insert(problems, "applies a patch (add_patches)")
    end
    for _, word in ipairs({"os.rm", "os.tryrm", "remove_files"}) do
        if body:find(word, 1, true) then
            table.insert(problems, "drops a source file (" .. word .. ")")
        end
    end
    if body:lower():find("stub", 1, true) then
        table.insert(problems, "stands in with a stub")
    end
    return problems
end

local function recipe_deps(text)
    local deps = {}
    for line in text:gmatch("[^\n]*add_deps%(([^)]*)%)") do
        for dep in line:gmatch('"([^"]+)"') do
            table.insert(deps, dep)
        end
    end
    return deps
end

-- The problems of a row's package and of the packages it is built from. A dependency with no recipe is a
-- toolchain package, not a module, and is not checked here; the row's own package must exist.
local function package_problems(id, top, seen, problems)
    if seen[id] then
        return
    end
    seen[id] = true
    local file = recipe_file(id)
    if not file or not os.isfile(file) then
        if top then
            table.insert(problems, "no package in packages/ builds it")
        end
        return
    end
    for _, problem in ipairs(recipe_problems(io.readfile(file), patch_files(file))) do
        table.insert(problems, id .. " " .. problem)
    end
    for _, dep in ipairs(recipe_deps(io.readfile(file))) do
        package_problems(dep, false, seen, problems)
    end
end

local function base_problems()
    local problems = {}
    for _, id in ipairs(BASES) do
        package_problems(id, true, {}, problems)
    end
    return problems
end

-- The verdict of a row: it passes only when the row compiles and its base applies no patch. The reason
-- names the base's patches and, when the row does not compile, the compiler's reason.
local function judge(built, reason, base)
    local reasons = {}
    if #base > 0 then
        table.insert(reasons, "the base applies a patch: " .. table.concat(base, "; "))
    end
    if not built then
        table.insert(reasons, reason)
    end
    return built and #base == 0, table.concat(reasons, "; ")
end

-- The missing modules the check cannot yet supply, read from src/known-gaps.json: module name to the
-- issue that tracks it. A row that fails on one reports that issue beside the compiler's own message.
local KNOWN_GAPS = {}
for _, gap in ipairs(json.decode(io.readfile(path.join(SRC, "known-gaps.json"))).gaps) do
    KNOWN_GAPS[gap.module] = gap.issue
end

-- The compiler's own error lines. The driver's wrapper ("error: swiftc failed for module") says that a
-- compile failed, not why, so it is left out; a diagnostic that shares its line with the wrapper's
-- command ("... swiftc failed for module with: <command>") keeps the part before that command.
local WRAPPER_COMMAND = "swiftc failed for module with"

local function diagnostic(line)
    local cut = line:find(WRAPPER_COMMAND, 1, true)
    if cut then
        return line:sub(1, cut - 1):trim()
    end
    return line:trim()
end

local function first_errors(log)
    local text = (io.readfile(log) or ""):gsub("\27%[[%d;]*m", "")
    local found = {}
    for raw in text:gmatch("[^\n]+") do
        local line = diagnostic(raw)
        -- "error:" is the compiler's marker; a bare "error" also matches flag probes such as -Werror.
        if line:find("error:", 1, true) and not line:lower():find("warning", 1, true) and line ~= "error: swiftc failed for module" then
            table.insert(found, line:trim())
            if #found == 2 then
                break
            end
        end
    end
    if #found == 0 then
        local last = ""
        for line in text:gmatch("[^\n]+") do
            if line:trim() ~= "" then
                last = line:trim()
            end
        end
        return last
    end
    return table.concat(found, " | ")
end

-- Adds the issue that tracks a missing module to a failure that is a missing module. The compiler's
-- line can be cut short where its command is written beside it, so the module is read from the row's
-- own sources: a row that imports a tracked module and fails for a missing module is tracked by that
-- module's issue.
local function explain(reason, files)
    if not reason:find("no such module '", 1, true) then
        return reason
    end
    for module, issue in pairs(KNOWN_GAPS) do
        for _, file in ipairs(files) do
            if (io.readfile(file) or ""):find("import " .. module, 1, true) then
                return reason .. " (" .. module .. " is tracked in " .. issue .. ")"
            end
        end
    end
    return reason
end

local function xmake_in(project, arguments, log, envs)
    return os.execv(os.programfile(), arguments, {try = true, curdir = project, stdin = os.nuldev(), stdout = log, stderr = log, envs = envs})
end

local function sources(installdir)
    local files = {}
    for _, file in ipairs(os.files(path.join(installdir, "ios", "**"))) do
        local extension = path.extension(file):sub(2)
        if SOURCE_EXTENSIONS[extension] and not file:find("/[Tt]ests?/", 1) and not file:find("/example", 1, true) then
            table.insert(files, file)
        end
    end
    return files
end

local function quoted(values)
    local parts = {}
    for _, value in ipairs(values) do
        table.insert(parts, string.format("%q", value))
    end
    return "{" .. table.concat(parts, ", ") .. "}"
end

-- Builds one row through its package; returns passes, and the compiler's reason when it does not.
local function build_row(id, folder)
    local envs = {REVENANT_REPO = ROOT}
    local probe_dir = path.join(folder, "probe")
    os.mkdir(probe_dir)
    io.writefile(path.join(probe_dir, "xmake.lua"), PROBE_PROJECT:format(id))
    local probe_log = path.join(folder, "probe.log")
    local installdir_file = path.join(folder, "installdir.txt")
    local probe_envs = table.join(envs, {MODULE_PROBE = installdir_file})
    if xmake_in(probe_dir, {"f", "-P", probe_dir, "-y", "-c", "-p", "iphoneos", "-a", "armv7"}, probe_log, probe_envs) ~= 0 then
        return false, "the package does not install for iphoneos armv7: " .. first_errors(probe_log)
    end
    local installdir = io.readfile(installdir_file):trim()
    local files = sources(installdir)
    if #files == 0 then
        return false, "the package has no iOS sources under ios/"
    end
    local build_dir = path.join(folder, "build")
    os.mkdir(build_dir)
    io.writefile(path.join(build_dir, "xmake.lua"), BUILD_PROJECT:format(id, quoted({path.join(installdir, "ios")}), quoted(files)))
    local log = path.join(folder, "build.log")
    if xmake_in(build_dir, {"f", "-P", build_dir, "-y", "-c", "-p", "iphoneos", "-a", "armv7"}, log, envs) ~= 0 then
        return false, "configure failed: " .. first_errors(log)
    end
    -- -v puts the compiler's own diagnostics in the log; without it a failed compile names only its wrapper.
    if xmake_in(build_dir, {"build", "-P", build_dir, "-y", "-v", "module"}, log, envs) ~= 0 then
        return false, explain(first_errors(log), files)
    end
    local library = os.files(path.join(build_dir, "build", "**", "libmodule.a"))[1]
    if not library then
        return false, "the build made no library, see " .. log
    end
    local probe = import("@addon.revenant.apple.probe", {anonymous = true})
    local mismatch
    try { function () probe.require_architecture(library, "armv7") end, catch { function (errors) mismatch = tostring(errors) end } }
    if mismatch then
        return false, "the library is not armv7: " .. mismatch
    end
    return true, ""
end

local function self_test()
    expect("a recipe with a patch folder fails", #recipe_problems("package(\"x\")", true) == 1, "no problem")
    expect("a recipe with add_patches fails", #recipe_problems("add_patches(\"1\", \"p.patch\", \"h\")", false) == 1, "no problem")
    expect("a recipe that drops a file fails", #recipe_problems("on_install(function (p) os.rm(\"a.m\") end)", false) == 1, "no problem")
    expect("a recipe that stands in with a stub fails", #recipe_problems("on_install(function (p) use_stub(\"x\") end)", false) == 1, "no problem")
    expect("a stub named only in a comment passes", #recipe_problems("-- a StubModule instead\non_install(function (p) os.cp(\"*\", p:installdir()) end)", false) == 0, "a problem")
    expect("a stub named only in the description passes",
        #recipe_problems("set_description(\"the stub of nothing\")\non_install(function (p) os.cp(\"*\", p:installdir()) end)", false) == 0, "a problem")
    expect("a clean recipe passes", #recipe_problems("on_install(function (p) os.cp(\"*\", p:installdir()) end)", false) == 0, "a problem")
    expect("a block comment naming a stub passes",
        #recipe_problems("--[==[ a StubModule\ninstead ]==]\non_install(function (p) os.cp(\"*\", p:installdir()) end)", false) == 0, "a problem")
    expect("a block comment naming add_patches passes",
        #recipe_problems("--[[ add_patches(\"1\") ]]\non_install(function (p) os.cp(\"*\", p:installdir()) end)", false) == 0, "a problem")
    expect("a recipe with a patch folder, add_patches and os.rm reports all three",
        #recipe_problems("add_patches(\"1\", \"p\", \"h\")\non_install(function (p) os.rm(\"a\") end)", true) == 3, "not three problems")

    local deps = recipe_deps("add_deps(\"libcxx\", \"swift-runtime\")\nadd_deps(\"zlib\")")
    expect("the add_deps lines of a recipe give its dependencies", table.concat(deps, ",") == "libcxx,swift-runtime,zlib", table.concat(deps, ","))

    expect("a wrapper line keeps the diagnostic before its command",
        diagnostic("foo.mm:3:1: error: unknown type name 'UIView' swiftc failed for module with: /bin/swiftc -c x")
        == "foo.mm:3:1: error: unknown type name 'UIView'", "the wrong part")
    expect("a warning that names an error is not an error line", diagnostic("x: warning: error: y") == "x: warning: error: y", "changed")

    local scratch = workspace.fresh("module-build-self")
    local log = path.join(scratch, "build.log")
    io.writefile(log, "\27[31mfoo.m:1:1: error: first\27[0m\nbar.m:2:1: warning: error: skipped\nbaz.m:3:1: error: second\nqux.m:4:1: error: third\n")
    expect("the first two compiler errors are reported, without colours or warnings",
        first_errors(log) == "foo.m:1:1: error: first | baz.m:3:1: error: second", first_errors(log))
    local bare = path.join(scratch, "bare.log")
    io.writefile(bare, "compiling\n\nlinking failed\n")
    expect("a log with no error line gives its last non-empty line", first_errors(bare) == "linking failed", first_errors(bare))

    local importer = path.join(scratch, "Importer.swift")
    io.writefile(importer, "import ExpoModulesCore\n")
    local plain = path.join(scratch, "Plain.m")
    io.writefile(plain, "#import <UIKit/UIKit.h>\n")
    local missing = "no such module 'ExpoModulesCore'"
    expect("a missing module that a row imports names its issue",
        explain(missing, {plain, importer}) == missing .. " (ExpoModulesCore is tracked in #167)", explain(missing, {plain, importer}))
    expect("a missing module that a row does not import names no issue", explain(missing, {plain}) == missing, explain(missing, {plain}))
    expect("another reason is left as it is", explain("error: x", {importer}) == "error: x", "changed")

    local with = path.join(scratch, "with", "xmake.lua")
    io.writefile(with, "x")
    os.mkdir(path.join(scratch, "with", "patches"))
    io.writefile(path.join(scratch, "with", "patches", "a.patch"), "p")
    local without = path.join(scratch, "without", "xmake.lua")
    io.writefile(without, "x")
    expect("a package with a patches folder is seen", patch_files(with), "not seen")
    expect("a package without one is not", not patch_files(without), "seen")

    local install = path.join(scratch, "install")
    os.mkdir(path.join(install, "ios", "Tests"))
    io.writefile(path.join(install, "ios", "A.m"), "")
    io.writefile(path.join(install, "ios", "Tests", "B.m"), "")
    io.writefile(path.join(install, "ios", "C.txt"), "")
    local found = sources(install)
    expect("only the iOS sources outside Tests are built", #found == 1 and path.filename(found[1]) == "A.m", #found .. " files")
    expect("paths are quoted for the generated project", quoted({"a b", "c"}) == '{"a b", "c"}', quoted({"a b", "c"}))

    local passes, verdict = judge(true, "", {"react-native applies a patch (add_patches)"})
    expect("a row that compiles on a patched base fails, with the base as its reason",
        passes == false and verdict:find("the base applies a patch", 1, true) == 1, tostring(passes) .. " " .. verdict)
    passes, verdict = judge(false, "fatal error: x", {})
    expect("a row that does not compile fails with the compiler's reason", passes == false and verdict == "fatal error: x", verdict)
    passes, verdict = judge(true, "", {})
    expect("a row that compiles on a clean base passes", passes == true and verdict == "", verdict)
    expect("the react-native base is found to apply its patches", #base_problems() > 0, "no problem")
end

function main()
    self_test()
    local json_data = json.decode(io.readfile(path.join(SRC, "coverage.json")))
    local candidates = {}
    for _, row in ipairs(json_data.rows) do
        if row.status == "real" and row.group ~= "core" then
            table.insert(candidates, row)
        end
    end
    expect("the candidates are the real rows that are not React Native core", #candidates > 0, "no real row")

    -- A row is built on react-native, so a patch in that base fails every row built on it, whatever the row's own package.
    local base = base_problems()
    local results = {}
    local folder = workspace.fresh("module-build")
    for _, row in ipairs(candidates) do
        local problems = {}
        package_problems(row.id, true, {}, problems)
        local built, reason = false, table.concat(problems, "; ")
        if #problems == 0 then
            local row_folder = path.join(folder, (row.id:gsub("[^%w]", "-")))
            os.mkdir(row_folder)
            built, reason = build_row(row.id, row_folder)
        end
        local passes, verdict_reason = judge(built, reason, base)
        local verdict = {id = row.id, group = row.group, built = built, passes = passes, reason = verdict_reason}
        table.insert(results, verdict)
        print(string.format("%s %s%s", verdict.passes and "PASS" or "FAIL", row.id, verdict.passes and "" or (": " .. verdict.reason)))
    end

    local passing = 0
    for _, verdict in ipairs(results) do
        if verdict.passes then
            passing = passing + 1
        end
        expect(verdict.id .. " has a reason when it fails", verdict.passes or verdict.reason ~= "", "no reason")
    end
    local counted = {total = #json_data.rows, real = #candidates, passing = passing, failing = #candidates - passing, rows = results}
    os.mkdir(path.directory(RESULTS))
    io.writefile(RESULTS, json.encode(counted))
    print(string.format("module build measure: %d of %d real rows pass; %d fail, see %s", passing, #candidates, #candidates - passing, RESULTS))
end
