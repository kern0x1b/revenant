local EXPECTED = "f66dff1bdf8f96060b8177976f8b7d9254bc89bc4db933d769f7384d28480bc9"

local USAGE = [[usage: ./xmakew l frameworks/WebKit/tools/check_cacert.lua
  verifies that examples/webview-host/cacert.pem, the trust store the standalone application carries, is the reviewed
  bundle, by its pinned sha256. A new bundle is reviewed by hand and its hash is put here in the same commit.]]

function main(...)
    local tree = import("lib.tree", {rootdir = os.scriptdir(), anonymous = true})
    local given = tree.arguments({...}, {help = "switch"})
    if given.help then
        print(USAGE)
        return
    end
    local bundle = tree.member("examples", "webview-host", "cacert.pem")
    if not os.isfile(bundle) then
        raise("check_cacert: cannot read %s", bundle)
    end
    local actual = hash.sha256(bundle)
    if actual ~= EXPECTED then
        raise("examples/webview-host/cacert.pem is not the reviewed bundle\n  expected %s\n  found    %s", EXPECTED, actual)
    end
    print("examples/webview-host/cacert.pem matches the reviewed bundle (" .. EXPECTED .. ")")
end
