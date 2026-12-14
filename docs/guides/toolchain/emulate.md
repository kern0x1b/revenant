# Run a port on an emulated device

`xmake emulate` runs a port on an emulated iPhone or iPad with a firmware's own userland, on a macOS arm64 host. This guide shows how to test a library on it, how to launch an application, and how to read a crash. The verbs and the verdicts are in the [commands reference](../../reference/toolchain/commands.md); the reasons for the design are in [the explanation](../../explanation/toolchain/design.md#why-there-is-an-emulator).

## Include the emulator

A port that runs on the emulator includes it after the `apple-ios` include:

    set_config("apple_minimum", "6.0")
    includes("@addon/revenant/apple-ios")
    includes("@addon/revenant/emulate")

The include requires the emulator package, the guest programs `revenant-runner` and `revenant-sblaunch`, and SwiftShader for OpenGL ES.

## Test a library

A device test of a library is a program that prints its own result and exits with the number of failures. It needs no UIKit and no SpringBoard:

    -- xmake.lua of the test port
    add_repositories("revenant /path/to/revenant")
    add_addons("revenant latest")
    set_config("apple_minimum", "6.0")
    add_deps("FoundationBackports")
    includes("@addon/revenant/apple-ios")
    includes("@addon/revenant/emulate")

    target("backports-test")
        set_kind("binary")
        add_rules("revenant::daemon")
        add_files("test.m")
        add_deps("FoundationBackports")
        add_frameworks("Foundation")
        set_values("revenant.version", "1.0")
        set_values("revenant.control", "packaging/control")

Then, from the test port:

    xmake f -p iphoneos -a armv7 -y
    xmake emulate install
    xmake emulate run /private/var/revenant/libexec/backports-test

`add_repositories` points at a working copy of the repository, so an edit under `modules/` or in a package reaches the test only once it is committed in that copy; see [the contributing guide](contributing.md#traps). `run` reports `pass`, `fail(exit N)`, `timeout`, `crash(signal N)` or `boot-blocked(...)` as its verdict, and its exit status is the same verdict.

A test that needs a longer budget takes `-s`, how long the command run may take to start (with `launch`, how long SpringBoard may take to accept the launch; with `until-exit`, how long the application may run, in guest seconds), and `-t`, how long a boot may go without output from the emulator before it is stopped. A whole boot may run ten times the `-t` value, so a busy host slows a boot without failing it. A device test that must hold its own clock sets `set_values("emulate.timing", "strict")`, and the run then refuses any scale but 1.

## Launch an application

`launch` installs the application and has SpringBoard start it, so that its `application:didFinishLaunchingWithOptions:` runs; `run` cannot do that, because a program started by `run` is outside SpringBoard.

    xmake f -p iphoneos -a armv7 --emulate_firmware=6.1.3+iPhone4.1 -y
    xmake emulate launch com.example.app tap 160 240 home

The steps after the bundle identifier are in points: `tap X Y`, `drag X1 Y1 X2 Y2`, `home`, and `until-exit`. After each step the emulator settles the screen and writes a snapshot. `until-exit` holds the guest until the application has ended, so an application that produces its result over time is given the time to produce it; the verdict says in `held` whether the application's own end or the run's budget came first.

Read what the run wrote with `xmake emulate log [TEXT]`, and the last frame with `xmake emulate shot [FILE]`. An application that writes into `/var/revenant` leaves its files in the run folder, which `launch` names.

The guest has no network unless `-n` or the target's `emulate.network` names `loopback` or `host`.

## Read a crash

A program that crashes on the guest says only where it stopped. `debug` starts it as the guest's first process, so the report holds only the program and what it loads, and stops where it crashes:

    xmake emulate debug /private/var/revenant/libexec/crasher

    /private/var/revenant/libexec/crasher stopped with signal 11 on iPhone3,1 6.0 (10A403)
      #0  pc     0x0000bf86  crasher`_wrong + 0x6
      #1  lr     0x0000bf7d  crasher`_main + 0x34
      #2  return 0x36e20b20  libdyld.dylib + 0x1b20

The frames are the chain the frame pointer holds, named by dyld's own list of images, with the nearest symbol of each image the toolchain holds as a file. The whole reading, registers and images included, is left beside the log as `debug.json`.

A boot that never ran the command says where it stopped: the emulator, a process that keeps crashing, SpringBoard, or the data migration. The reports the guest wrote are copied beside the verdict, and the first one names why its daemon was killed.

## Devices and releases

The emulator boots the `iphoneos-firmware` package the project requires as `emulated-firmware`. `emulate_firmware`
names it as `release+device`, for example `6.1.3+iPhone4.1`; without it, the firmware pinned for the configured
architecture and `apple_minimum` is booted. The emulator refuses a device without a profile, or a release whose Darwin
it does not emulate, with the reason.

The first run of a firmware takes its root filesystem from the package, marks Setup Assistant done, and boots it once past the data migration. The result is a golden image under `.cache/emulator/golden.noindex/`, keyed by device, build and the emulator package. Each run after that clones it, so the first run is slow and the rest are not. The golden image's name is a link to a generation folder: a new golden image is built beside the old one and published by swapping the link, and a reader keeps the generation it holds. A generation that a new one replaces stays for `REVENANT_GENERATION_GRACE` seconds (an hour by default) and then goes once nothing holds it. A golden image of an older emulator package is retired when the new one is made, by the same rule.

Several ports and sessions emulate at once. A boot takes one of the machine's slots. The number of slots is the larger of 1 and the smaller of `cores - 2` and `(total memory in MB - 4096) // 4800`, from the CPU count and the total memory. A session waits for a slot when all are taken, and a second session waits for a golden image being built rather than building it again.

## Time

The guest's clock runs slower than the host's. `--scale` is how many host seconds one guest second takes, and it defaults to 10. Raise it for a slow test; lower it only with a reason. The scale is printed by each run and recorded in the verdict, with `guest_seconds` beside `host_seconds`, so a test that measures time can convert them.

## Clean up

    xmake emulate clean          this port's images
    xmake emulate clean -a       every image and golden image

Images unused for `--prune-hours` (default 24) are removed by the next `xmake emulate` run.
