local workspace = import("@addon.revenant.workspace", {anonymous = true})
local backports = path.absolute(path.join(os.scriptdir(), ".."))

function main()
    local out = workspace.run("backports-tests", "TranslationBehaviour")
    local binary, log = path.join(out, "translation-behaviour"), path.join(out, "translation-behaviour.txt")
    os.tryrm(binary)
    os.tryrm(log)
    os.vrunv("xcrun", {"swiftc", "-O", "-o", binary,
                       path.join(backports, "src", "Translation", "TranslationSession.swift"),
                       path.join(backports, "tests", "Translation", "behaviour", "main.swift")})
    local code = os.execv(binary, {}, {stdout = log, stderr = log, try = true, timeout = 60000})
    local text = os.isfile(log) and io.readfile(log) or ""
    if code ~= 0 or not text:find("ok: ", 1, true) then
        raise("the translation refusals did not hold (exit %s):\n%s", tostring(code), text:sub(1, 2000))
    end
    print(text:match("ok: [^\n]*"))
end
