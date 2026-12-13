function main(out, ...)
    local corpus = import("corpus", {rootdir = path.join(os.scriptdir(), "..", "..", "tools"), anonymous = true})
    local e
    e, out = corpus.setup("recaptchahelper", out)
    local here = os.scriptdir()
    local function o(file)
        return path.join(out, file)
    end
    local function helper(name)
        os.tryrm(o(name))
        os.execv("cc", {"-O1", "-Wall", "-fobjc-arc", "-DRCHELPER_NATIVE", "-framework", "Foundation", path.join(here, "helper.m"), "-o", o(name)})
        return o(name)
    end
    local function drive(program, name, scenario)
        local state, log, said, given = o("state-" .. name), o("stderr-" .. name .. ".txt"), o("driver-" .. name .. ".txt"), o("given-" .. name)
        os.tryrm(state)
        os.tryrm(log)
        os.tryrm(said)
        os.tryrm(given)
        os.mkdir(state)
        os.mkdir(given)
        local code = os.execv(o("driver"), table.join({program, o("fixture.dylib"), state, log}, scenario and {scenario} or {}),
                              {stdout = said, stderr = said, try = true, timeout = 120000, envs = {CFFIXED_USER_HOME = given, RCHELPER_INSERT = o("standin.dylib")}})
        return code, os.isfile(said) and io.readfile(said) or "", state
    end

    os.execv("cc", {"-O1", "-Wall", "-fobjc-arc", "-dynamiclib", "-framework", "Foundation", path.join(here, "fixture.m"), "-o", o("fixture.dylib")})
    os.execv("cc", {"-O1", "-Wall", "-fobjc-arc", "-dynamiclib", "-framework", "Foundation", path.join(here, "standin.m"), "-o", o("standin.dylib")})
    os.execv("cc", {"-O1", "-Wall", path.join(here, "driver.c"), "-o", o("driver")})
    local code, text, state = drive(helper("rchelper"), "rchelper", nil)
    if code ~= 0 or not text:find("\nok: 14 scenarios\n", 1, true) then
        corpus.fail("the helper did not keep the protocol against the fixture library (exit %s):\n%s", tostring(code), text:sub(-2000))
    end
    local kept = os.iorunv("plutil", {"-p", path.join(state, "preferences.plist")})
    if not kept:find("RCA_client_events_fixture", 1, true) then
        corpus.fail("what the library stored in standardUserDefaults is not in the helper's own preferences file:\n%s", kept)
    end
    if not os.isfile(path.join(state, "cache", "Cache.db")) then
        corpus.fail("what the library stored in the shared URL cache is not in the helper's own cache folder %s", path.join(state, "cache"))
    end
    local runtime = corpus.swift_armv7()
    corpus.armv7(e, {"-O2", "-w", "-fobjc-arc", "-I", path.join(e.recompiler, "include"), "-I", here,
                     "-L", path.join(runtime, "lib", "swift", "iphoneos"), "-lswiftFoundation", "-lswiftCore", "-framework", "Foundation", "-Wl,-rpath,@executable_path",
                     path.join(here, "helper.m"), path.join(e.recompiler, "src", "loader", "xl_loader.c"), "-o", o("rchelper-armv7")})
    corpus.sign(e, o("rchelper-armv7"))
    local imports = os.iorunv("nm", {"-u", o("rchelper-armv7")})
    for _, symbol in ipairs({"_posix_spawn", "_fork", "_system", "_popen"}) do
        if imports:find(symbol .. "\n", 1, true) then
            corpus.fail("the armv7 helper imports %s: it starts no process of its own", symbol)
        end
    end
    print("ok: the helper keeps the protocol in fourteen scenarios against the fixture library, the library's preferences, URL cache, cookies and caches folder land in the helper's own state, " ..
          "and the armv7 helper links with the loader")
end
