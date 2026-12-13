function main(out)
    local corpus = import("corpus", {rootdir = path.join(os.scriptdir(), "..", "..", "tools"), anonymous = true})
    local _
    _, out = corpus.setup("sharedtable", out)
    local runtime = path.join(os.scriptdir(), "..", "..", "src", "runtime")
    local source = path.join(os.scriptdir(), "main.c")
    local binary = path.join(out, "sharedtable")
    os.tryrm(binary)
    os.execv("cc", {"-O1", "-Wall", "-I", runtime, source, "-framework", "CoreFoundation", "-o", binary})
    local log = path.join(out, "run.txt")
    os.tryrm(log)
    local code = os.execv(binary, {}, {envs = {MallocScribble = "1", MallocGuardEdges = "1"}, stdout = log, stderr = log, try = true, timeout = 180000})
    local text = os.isfile(log) and io.readfile(log) or ""
    if code ~= 0 or not text:find("ok: ", 1, true) then
        corpus.fail("the tables behind the module's lock did not hold (exit %s):\n%s", tostring(code), text:sub(1, 2000))
    end
    print(text:match("ok: [^\n]*"))
end
