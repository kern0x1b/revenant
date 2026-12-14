if is_plat("iphoneos") then
    return
end

local here = os.scriptdir()
includes(path.join(os.projectdir(), "toolchain", "tests", "suites.lua"))

suites("webkit_packages", {"webkit_engine_package_test"}, {"ld64", "ldid", "iphoneos-sdk", "llvm", "strip"}, nil, nil, here)
