package("xmake")
    set_kind("binary")
    set_homepage("https://xmake.io")
    set_description("The official xmake 3.1.3 release, run as shipped: revenant downloads the release bundle of the host architecture, pinned in its bundles table by sha256, and runs it with no patches")
    set_license("Apache-2.0")

    -- The release bundles xmakew downloads, one per host architecture, pinned by sha256. xmakew reads these lines
    -- (its sed pattern: ["<arch>"] = {"<url>", "<sha256>"}); it runs the bundle of the host as shipped, with no source build.
    local bundles = {
        ["macos-arm64"] = {"https://github.com/xmake-io/xmake/releases/download/v3.1.3/xmake-bundle-v3.1.3.macos.arm64", "6d32c0c94b2c4dcc3a6bad691f7cad84de4d3868a42682c70ad307b5ed34e3b8"},
        ["macos-x86_64"] = {"https://github.com/xmake-io/xmake/releases/download/v3.1.3/xmake-bundle-v3.1.3.macos.x86_64", "87683694c27528a203d8a1a1d621cb54e4e3a87e3e0973024d2d427a04a1c542"},
    }
    add_versions("3.1.3", "6d32c0c94b2c4dcc3a6bad691f7cad84de4d3868a42682c70ad307b5ed34e3b8")
