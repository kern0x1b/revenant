local here = os.scriptdir()
add_requires("toolchain@ld64 956.6", {alias = "ld64"})
add_requires("toolchain@ldid 2.1.5-procursus7+23.gaf86971", {alias = "ldid"})
add_requires("toolchain@iphoneos-sdk 26.2", {alias = "iphoneos-sdk"})
add_requires("toolchain@llvm 21.1.6", {alias = "llvm"})
add_requires("toolchain@cctools-strip 1030.6.3", {alias = "strip", system = false})

local packages = {"ld64", "ldid", "iphoneos-sdk", "llvm", "strip"}

suites("revenant_apple_compat_light", {"compat_test"}, {}, nil, {}, here)
suites("revenant_apple_compat_packages", {"sincospi_test"}, packages, nil, {}, here)
