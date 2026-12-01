-- The validation of a Bazel build's imports, against the libraries of the phone's iOS, which this machine holds once
-- `xmake firmware` has fetched them.
import("bazel_fixture")

local RELEASE = "6.1.3"
-- What unresolved/main.c imports.
local ABSENT = "_SecAccessControlCreateWithFlags"

function failures(opt)
    local found = {}
    if bazel_fixture.missing() then
        return {bazel_fixture.missing()}
    end
    local dyld = import("apple.dyld", {rootdir = opt.modules, anonymous = true})
    local cache = path.join(dyld.root(), RELEASE, "dyld_shared_cache_armv7")
    if not os.isfile(cache) then
        return {string.format("there are no libraries of iOS %s at %s, which the imports are checked against; run `xmake firmware --arch=armv7 fetch %s`",
                              RELEASE, cache, RELEASE)}
    end
    local made = bazel_fixture.prepare(opt)

    local function check()
        os.cp(made.fixture, made.workspace)
        local written, log = made.task(made.out, made.workspace)
        if not written then
            table.insert(found, "the task must write the toolchain of the fixture workspace: " .. log)
            return
        end

        local built, output = made.attempt({"build", "//lib:all", "//app:app", "--config=revenant"})
        if not built then
            table.insert(found, "every non-weak import of the fixture's images must resolve on iOS " .. RELEASE .. ": " .. output)
        end
        for _, label in ipairs({"//app:app", "//lib:app", "//lib:swift_app"}) do
            -- Bazel heads what an action printed with this.
            if not output:find("From Checking the imports of " .. label .. ":", 1, true) then
                table.insert(found, "the build must check the imports of " .. label .. ": " .. output)
            end
        end
        -- The Swift runtime of the application imports weakly what the release lacks, which is listed and passes.
        if built and not output:find("weakly imports", 1, true) then
            table.insert(found, "the check must list the weak imports iOS " .. RELEASE .. " does not export: " .. output)
        end

        built, output = made.attempt({"build", "//unresolved:app", "--config=revenant", "--norun_validations"})
        if not built then
            table.insert(found, "//unresolved:app must link, or its failure is not the validation's: " .. output)
            return
        end
        built, output = made.attempt({"build", "//unresolved:app", "--config=revenant"})
        if built then
            table.insert(found, "the build of //unresolved:app must fail: " .. output)
            return
        end
        for _, expected in ipairs({"Checking the imports of //unresolved:app failed",
                                   "these imports are not exported by the device's iOS:", "\n  app  " .. ABSENT}) do
            if not output:find(expected, 1, true) then
                table.insert(found, string.format("the failure of //unresolved:app must say \"%s\": %s", expected, output))
            end
        end
    end

    made.run_checks(check)
    return found
end
