function main(out, ...)
    local scripts = path.join(os.scriptdir(), "..", "..", "tools")
    local corpus = import("corpus", {rootdir = scripts, anonymous = true})
    local opt = corpus.options(...)
    local translate = import("translate", {rootdir = scripts, anonymous = true})
    local e
    e, out = corpus.setup("hostbridges", out)
    local here = os.scriptdir()
    local function o(file)
        return path.join(out, file)
    end
    local expected = path.join(here, "..", "data", "hostbridges", "expected.txt")
    local source = path.join(here, "main.m")
    local libraries = {"-framework", "Foundation", "-framework", "CoreGraphics"}

    os.execv("xcrun", table.join({"clang", "-arch", "arm64", "-O2", "-w", source}, libraries, {"-o", o("HostBridges-mac")}))
    os.execv(o("HostBridges-mac"), {}, {stdout = o("run-mac.txt")})
    corpus.same(expected, o("run-mac.txt"), "the Objective-C runtime and libc on this Mac print something else than expected.txt")

    corpus.ios(e, table.join({"-fuse-ld=" .. e.ld, "-O2", "-w", "-D_FORTIFY_SOURCE=0", source}, libraries, {"-o", o("HostBridges-arm64")}))
    translate.translate(o("HostBridges-arm64"), path.join(here, "includes.h"), o("xl"))
    local imports = os.iorunv("nm", {"-u", o("HostBridges-arm64")})
    for _, name in ipairs({"getaddrinfo", "freeaddrinfo", "vsscanf", "sscanf", "class_copyMethodList", "class_getMethodImplementation",
                           "method_getImplementation", "method_setImplementation", "class_addMethod", "class_replaceMethod",
                           "imp_implementationWithBlock", "imp_getBlock", "imp_removeBlock", "CGColorCreate", "CGColorGetComponents",
                           "CGImageCreateWithMaskingColors", "_NSGetArgv", "_NSGetArgc", "_progname", "getifaddrs", "freeifaddrs", "getservbyname",
                           "localeconv_l", "class_copyIvarList", "malloc_default_zone", "malloc_zone_from_ptr", "malloc_zone_malloc",
                           "malloc_zone_free", "catopen", "swprintf", "NSDataDeallocatorFree", "NSDataDeallocatorUnmap", "NSDataDeallocatorVM",
                           "_dispatch_source_type_vm", "dispatch_sync", "dispatch_async", "copyfile_state_alloc", "copyfile_state_free", "fcopyfile",
                           "dispatch_once_f", "dispatch_sync_f", "dispatch_async_f", "objc_getAssociatedObject", "objc_setAssociatedObject",
                           "dispatch_queue_set_specific", "dispatch_queue_get_specific", "dispatch_get_specific",
                           "dispatch_barrier_sync_f", "dispatch_barrier_async_f", "dispatch_after_f", "dispatch_apply_f",
                           "dispatch_group_async_f", "dispatch_group_notify_f", "dispatch_set_context", "dispatch_get_context",
                           "pthread_setspecific", "pthread_getspecific", "pthread_create", "pthread_join", "pthread_exit",
                           "qsort_r", "CFDictionarySetValue", "CFDictionaryGetValue", "CFDictionaryContainsKey",
                           "CFDictionaryContainsValue", "CFDictionaryGetValueIfPresent", "CFDictionaryApplyFunction",
                           "CFDictionaryCreate", "CFSetAddValue", "CFSetContainsValue", "CFSetGetValue", "CFArrayAppendValue",
                           "CFArrayGetValueAtIndex", "CFArrayGetFirstIndexOfValue", "CFArrayContainsValue", "CFArrayCreate",
                           "NSMapInsert", "NSMapGet", "NSHashInsert", "NSHashGet", "CFRunLoopTimerCreate",
                           "CFRunLoopTimerGetContext", "sysctl", "sysctlbyname"}) do
        if not imports:find("_" .. name .. "\n", 1, true) then
            corpus.fail("the program does not import %s, so the check proves nothing about it", name)
        end
    end
    if opt.host_only then
        print("ok (host part)")
        return
    end

    local device = corpus.device()
    local remote = device.scratch .. "/HostBridges"
    device.copy(o("xl/HostBridges"), remote)
    io.writefile(o("run.txt"), device.run(string.format("cd %s && chmod +x %s && %s", device.scratch, remote, remote)))
    local unmapped = device.run(string.format("cd %s && %s sysctl-unmapped 2>&1", device.scratch, remote))
    io.writefile(o("sysctl-unmapped.txt"), unmapped)
    local log = device.scratch .. "/word-overflow.txt"
    local overflow = device.run(string.format(
        "cd %s && (%s word-overflow > %s 2>&1 & pid=$!; i=0; while kill -0 $pid 2>/dev/null && [ $i -lt 120 ]; do sleep 1; i=$((i+1)); done; " ..
        "if kill -0 $pid 2>/dev/null; then kill -9 $pid; echo watchdog=killed; fi; wait $pid; echo status=$?); cat %s; " ..
        "rm -f %s %s", device.scratch, remote, log, log, log, remote))
    io.writefile(o("overflow.txt"), overflow)
    corpus.same(expected, o("run.txt"), "the translated program prints something else than the Mac does")
    if not unmapped:find("sysctl net.inet.tcp.pcblist exists on this system but the bridge has no arm64 layout", 1, true) or
       not unmapped:find("sysctlbyname net.inet.tcp.pcblist status -1 errno 45", 1, true) then
        corpus.fail("a sysctl of a structure the bridge has no arm64 layout for is not refused with a message that names it and ENOTSUP:\n%s", unmapped)
    end
    if not overflow:find("holds 262144 distinct words and is full", 1, true) or overflow:find("did not overflow", 1, true) or
       overflow:find("status=0", 1, true) or overflow:find("watchdog=killed", 1, true) then
        corpus.fail("the program that hands the guest's table of opaque words 300000 distinct words does not stop with the message that the table is full:\n%s", overflow)
    end
    print("ok")
end
