package("swift-bootstrap")
    set_kind("toolchain")
    set_homepage("https://www.swift.org")
    set_description("The swift.org compiler of a release, cut to what it takes to build the same release from source: the driver, the frontend and their host libraries")
    set_license("Apache-2.0 WITH Swift-exception")

    add_urls("https://download.swift.org/swift-$(version)-release/xcode/swift-$(version)-RELEASE/swift-$(version)-RELEASE-osx.pkg")
    add_versions("6.4.0", "8fd03185b98fe27f54a54631c2449decf75d5b466ce8e34abbd414141063c6aa")

    add_configs("recipe", {description = "The digest of this recipe, which decides what is kept from the toolchain, so a changed recipe is a different package.",
                           default = hash.strhash128("xmake.lua=" .. hash.sha256(path.join(os.scriptdir(), "xmake.lua"))), type = "string", readonly = true})

    local kept = {
        "usr/bin/swift-frontend", "usr/bin/swift-driver", "usr/bin/swift-package", "usr/lib/swift/host", "usr/lib/swift/shims",
        "usr/lib/swift/apinotes", "usr/lib/swift/module.modulemap", "usr/lib/swift/pm", "usr/lib/swift/macosx", "usr/lib/clang",
        "usr/share/pm"
    }

    on_install("@macosx", function (package)
        -- xmake unpacks no .pkg and leaves the source folder empty: what is expanded into it goes with the folder
        package:data_set("cleanable_sourcedir", os.curdir())
        local expanded = path.absolute("expanded")
        os.vrunv("pkgutil", {"--expand-full", package:originfile(), expanded})
        local payload = os.dirs(path.join(expanded, "*.pkg", "Payload"))[1]
        if not payload then
            raise("%s holds no package payload", package:originfile())
        end
        for _, item in ipairs(kept) do
            local from = path.join(payload, item)
            if not os.exists(from) then
                raise("the swift.org %s toolchain has no %s", package:version_str(), item)
            end
            local into = path.join(package:installdir(), (item:gsub("^usr/", "")))
            os.mkdir(path.directory(into))
            os.vcp(from, into, {symlink = true})
        end
        os.ln("swift-driver", path.join(package:installdir("bin"), "swiftc"))
        os.ln("swift-package", path.join(package:installdir("bin"), "swift-build"))
        local clang = path.filename(assert(os.dirs(package:installdir("lib", "clang", "*"))[1], "the toolchain has no clang resource folder"))
        os.ln(path.join("..", "clang", clang), path.join(package:installdir("lib", "swift"), "clang"))
    end)

    on_test(function (package)
        local version = os.iorunv(path.join(package:installdir("bin"), "swiftc"), {"--version"})
        local release = "swift-" .. package:version():major() .. "." .. package:version():minor() .. "-RELEASE"
        assert(version:find(release, 1, true), "swiftc of the swift-bootstrap package reports " .. version)
    end)
