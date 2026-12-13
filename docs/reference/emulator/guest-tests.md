# Guest regression tests

The guest programs under `emulator/tests/guest/` are armv7 programs that run inside the emulated device and print one line per check.
The programs that no target ran, or that printed without a verdict, were removed in #286 (signals, remap, smc, purgable, sysctl_hw,
coreimage, gles2, longrun, and the path, DNS and minimal probes). The kept ones are the connect probes (`connect/`, `connect_dispatch/`,
`connect_kevent64.c`, `connect_writable.c`, `connect_writable_dispatch.c`), `it_probe/it_probe.c` and `monitor_counter/monitor_counter.c`.
Their runner scripts were removed with the programs that the scripts ran, so each kept guest is built from its own `xmake.lua` and run by
hand under the emulator.

A test started from `/etc/launchd.conf` must return from `launchctl` at once. launchctl waits for
each child that launchd.conf starts, and launchd loads the LaunchDaemons only after that, so a test
that blocks there keeps the Mach services it needs (for Core Image, com.apple.cvmsServ, which
launchd registers with its daemon's plist) from appearing. A test has to start after those services
are registered, as a device's applications do; the emulator runner does both: it forks, the parent
exits, the child calls `setsid`, and it starts the test once the services are registered.
