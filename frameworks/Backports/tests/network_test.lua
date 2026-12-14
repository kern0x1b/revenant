local aliases = import("host_alias", {rootdir = path.join(os.scriptdir(), "..", "tools"), anonymous = true})
local workspace = import("revenant.workspace", {anonymous = true})
local backports = path.absolute(path.join(os.scriptdir(), ".."))
local src = path.join(backports, "src", "Network")
local tls = path.join(backports, "src", "TLS")
local tlsObjects = {"SecProtocolOptions13_0.m", "SecProtocolMetadata13_0.m", "SecObjectWrappers12_0.m", "SecObjectWrappersIdentity12_0.m"}
local fixture = path.join(backports, "tests", "Network", "main.swift")

local function swiftc(args)
    os.vrunv("xcrun", table.join({"swiftc", "-Onone"}, args))
end

local function native_objects(folder, boringssl)
    local engine = path.join(folder, "RevenantTLSEngine.o")
    os.vrunv("xcrun", {"clang", "-c", "-fobjc-arc", "-Wno-deprecated-declarations", "-I" .. path.join(boringssl, "include"), path.join(tls, "RevenantTLSEngine.m"), "-o", engine})
    local objects = {engine}
    for _, file in ipairs(tlsObjects) do
        local object = path.join(folder, path.basename(file) .. ".o")
        os.vrunv("xcrun", {"clang", "-c", "-fobjc-arc", "-Wno-deprecated-declarations", path.join(tls, file), "-o", object})
        table.insert(objects, object)
    end
    return objects
end

local function backport_program(source, files, output)
    local boringssl = os.getenv("REVENANT_BORINGSSL") or raise("REVENANT_BORINGSSL is unset; run this through xmake test")
    assert(os.isfile(path.join(boringssl, "include", "openssl", "err.h")), "the macOS BoringSSL install has no headers: " .. boringssl)
    local objects = native_objects(path.directory(output), boringssl)
    local renamed = aliases.swift_flags(table.imap(tlsObjects, function (_, file) return path.join(tls, file) end))
    swiftc(table.join({"-D", "REVENANT_BACKPORT", "-I", path.join(tls, "RevenantTLS"), "-I", path.join(src, "RevenantNetworkC"), "-Xcc", "-I" .. path.join(boringssl, "include")},
                      files, objects, renamed, {source, path.join(boringssl, "lib", "libssl.a"), path.join(boringssl, "lib", "libcrypto.a"), "-lc++", "-o", output}))
    return output
end

function main()
    local out = workspace.run("backports-tests", "Network")
    local host = path.join(out, "host")
    local files = os.files(path.join(src, "*.swift"))
    swiftc({fixture, "-o", host})
    local backport = backport_program(fixture, files, path.join(out, "backport"))
    os.execv(host, {}, {stdout = host .. ".out"})
    os.execv(backport, {}, {stdout = backport .. ".out"})
    local expected, got = io.readfile(host .. ".out"), io.readfile(backport .. ".out")
    assert(#expected > 0, "the host Network program printed nothing")
    if expected ~= got then
        os.execv("diff", {"-u", host .. ".out", backport .. ".out"}, {try = true})
    end
    assert(expected == got, "the backport Network differs from the host in " .. out)
end
