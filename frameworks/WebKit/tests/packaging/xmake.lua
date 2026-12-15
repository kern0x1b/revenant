if is_plat("iphoneos") then
    return
end

suites("webkit_packages", {"engine_flags_test", "webkit_engine_package_test"}, {"ld64", "ldid", "iphoneos-sdk", "llvm", "strip"}, nil, nil, os.scriptdir())
