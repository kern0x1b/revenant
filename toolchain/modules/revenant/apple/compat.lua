import("byteorder", {rootdir = path.join(os.scriptdir(), "..")})

ARRIVED = {
    __bswapdi2 = {iOS = "3.0"},
    __bswapsi2 = {iOS = "3.0"},
    __floatundidf = {iOS = "3.0"},
    __floatundisf = {iOS = "3.0"},
    __floatunsidf = {iOS = "3.0"},
    __floatunsisf = {iOS = "3.0"},
    aligned_alloc = {iOS = "13.0", Macos = "10.15", tvOS = "13.0", watchOS = "6.0"},
    arc4random_buf = {iOS = "4.3", Macos = "10.7"},
    __progname = {iOS = "6.0"},
    __invert_f2 = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    __invert_f3 = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    __invert_f4 = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    __invert_d2 = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    __invert_d3 = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    __invert_d4 = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    clock_gettime = {iOS = "10.0", Macos = "10.12", tvOS = "10.0", watchOS = "3.0"},
    os_system_version_get_current_version = {iOS = "10.0"},
    fdopendir = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    fstatat = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    posix_memalign = {iOS = "3.0", Macos = "10.6"},
    openat = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    fchmodat = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    unlinkat = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    __sincos_stret = {iOS = "7.0", Macos = "10.9"},
    __sincosf_stret = {iOS = "7.0", Macos = "10.9"},
    __sincospif = {iOS = "7.0", Macos = "10.9"},
    __sincospi = {iOS = "7.0", Macos = "10.9"},
    __sinpif = {iOS = "7.0", Macos = "10.9"},
    __cospif = {iOS = "7.0", Macos = "10.9"},
    __tanpif = {iOS = "7.0", Macos = "10.9"},
    __sinpi = {iOS = "7.0", Macos = "10.9"},
    __cospi = {iOS = "7.0", Macos = "10.9"},
    __tanpi = {iOS = "7.0", Macos = "10.9"},
    __strlcpy_chk = {iOS = "7.0", Macos = "10.9"},
    __strlcat_chk = {iOS = "7.0", Macos = "10.9"},
    __ulock_wait = {iOS = "10.0", Macos = "10.12", tvOS = "10.0", watchOS = "3.0"},
    __ulock_wake = {iOS = "10.0", Macos = "10.12", tvOS = "10.0", watchOS = "3.0"},
    ffsll = {iOS = "7.0.6"},
    flsll = {iOS = "7.0.6"},
    OSAtomicIncrement32 = {iOS = "7.1.2"},
    OSAtomicIncrement32Barrier = {iOS = "7.1.2"},
    OSAtomicDecrement32 = {iOS = "7.1.2"},
    OSAtomicDecrement32Barrier = {iOS = "7.1.2"},
    OSAtomicIncrement64 = {iOS = "7.1"},
    OSAtomicIncrement64Barrier = {iOS = "7.1"},
    OSAtomicDecrement64 = {iOS = "7.1"},
    OSAtomicDecrement64Barrier = {iOS = "7.1"},
    timingsafe_bcmp = {iOS = "11.0"},
    rpmatch = {iOS = "13.4"},
    timespec_get = {iOS = "13.4"},
    strtonum = {iOS = "14.0"},
    strsignal_r = {iOS = "14.0"},
    strchrnul = {iOS = "18.4"},
    clock_getres = {iOS = "10.0", Macos = "10.12", tvOS = "10.0", watchOS = "3.0"},
    clock_gettime_nsec_np = {iOS = "10.0", Macos = "10.12", tvOS = "10.0", watchOS = "3.0"},
    os_unfair_lock_lock = {iOS = "10.0", Macos = "10.12", tvOS = "10.0", watchOS = "3.0"},
    os_unfair_lock_trylock = {iOS = "10.0", Macos = "10.12", tvOS = "10.0", watchOS = "3.0"},
    os_unfair_lock_unlock = {iOS = "10.0", Macos = "10.12", tvOS = "10.0", watchOS = "3.0"},
    os_unfair_recursive_lock_lock_with_options = {iOS = "12.0", Macos = "10.14", tvOS = "12.0", watchOS = "5.0"},
    os_unfair_recursive_lock_unlock = {iOS = "12.0", Macos = "10.14", tvOS = "12.0", watchOS = "5.0"},
    memset_s = {iOS = "7.0", Macos = "10.9"},
    objc_allocWithZone = {iOS = "7.0", Macos = "10.9"},
    objc_opt_self = {iOS = "11.0", Macos = "10.13", tvOS = "11.0", watchOS = "4.0"},
    voucher_adopt = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    voucher_copy = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    os_release = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    qos_class_self = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    dispatch_block_create = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    dispatch_block_create_with_qos_class = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    dispatch_block_perform = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    dispatch_block_wait = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    dispatch_block_notify = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    dispatch_block_cancel = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    dispatch_block_testcancel = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    os_unfair_lock_assert_owner = {iOS = "10.0", Macos = "10.12", tvOS = "10.0", watchOS = "3.0"},
    os_unfair_lock_assert_not_owner = {iOS = "10.0", Macos = "10.12", tvOS = "10.0", watchOS = "3.0"},
    dispatch_activate = {iOS = "10.0", Macos = "10.12", tvOS = "10.0", watchOS = "3.0"},
    ["dispatch_assert_queue$V2"] = {iOS = "10.0", Macos = "10.12", tvOS = "10.0", watchOS = "3.0"},
    ["dispatch_assert_queue_not$V2"] = {iOS = "10.0", Macos = "10.12", tvOS = "10.0", watchOS = "3.0"},
    dispatch_assert_queue_barrier = {iOS = "10.0", Macos = "10.12", tvOS = "10.0", watchOS = "3.0"},
    ["dispatch_queue_create_with_target$V2"] = {iOS = "10.0", Macos = "10.12", tvOS = "10.0", watchOS = "3.0"},
    dispatch_queue_attr_make_initially_inactive = {iOS = "10.0", Macos = "10.12", tvOS = "10.0", watchOS = "3.0"},
    dispatch_queue_attr_make_with_autorelease_frequency = {iOS = "10.0", Macos = "10.12", tvOS = "10.0", watchOS = "3.0"},
    dispatch_queue_attr_make_with_qos_class = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    dispatch_queue_get_qos_class = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    os_signpost_enabled = {iOS = "12.0", Macos = "10.14", tvOS = "12.0", watchOS = "5.0"},
    os_signpost_id_generate = {iOS = "12.0", Macos = "10.14", tvOS = "12.0", watchOS = "5.0"},
    os_signpost_id_make_with_pointer = {iOS = "12.0", Macos = "10.14", tvOS = "12.0", watchOS = "5.0"},
    _os_signpost_emit_with_name_impl = {iOS = "12.0", Macos = "10.14", tvOS = "12.0", watchOS = "5.0"},
    linkat = {iOS = "8.0"},
    mkdirat = {iOS = "8.0"},
    renameat = {iOS = "8.0"},
    CCRandomGenerateBytes = {iOS = "8.0"},
    renamex_np = {iOS = "10.0"},
    fclonefileat = {iOS = "10.0"},
    sysdir_start_search_path_enumeration = {iOS = "10.0"},
    sysdir_get_next_search_path_enumeration = {iOS = "10.0"},
    dirstat_np = {iOS = "11.0", Macos = "10.13"}
}

REQUIRED = {
    dirstat_np = {"openat", "fstatat"}
}

PROCESS_WIDE = {
    os_unfair_lock_lock = true,
    os_unfair_lock_trylock = true,
    os_unfair_lock_unlock = true,
    os_unfair_recursive_lock_lock_with_options = true,
    os_unfair_recursive_lock_unlock = true
}

CHANGED = {
    dispatch_get_global_queue = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    dispatch_async = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    dispatch_sync = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    dispatch_group_async = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    dispatch_group_notify = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    dispatch_after = {iOS = "8.0", Macos = "10.10", tvOS = "9.0", watchOS = "2.0"},
    dispatch_queue_create = {iOS = "10.0", Macos = "10.12", tvOS = "10.0", watchOS = "3.0"},
    dispatch_resume = {iOS = "10.0", Macos = "10.12", tvOS = "10.0", watchOS = "3.0"},
    dispatch_source_set_event_handler = {iOS = "10.0", Macos = "10.12", tvOS = "10.0", watchOS = "3.0"}
}

-- The shims the Swift runtime's Dispatch overlay calls on every release, with no availability check around the calls
-- (the overlay commits of revenant-ios/swift on patched/swift-5.4.3-RELEASE, 6378e9214549): the overlay's calls are the same on every release, and each shim makes
-- the system's call where the release has it, so each is linked into an image of any deployment, not only one below
-- the release that has the symbol.
OVERLAID = {
    ["dispatch_get_global_queue"] = true, ["dispatch_async"] = true, ["dispatch_sync"] = true,
    ["dispatch_group_async"] = true, ["dispatch_group_notify"] = true, ["dispatch_after"] = true,
    ["dispatch_source_set_event_handler"] = true, ["dispatch_activate"] = true,
    ["dispatch_assert_queue$V2"] = true, ["dispatch_assert_queue_barrier"] = true, ["dispatch_assert_queue_not$V2"] = true,
    ["dispatch_queue_attr_make_initially_inactive"] = true, ["dispatch_queue_attr_make_with_autorelease_frequency"] = true
}

-- The shim the libSystem backport falls back to on every release: the generated trampoline of libSystemBackports calls
-- ___revenant_fb_memset_s, which frameworks/Backports/src/libSystem/RevenantMemsetS.c defines through revenant_memset_s
-- of this package. That file is built into the library on every deployment, so the shim is linked into every deployment,
-- not only one below iOS 7.0, the release that arrived memset_s.
FALLBACK = {
    memset_s = true
}

EMITTED = {
    {by = "arclite, which clang force-loads when -fobjc-arc is on the link and not only on the compile",
     symbols = {"objc_retain", "objc_release", "objc_autorelease", "objc_retainAutorelease", "objc_retainAutoreleasedReturnValue",
                "objc_autoreleaseReturnValue", "objc_retainAutoreleaseReturnValue", "objc_retainBlock", "objc_storeStrong",
                "objc_storeWeak", "objc_loadWeak", "objc_loadWeakRetained", "objc_initWeak", "objc_destroyWeak",
                "objc_copyWeak", "objc_moveWeak", "objc_autoreleasePoolPush", "objc_autoreleasePoolPop"}},
    {by = "libBlocksRuntime, which the toolchain links below 3.2",
     symbols = {"_Block_copy", "_Block_release", "_Block_object_assign", "_Block_object_dispose",
                "_NSConcreteStackBlock", "_NSConcreteGlobalBlock", "_NSConcreteMallocBlock"}},
    {by = "the libc++abi of revenant@libcxx, which an image that uses them links",
     symbols = {"__emutls_get_address", "__cxa_thread_atexit", "__atomic_load", "__atomic_store", "__atomic_exchange",
                "__atomic_compare_exchange", "__atomic_is_lock_free"}},
    {by = "dyld from 9.0 on, and below it by the -femulated-tls the toolchain compiles with",
     symbols = {"_tlv_atexit", "_tlv_bootstrap"}}
}

GUARDED = {
    {by = "compiler-rt's os_version_check.c, which the toolchain links into every image with an #available or @available: " ..
          "__isPlatformVersionAtLeast calls it only after testing the pointer it keeps, and below the release that has it reads " ..
          "the ProductVersion of SystemVersion.plist, the release's own record of its version",
     symbols = {"_availability_version_check"}}
}

function guarded()
    local found = {}
    for _, group in ipairs(GUARDED) do
        for _, symbol in ipairs(group.symbols) do
            found[symbol] = group.by
        end
    end
    return found
end

function emitted()
    local found = {}
    for _, group in ipairs(EMITTED) do
        for _, symbol in ipairs(group.symbols) do
            found[symbol] = group.by
        end
    end
    return found
end

function arrived(system)
    local found = {}
    for symbol, releases in pairs(ARRIVED) do
        found[symbol] = releases[system]
    end
    return found
end

function process_wide()
    return table.copy(PROCESS_WIDE)
end

function sources()
    return import("revenant.data", {anonymous = true}).src("apple-compat")
end

function provided(system)
    local found = arrived(system)
    for symbol, releases in pairs(CHANGED) do
        found[symbol] = releases[system]
    end
    return found
end

function needed(deployment)
    import("core.base.semver")
    local shared = process_wide()
    local symbols, sharing = {}, {}
    for symbol, release in pairs(provided("iOS")) do
        if semver.compare(deployment, release) < 0 or OVERLAID[symbol] or FALLBACK[symbol] then
            table.insert(shared[symbol] and sharing or symbols, symbol)
        end
    end
    for _, symbol in ipairs(table.copy(symbols)) do
        for _, dependency in ipairs(REQUIRED[symbol] or {}) do
            if not table.contains(symbols, dependency) then
                table.insert(symbols, dependency)
            end
        end
    end
    byteorder.sort(symbols)
    byteorder.sort(sharing)
    return symbols, sharing
end

function force_includes(package, symbols)
    local folders = {}
    if package.fetch then
        table.insert(folders, path.join(package:installdir(), "include"))
    else
        table.join2(folders, table.wrap(package:get("sysincludedirs")), table.wrap(package:get("includedirs")))
    end
    local flags = {}
    for _, symbol in ipairs(table.wrap(symbols)) do
        if PROCESS_WIDE[symbol] then
            raise("%s is exported once for the process by the libc++abi of revenant@libcxx, so no image renames it", symbol)
        end
        if not ARRIVED[symbol] and not CHANGED[symbol] then
            raise("apple-compat provides nothing named %s; it knows %s", symbol, table.concat(table.orderkeys(table.join(ARRIVED, CHANGED)), ", "))
        end
        for _, folder in ipairs(folders) do
            local header = path.join(folder, "revenant", symbol .. ".h")
            if os.isfile(header) then
                table.insert(flags, "-include" .. header)
                break
            end
        end
    end
    return flags
end
