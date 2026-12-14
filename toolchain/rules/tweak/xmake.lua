rule("tweak")
    add_deps("apple-ios")

    on_load(function (target)
        target:set("kind", "shared")
        target:set("prefixname", "")
        target:set("extension", ".dylib")
        target:add("packages", "ldid", "firmware-tools")
        local installed = target:values("revenant.install")
        if not installed then
            local layout = import("revenant.apple.device_layout", {anonymous = true})
            -- a library of revenant's own names its folder under the device root; a tweak takes Apple's folder for tweaks
            local library = target:values("revenant.library")
            installed = library and layout.lib(library) or layout.system_folder("tweaks")
        end
        target:data_set("revenant.install", installed)
        target:add("shflags", "-install_name", installed .. "/" .. target:filename(), {force = true})
    end)

    after_link(function (target)
        import("revenant.apple.platform")
        platform.verify_packages(target)
        platform.verify_inputs(target)
        platform.verify_placed(target, target:data("revenant.install") .. "/" .. target:filename())
    end)

    on_install(function (target)
        import("revenant.apple.platform")
        local folder = path.join(target:installdir(), target:data("revenant.install"))
        platform.install_placed(target, target:data("revenant.install") .. "/" .. target:filename())
        local filter = target:values("tweak.filter")
        if filter then
            os.vcp(path.absolute(filter, target:scriptdir()), path.join(folder, target:basename() .. ".plist"))
        end
        platform.install_files(target)
    end)
