# Move an application from the addon to a checkout

revenant used to reach a project through an xmake addon of its own fork: `add_addons("revenant", {sourcedir = ...})` installed it, and `@addon/revenant/...` named its files. Stock xmake 3.1.3 has no such addon, so this mechanism is gone. A project now includes the revenant toolchain straight from a revenant checkout, by its path, the same way the revenant root project does.

## The lines

Before (the addon of the fork):

    add_addons("revenant", {sourcedir = "<worktree>/toolchain"})
    set_config("apple_minimum", "6.0")
    includes("@addon/revenant/apple-ios")
    includes("@addon/revenant/emulate")
    target("app")
        add_rules("@addon/revenant/app")

After (stock xmake 3.1.3, one revenant checkout, named by its path):

    add_repositories("revenant <path to the revenant checkout>")
    includes("<path to the revenant checkout>/toolchain/includes/revenant.lua")
    set_config("apple_minimum", "6.0")
    includes("<path to the revenant checkout>/toolchain/includes/apple-ios")
    includes("<path to the revenant checkout>/toolchain/includes/emulate")
    target("app")
        add_rules("app")

What changed:

- `add_addons(...)` is removed. `add_repositories("revenant <path>")` names the checkout, and its packages (`revenant@ld64`, `revenant@iphoneos-sdk` and the others) come from its package store.
- `includes("@addon/revenant/X")` becomes `includes("<path>/toolchain/includes/X")`, and `includes("<path>/toolchain/includes/revenant.lua")` comes first. That one line makes the toolchain modules, toolchains and rules visible to the project.
- `add_rules("@addon/revenant/app")` becomes `add_rules("app")`: the rules are plain names once `revenant.lua` is included.
- `includes("@addon/revenant/emulate")` becomes `includes("<path>/toolchain/includes/emulate")`.

Keep the checkout at the commit your application is pinned to. A recipe of the package store is read from that checkout, so the toolchain and its recipes come from the same commit.

## Why `revenant.lua` comes first

Recipes of the revenant packages (`firmware-tools`, `render-png`, `emulator`, `air2es`) import the toolchain's modules by name. A recipe cannot add a module folder itself, so the project that installs them must include `revenant.lua`. Without it, `require` stops with `needs the revenant toolchain modules: the project that requires it must include <revenant>/toolchain/includes/revenant.lua`.

## Check the move

Configure the application for the device from its own folder, with the xmake of the checkout's bundle or any xmake 3.1.3:

    xmake f -p iphoneos -a armv7 -y

A configure that installs the packages prints `install <name> ... ok` for each. A missing include stops the configure with the message above.
