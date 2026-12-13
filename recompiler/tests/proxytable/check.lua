function main(out)
    local corpus = import("corpus", {rootdir = path.join(os.scriptdir(), "..", "..", "tools"), anonymous = true})
    local _
    _, out = corpus.setup("proxytable", out)
    local runtime = path.join(os.scriptdir(), "..", "..", "src", "runtime")
    local binary = path.join(out, "proxytable")
    local flags = {"-O1", "-Wall", "-fno-objc-arc", "-fobjc-weak", "-I", runtime}
    os.execv("cc", table.join(flags, {"-c", path.join(runtime, "proxy.m"), "-o", path.join(out, "proxy.o")}))
    os.execv("cc", table.join(flags, {"-c", path.join(runtime, "journal.m"), "-o", path.join(out, "journal.o")}))
    os.execv("cc", table.join(flags, {path.join(os.scriptdir(), "main.m"), path.join(out, "proxy.o"), path.join(out, "journal.o"), "-framework", "Foundation", "-o", binary}))
    os.execv(binary, {}, {envs = {MallocScribble = "1", MallocGuardEdges = "1"}, timeout = 600000})
    local quiet = path.join(out, "journal-off.txt")
    os.execv(binary, {"200"}, {stdout = quiet, stderr = quiet})
    if io.readfile(quiet):find("xlate-journal", 1, true) then
        corpus.fail("the journal wrote lines without XL_POOLCHECK")
    end
    local journal = path.join(out, "journal.txt")
    os.execv(binary, {"200"}, {envs = {XL_POOLCHECK = "1"}, stdout = journal, stderr = journal})
    local written = io.readfile(journal)
    for _, op in ipairs({"proxy-new", "proxy-live", "proxy-release", "proxy-autorelease", "proxy-dealloc", "proxy-free"}) do
        if not written:find(" " .. op .. " ", 1, true) then
            corpus.fail("the journal of the test has no %s event:\n%s", op, written:sub(1, 2000))
        end
    end
    if not written:find("xlate-journal: end", 1, true) then
        corpus.fail("the journal has no end line")
    end
    print("ok: the proxy table made, found, released and raced proxies of guest objects, and a result the guest returned at +1 stayed alive through two pool entries")
end
