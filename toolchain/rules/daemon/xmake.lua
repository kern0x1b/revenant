rule("daemon")
    add_deps("apple-ios")

    on_load(function (target)
        target:set("kind", "binary")
        target:add("packages", "ldid", "firmware-tools")
    end)

    -- a daemon is installed under the device root's libexec unless its target names another folder; the system
    -- partition keeps only what Apple's own folders need, so a daemon does not fill it
    after_link(function (target)
        import("revenant.apple.platform")
        local layout = import("revenant.apple.device_layout")
        platform.verify_packages(target)
        platform.verify_inputs(target)
        platform.verify_placed(target, (target:values("revenant.install") or layout.libexec()) .. "/" .. target:filename())
    end)

    on_install(function (target)
        import("revenant.apple.platform")
        local layout = import("revenant.apple.device_layout")
        platform.install_placed(target, (target:values("revenant.install") or layout.libexec()) .. "/" .. target:filename())
        platform.install_files(target)
    end)
