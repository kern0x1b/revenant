rule("app")
    add_deps("apple-ios")

    on_load(function (target)
        target:set("kind", "binary")
        target:add("packages", "ldid")
        target:add("ldflags", "-Wl,-headerpad_max_install_names", {force = true})
    end)

    before_link(function (target)
        local linking = import("revenant.apple.linking")
        if #table.wrap(target:values("revenant.rebind")) > 0 then
            for _, framework in ipairs(linking.weak_frameworks(linking.linked_images(target))) do
                target:add("ldflags", "-Wl,-weak_framework," .. framework, {force = true})
            end
        end
        local first = linking.link_first_libraries(target)
        if #first == 0 then
            return
        end
        local links = {}
        for _, group in ipairs(target:get_from("links", "*") or {}) do
            table.join2(links, group)
        end
        for _, order in ipairs(linking.link_orders(first, links)) do
            target:add("linkorders", order)
        end
    end)

    after_link(function (target)
        import("revenant.apple.platform")
        platform.verify_packages(target)
        platform.verify_inputs(target)
        platform.verify(target, target:targetfile(), {imports = false})
    end)

    after_build(function (target)
        import("revenant.apple.platform")
        target:data_set("revenant.bundle", platform.application(target))
    end)

    on_install(function (target)
        import("revenant.apple.platform")
        local built = path.join(target:targetdir(), target:basename() .. ".app")
        if not os.isdir(built) then
            built = platform.application(target)
        end
        local folder = path.join(target:installdir(), target:values("revenant.install") or "/Applications")
        os.mkdir(folder)
        os.vcp(built, folder .. "/")
        platform.install_files(target)
    end)
