package("xmake")
    set_kind("binary")
    set_homepage("https://xmake.io")
    set_description("The official xmake 3.1.3 release, run as shipped: revenant downloads the release bundle of the host architecture, pinned in bundles.txt by sha256, and runs it with no patches")
    set_license("Apache-2.0")

    -- xmakew reads bundles.txt; the recipe only records the version the bundles are pinned to
    add_versions("3.1.3", "6d32c0c94b2c4dcc3a6bad691f7cad84de4d3868a42682c70ad307b5ed34e3b8")
