# The probes and the scripts

## Device probes

The probes are in `frameworks/WebKit/src/device-tools/`. Each one runs on the phone, links nothing of
WebKit unless it says so, and prints its result.

The phone is reached through Revenant's device module, which reads `device.env` at the top of the
checkout: `xmake device -P . run COMMAND` from a shell, and `run`, `copy` and `fetch` from Lua.
`frameworks/WebKit/tests/device/harness.lua` runs the test pages. Before every command the module
starts the `iproxy` tunnel when its port does not answer, because a dead tunnel answers "connection refused".

| Tool | What it does |
| --- | --- |
| `revtouch.c` | Injects a synthetic touch through the IOKit HID digitizer. Arguments: `revtouch tap\|down\|move\|up X Y` or `revtouch swipe X Y X2 Y2`. Coordinates are screen points; the screen is 320x480 on this phone. |
| `revmem.c` | `revmem <pid\|process-name>`: dirty and resident memory of a process, summed by VM tag. Run as root. |
| `revpid.c` | `revpid [name]`: the pid of each running process, or only those whose name matches. The device has no `ps`. |
| `raise-memory-limit.c` | Raises the memory limit of a process. |

## Building the probes

The `webkit-device-tools` package, `frameworks/WebKit/src/device-tools/xmake.lua`, compiles the four
C probes for armv7. Each one is signed with the entitlements in `frameworks/WebKit/src/device-tools/entitlements/`
that it needs. The package is built with the port. `xmake where -P . webkit-device-tools` prints
its folder:

```sh
scp -P <port> "$(xmake where -P . webkit-device-tools)/bin/revmem" root@<phone>:/usr/bin/revmem
```

## Scripts on the host

The scripts are Lua, run as `xmake l -P . frameworks/WebKit/tools/<name>.lua`. Each one prints its
usage with `--help`.

| Script | What it does |
| --- | --- |
| `carry_check.lua` | Checks that the patched engine tree holds what the port needs, as listed in `frameworks/WebKit/tests/data/carry-manifest.txt`. Every engine build runs it first. |
| `port_delta.lua` | Shows how the patch series differs from upstream, by area, and which changed files carry the `WEBKIT_IOS6` guard. |
| `carry_audit.lua` | Lists the files whose port markers differ from a reference tree. |
| `symbol_check.lua` | Compares the engine's imported symbols and exported classes with `frameworks/WebKit/tests/data/carry-symbols.txt`. `--pin` records the rejected imports and this build's exported classes in the baseline, once each has been checked on the device. |
| `required_encodings.lua` | Writes `frameworks/WebKit/tests/host/required-encodings.txt`, read from `TextCodecICU.cpp`. |
| `check_cacert.lua` | Checks the application's trust store against the reviewed hash. |
