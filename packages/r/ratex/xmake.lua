package("ratex")
    set_kind("library")
    set_homepage("https://github.com/erweixin/RaTeX")
    set_description("RaTeX 0.1.14, the LaTeX math layout of react-native-enriched-markdown: the ratex-ffi staticlib built from the source archive for armv7 iOS 6.0 with the pinned nightly and build-std, with its C header. The revenant-ios/RaTeX fork at patched/v0.1.14 adds the Cargo.lock the source archive ships without")
    set_license("MIT")

    add_urls("https://github.com/revenant-ios/RaTeX/archive/c12b87b1a76bdfae7a51663c8da83da4c6243166.tar.gz")
    add_versions("0.1.14", "0b81cbcd431445225e3db26d6730dfff5e610a20ac6e74fd2a12ab8f0882970b")
    add_deps("revenant@rust nightly-2026-10-22", {alias = "rust", kind = "binary"})
    add_configs("revision", {description = "Raised when the install script changes, since the script is not part of the install path.", default = "3", readonly = true})

    on_install(function (package)
        local envs = package:dep("rust"):envs() or {}
        local bin = table.wrap(envs.REVENANT_RUST_BIN)[1] or raise("revenant@rust names no toolchain folder; reinstall it")
        local cargo_home = table.wrap(envs.REVENANT_RUST_CARGO_HOME)[1] or raise("revenant@rust names no cargo home; reinstall it")
        local rust = import("revenant.rust", {anonymous = true})
        local spec = rust.spec()
        cargo_home = rust.home(cargo_home, path.join(package:builddir(), "cargo-home"))
        os.vrunv(path.join(bin, "cargo"), {"rustc", "-p", "ratex-ffi", "--lib", "--crate-type", "staticlib", "--release", "--locked",
                                           "--config", "profile.release.lto=false", "--target", spec,
                                           "--target-dir", path.join(os.curdir(), "target"),
                                           "-Zbuild-std=core,alloc,std,panic_abort", "-Zjson-target-spec",
                                           "-j", tostring(os.default_njob())},
                 {envs = {PATH = bin .. path.envsep() .. os.getenv("PATH"), CARGO_HOME = cargo_home, RUSTFLAGS = "-Cembed-bitcode=no"}})
        local built = path.join("target", "armv7-apple-ios6", "release", "libratex_ffi.a")
        assert(os.isfile(built), "the build produced no libratex_ffi.a")
        os.mkdir(package:installdir("lib"))
        os.mkdir(package:installdir("include"))
        os.mkdir(package:installdir("licenses"))
        os.cp(built, package:installdir("lib"))
        os.cp(path.join("crates", "ratex-ffi", "include", "ratex.h"), package:installdir("include"))
        io.writefile(path.join(package:installdir("include"), "module.modulemap"), "module RaTeXFFI {\n    header \"ratex.h\"\n    export *\n}\n")
        os.cp("LICENSE", package:installdir("licenses"))
        local swift = path.join("platforms", "ios", "Sources", "Ratex")
        os.mkdir(package:installdir("swift"))
        for _, name in ipairs({"DisplayList.swift", "RaTeXEngine.swift", "RaTeXFontLoader.swift", "RaTeXRenderer.swift"}) do
            os.cp(path.join(swift, name), package:installdir("swift"))
        end
        os.mkdir(package:installdir("fonts"))
        for _, file in ipairs(os.files(path.join(swift, "Fonts", "*.ttf"))) do
            os.cp(file, package:installdir("fonts"))
        end
    end)
