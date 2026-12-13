function main(out)
    local corpus = import("corpus", {rootdir = path.join(os.scriptdir(), "..", "..", "tools"), anonymous = true})
    local _
    _, out = corpus.setup("statsthreads", out)
    local runtime = path.join(os.scriptdir(), "..", "..", "src", "runtime")
    local source = path.join(os.scriptdir(), "main.c")
    local binary, log = path.join(out, "statsthreads"), path.join(out, "statsthreads.txt")
    os.tryrm(binary)
    os.tryrm(log)
    os.execv("cc", {"-O1", "-Wall", "-I", runtime, source, "-o", binary})
    local code = os.execv(binary, {}, {envs = {MallocScribble = "1", MallocGuardEdges = "1"}, stdout = log, stderr = log, try = true, timeout = 180000})
    local text = os.isfile(log) and io.readfile(log) or ""
    if code ~= 0 or not text:find("ok: ", 1, true) then
        corpus.fail("the per-thread counters of xl-stats did not add up (exit %s):\n%s", tostring(code), text:sub(1, 2000))
    end
    print(text:match("ok: [^\n]*"))
end
