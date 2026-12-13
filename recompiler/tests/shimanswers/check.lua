function main(out)
    local corpus = import("corpus", {rootdir = path.join(os.scriptdir(), "..", "..", "tools"), anonymous = true})
    local _
    _, out = corpus.setup("shimanswers", out)
    local runtime = path.join(os.scriptdir(), "..", "..", "src", "runtime")
    local source = path.join(os.scriptdir(), "main.c")
    local binary, log = path.join(out, "shimanswers"), path.join(out, "shimanswers.txt")
    os.tryrm(binary)
    os.tryrm(log)
    os.execv("cc", {"-O1", "-Wall", "-Werror", "-I", runtime, source, path.join(runtime, "shim_answers.c"), "-o", binary})
    local code = os.execv(binary, {}, {stdout = log, stderr = log, try = true, timeout = 60000})
    local text = os.isfile(log) and io.readfile(log) or ""
    if code ~= 0 or not text:find("ok: ", 1, true) then
        corpus.fail("the shim answers did not hold (exit %s):\n%s", tostring(code), text:sub(1, 2000))
    end
    print(text:match("ok: [^\n]*"))
end
