-- The .metal sources of an application built by Bazel become what the Metal port loads. It needs the image of Apple's
-- Metal toolchain, which nothing downloads, so only --tests=device declares it.
import("core.base.json")
import("bazel_fixture")

-- What no action of the Metal compilation may name: the tools and the compiler of an Xcode.
local UNWANTED = {"xcrun", "xcode-select", "DEVELOPER_DIR", "Xcode.app", "XcodeDefault", "MacOSX.sdk"}

-- The libraries of the fixture application, each with the stage of every function it holds.
local LIBRARIES = {
    ["default.metallib"] = {quadVertex = "vertex", quadFragment = "fragment"},
    ["named.metallib"] = {namedVertex = "vertex"}
}

local IMAGE = "REVENANT_METAL_TOOLCHAIN_DMG"

function failures(opt)
    if bazel_fixture.missing() then
        return {bazel_fixture.missing()}
    end
    if not os.getenv(IMAGE) then
        return {IMAGE .. " is not set, so there is no Metal compiler; name the exported MetalToolchain .dmg with it"}
    end
    local found = {}
    local made = bazel_fixture.prepare(opt)

    -- The library at `file` read the way the port reads one: the folder `<file>.es2` beside it, its library.json, and
    -- the source and the reflection of every function it names. The port skips a function it cannot read, so each one
    -- is checked here.
    local function check_library(file, expected)
        local name = path.filename(file)
        local folder = file .. ".es2"
        if not os.isfile(file) or not os.isfile(path.join(folder, "library.json")) then
            table.insert(found, string.format("the application must carry %s and %s.es2/library.json", name, name))
            return
        end
        local seen = {}
        for _, entry in ipairs(json.decode(io.readfile(path.join(folder, "library.json"))).functions) do
            local source = path.join(folder, entry.source)
            local reflection = path.join(folder, entry.reflection)
            if expected[entry.name] ~= entry.stage then
                table.insert(found, string.format("%s must hold no %s function %s", name, entry.stage, entry.name))
            elseif not os.isfile(source) or not io.readfile(source):find("void main", 1, true) then
                table.insert(found, string.format("the source of %s in %s must be a shader", entry.name, name))
            elseif not os.isfile(reflection) or type(json.decode(io.readfile(reflection))) ~= "table" then
                table.insert(found, string.format("the reflection of %s in %s must be an object", entry.name, name))
            else
                seen[entry.name] = true
            end
        end
        for function_name, _ in pairs(expected) do
            if not seen[function_name] then
                table.insert(found, string.format("%s must hold %s", name, function_name))
            end
        end
    end

    local function check()
        os.cp(made.fixture, made.workspace)
        local done, log = made.task(made.out, made.workspace)
        if not done then
            table.insert(found, "the task must write the toolchain of the fixture workspace: " .. log)
            return
        end

        made.run({"build", "//metal:metal_app", "--config=revenant", "--norun_validations"})
        local actions = made.run({"aquery", "mnemonic(MetalCompile, deps(//metal:metal_app))", "--include_param_files",
                                  "--config=revenant"})
        local count = 0
        for _ in actions:gmatch("Mnemonic: MetalCompile\n") do
            count = count + 1
        end
        if count ~= 2 then
            table.insert(found, "the application must compile its two Metal libraries in two actions MetalCompile, and has " .. count)
        end
        for _, word in ipairs(UNWANTED) do
            if actions:find(word, 1, true) then
                table.insert(found, string.format("no Metal action may name %s:\n%s", word, actions))
            end
        end

        local unpacked = path.join(made.folder, "metal-ipa")
        os.mkdir(unpacked)
        os.runv("unzip", {"-q", path.join(made.workspace, "bazel-bin", "metal", "metal_app.ipa"), "-d", unpacked})
        local bundle = path.join(unpacked, "Payload", "metal_app.app")
        for library, expected in pairs(LIBRARIES) do
            check_library(path.join(bundle, library), expected)
        end

        local built, output = made.attempt({"build", "//metal:refused", "--config=revenant"})
        if built or not output:find("REFUSED mirroredFragment", 1, true) then
            table.insert(found, "a function which air2es refuses must fail the build and be named, and the build " ..
                                (built and "succeeded" or "failed otherwise") .. ": " .. output)
        end

        built, output = made.attempt({"build", "//metal:expected", "--config=revenant"})
        if not built or not output:find("REFUSED mirroredFragment: ", 1, true) then
            table.insert(found, "an expected refusal must pass the build and be printed with its reason, and the build " ..
                                (built and "succeeded" or "failed") .. ": " .. output)
        else
            local library = path.join(made.workspace, "bazel-bin", "metal", "expected.metallib")
            check_library(library, {namedVertex = "vertex"})
            for _, file in ipairs(os.files(path.join(library .. ".es2", "*"))) do
                if path.filename(file):startswith("mirroredFragment.") then
                    table.insert(found, "a refused function must have no file in expected.metallib.es2: " .. file)
                end
            end
        end

        for target, wanted in pairs({
            stale_translated = "namedVertex: air2es translates it",
            stale_absent = "goneFragment: the library has no such function"
        }) do
            built, output = made.attempt({"build", "//metal:" .. target, "--config=revenant"})
            if built or not output:find(wanted, 1, true) then
                table.insert(found, string.format("//metal:%s must fail saying \"%s\", and the build %s: %s", target,
                                                  wanted, built and "succeeded" or "failed otherwise", output))
            end
        end
    end

    made.run_checks(check)
    return found
end
