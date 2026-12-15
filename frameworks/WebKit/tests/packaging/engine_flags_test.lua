function failures(opt)
    local engine = import("engine", {rootdir = path.join(os.projectdir(), "frameworks", "WebKit", "src", "modules"), anonymous = true})
    local ctx = {variant = "system", stubs = "stubs", libcxx = "libcxx", libxslt = "libxslt", woff2 = "woff2", brotli = "brotli", libpsl = "libpsl"}
    local found = {}
    if not table.contains(engine.flags(ctx).cxxflags, "-fno-cxx-modules") then
        table.insert(found, "the engine's C++ flags do not disable C++ modules, so clang reports __has_feature(modules) from C++20 and the PAL drops its CoreMedia declarations")
    end
    return found
end
