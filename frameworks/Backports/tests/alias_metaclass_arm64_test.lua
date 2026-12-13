-- The arm64 slice of an alias class must link with the pinned ld64. The metaclass alias of REVENANT_ALIAS (a
-- _OBJC_METACLASS_$_X .set to _OBJC_METACLASS_$_RevenantX) makes ld64 956.6 assert in OptimizeCategories<arm64>
-- ("classROAtom != NULL", objc.cpp:877), so the arm64 linkage exports the class alias only.
-- This links the real RevenantDispatchClasses.m, the object that asserted, alone and with the flags of the build.
local backports = path.absolute(path.join(os.scriptdir(), ".."))

local function first(pattern)
    local values = os.files(pattern)
    return values[1] or raise("no file matches %s", pattern)
end

function main()
    local cache = os.getenv("REVENANT_CACHE") or raise("REVENANT_CACHE is unset")
    local packages = path.join(cache, "xmake-global", ".xmake", "packages")
    local ld64 = first(path.join(packages, "l", "ld64", "956.6", "**", "bin", "ld"))
    local clang = first(path.join(packages, "l", "llvm", "23.1.3", "**", "bin", "clang"))
    local sdk = os.dirs(path.join(packages, "i", "iphoneos-sdk", "26.2", "**", "Developer.app", "Contents", "Developer",
                                  "Platforms", "iPhoneOS.platform", "Developer", "SDKs", "iPhoneOS*.sdk"))[1]
                or raise("the iphoneos-sdk 26.2 package has no iPhoneOS SDK")
    local folder = path.join(os.projectdir(), ".cache", "scratch", "backports-alias-metaclass")
    os.rm(folder)
    os.mkdir(folder)

    local object = path.join(folder, "RevenantDispatchClasses.o")
    os.vrunv(clang, {"-target", "arm64-apple-ios7.0", "-miphoneos-version-min=7.0", "-isysroot", sdk, "-fobjc-arc",
                     "-Wno-incompatible-sysroot", "-c", path.join(backports, "src", "libSystem", "RevenantDispatchClasses.m"),
                     "-o", object})
    local symbols = os.iorunv("nm", {object})
    assert(not symbols:find("_OBJC_METACLASS_$_OS_dispatch_queue", 1, true),
           "the arm64 object exports the metaclass alias _OBJC_METACLASS_$_OS_dispatch_queue: ld64 asserts on it")

    -- The objc classes and the message shims that the rest of libSystemBackports defines are undefined here; they are
    -- allowed as undefined so the objc pass runs on this object alone.
    local undefined = {}
    for _, name in ipairs(os.iorunv("nm", {"-u", object}):split("\n", {plain = true})) do
        if name:find("^_OBJC_CLASS_%$_") or name:find("^_objc_msgSendClass%$") then
            table.insert(undefined, "-U")
            table.insert(undefined, name)
        end
    end
    local library = path.join(folder, "libalias.dylib")
    local ok, errors = os.iorunv(ld64, table.join({"-dynamic", "-dylib", "-arch", "arm64", "-syslibroot", sdk,
                                                   "-platform_version", "ios", "7.0.0", "26.2",
                                                   "-install_name", "/usr/lib/revenant/alias-metaclass.dylib",
                                                   "-lSystem", "-lobjc", "-framework", "Foundation"},
                                                  undefined, {"-o", library, object}))
    assert(os.isfile(library), "ld64 did not link the arm64 alias object:\n" .. tostring(errors or ok))
    print("alias metaclass arm64: RevenantDispatchClasses.m links with ld64 and exports no metaclass alias")
end
