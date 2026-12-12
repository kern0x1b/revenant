-- The arm64 slice of an alias class must link with the pinned ld64. The metaclass alias of REVENANT_ALIAS (a
-- _OBJC_METACLASS_$_X .set to _OBJC_METACLASS_$_RevenantX) makes ld64 956.6 assert in OptimizeCategories<arm64>
-- ("classROAtom != NULL", objc.cpp:877), so the arm64 linkage exports the class alias only.
-- This links the real RevenantDispatchClasses.m, the object that asserted, alone and with the flags of the build.
import("core.project.project")

local backports = path.absolute(path.join(os.scriptdir(), ".."))

local function first(pattern)
    local values = os.files(pattern)
    return values[1] or raise("no file matches %s", pattern)
end

function main()
    local ld64 = first(path.join(project.required_package("ld64"):installdir(), "**", "bin", "ld"))
    local clang = first(path.join(project.required_package("llvm"):installdir(), "**", "bin", "clang"))
    local sdk = os.dirs(path.join(project.required_package("iphoneos-sdk"):installdir(), "**", "Developer.app", "Contents",
                                  "Developer", "Platforms", "iPhoneOS.platform", "Developer", "SDKs", "iPhoneOS*.sdk"))[1]
                or raise("the iphoneos-sdk package has no iPhoneOS SDK")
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

    local library = path.join(folder, "libalias.dylib")
    local ok, errors = os.iorunv(ld64, {"-dynamic", "-dylib", "-arch", "arm64", "-syslibroot", sdk,
                                        "-platform_version", "ios", "7.0.0", "26.2",
                                        "-install_name", "/usr/lib/revenant/alias-metaclass.dylib",
                                        "-framework", "Foundation", "-o", library, object})
    assert(os.isfile(library), "ld64 did not link the arm64 alias object:\n" .. tostring(errors or ok))
    print("alias metaclass arm64: RevenantDispatchClasses.m links with ld64 and exports no metaclass alias")
end
