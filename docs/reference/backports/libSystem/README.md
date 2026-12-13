# libSystem Backports

The iOS 6.1.3 dyld cache does not export `clock_getres`, `futimens`, `readlinkat`, `symlinkat`, `utimensat` or `_availability_version_check`. `SystemBackports` supplies the missing names for code linked against a newer SDK.

`clock_getres` forwards to the shared `apple-compat` implementation so the toolchain and Backports use one implementation.

`memset_s`, the dispatch classes `OS_dispatch_queue` and `OS_dispatch_source`, and `_dispatch_data_destructor_munmap` with its `dispatch_data_create` wrapper each have their own page: [memset_s](memset_s.md), [the dispatch classes](OS_dispatch_classes.md) and [the munmap destructor](dispatch_data_destructor_munmap.md). `os_unfair_lock_lock`, `os_unfair_lock_unlock` and `clock_gettime_nsec_np` follow the same pattern, over the shared `apple-compat` sources: [os_unfair_lock](os_unfair_lock.md) and [clock_gettime_nsec_np](clock_gettime_nsec_np.md).

The vibration of the phone is here too, because the UIKit feedback generators and the CoreHaptics backport both need it. `RevenantVibratorIsAvailable` asks CoreMedia whether the phone has a vibrator, `RevenantVibratorPlay` asks AudioToolbox for a vibration with a pattern of on and off lengths in milliseconds, `RevenantVibratorPulse` plays the fixed vibration sound and `RevenantVibratorStop` stops a running vibration. The device capabilities are in [the CoreHaptics reference](../CoreHaptics/README.md).

The `*at` file operations accept `AT_FDCWD` and directory descriptors. Absolute paths ignore `dirfd`. Relative paths with a directory descriptor validate the descriptor with `fstat`, reject non-directories with `ENOTDIR`, and resolve the directory path with `F_GETPATH` before invoking the iOS 6 path-based operation. The path is fixed at resolution time, so it is not atomic with a concurrent directory rename between `F_GETPATH` and the operation. The checks run in this order, as the host system calls do: a null path is `EFAULT` first, a null `symlinkat` target is `EFAULT` before the path, a bad descriptor is `EBADF`, a non-directory descriptor with a relative path is `ENOTDIR`, and an empty relative path with a usable descriptor is `ENOENT`.

`readlinkat` delegates to `readlink`, preserving its byte count and non-terminating output behavior. `symlinkat` delegates to `symlink`, so an empty target creates a symlink the way the system call does.

`futimens` and `utimensat` translate `UTIME_NOW` and `UTIME_OMIT` into `setattrlist` and `fsetattrlist` requests: `UTIME_NOW` becomes one `gettimeofday` reading shared by both timestamps, `UTIME_OMIT` drops the attribute from the request, and an explicit timestamp is passed through with its nanoseconds. The attribute buffer carries `ATTR_CMN_MODTIME` before `ATTR_CMN_ACCTIME`, the ascending bit order `setattrlist` reads. When both timestamps are omitted, the call returns success once the file exists, without a permission check, as POSIX requires. `AT_SYMLINK_NOFOLLOW` on a symlink uses an `O_SYMLINK` descriptor and `fsetattrlist`; other paths go through `setattrlist`.

The host system calls accept an out-of-range `tv_nsec` and ignore unknown `utimensat` flags. This compatibility implementation enforces the POSIX `0..999999999` range and rejects flags other than `AT_SYMLINK_NOFOLLOW` with `EINVAL`. It validates the path first, so a real path error is still reported before the argument check. The host test checks those cases against the required error, not against the host's result.

`_availability_version_check` answers the query compiler-rt uses for `@available` and `#available`. It reads `ProductVersion` from `/System/Library/CoreServices/SystemVersion.plist` once per process, encodes `major.minor.patch` as `((major & 0xffff) << 16) | ((minor & 0xff) << 8) | (patch & 0xff)`, and walks the request in order: an entry for another platform is skipped, the first entry for the running platform decides whether the release is at least the requested version, and a request that names no entry for the running platform is answered `true`. The platform numbers are macOS 1, iOS 2, tvOS 3, watchOS 4 and visionOS 11.

## Checks

`frameworks/Backports/tests/libsystem_at_test.lua` compares host behavior with macOS system calls: explicit timestamps are compared with native `futimens` and `utimensat` results including nanoseconds, both-now timestamps are checked inside a time window, the error precedence is compared call by call, and `_availability_version_check` is compared with the system function across version boundaries and mixed platform lists.
