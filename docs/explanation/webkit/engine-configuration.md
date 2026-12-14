# Engine configuration

The CMake settings of the engine are in `frameworks/WebKit/src/modules/engine.lua`. This page lists
the settings that differ from upstream's defaults, and what each one is for.

## How the build is driven

- **The SDK is named explicitly.** `CMAKE_OSX_SYSROOT` is set to the iOS SDK of the `iphoneos-sdk`
  package. The build checks that `CMakeCache.txt` carries it.
- **Precompiled headers are on** (`CMAKE_DISABLE_PRECOMPILE_HEADERS` is `OFF`).
- **The build uses Ninja** with a fresh build directory on each configure (`--fresh`).
- **The C++ headers come from the `libcxx` package.** Compile flags include `-nostdinc++` and
  `-isystem .../include/c++/v1`.
- **The compile flags** include `-flto=thin` and `-mllvm -hot-cold-split=false`.
- **The linker is `ld64`** from the cctools port. The `-B` flag is carried into the build.
- **The prefix header** is `ios6_class_names.h` for the `system` variant and `ios6_class_prefix.h`
  for the `prefixed` variant. Both come from `frameworks/WebKit/src/compat/stubs/`.
- **Optional frameworks are set to `NOTFOUND`.** `BROWSERENGINECORE_LIBRARY` and
  `BROWSERENGINEKIT_LIBRARY` are set to `*-NOTFOUND`, so `find_library` does not pick up a framework
  of the same name.

## Variants

| Setting | `system` (default) | `prefixed` |
| --- | --- | --- |
| class prefix header | `ios6_class_names.h` | `ios6_class_prefix.h` |
| `ENABLE_MEDIA_STREAM` | ON | OFF |
| `ENABLE_NOTIFICATIONS` | ON | OFF |
| `ENABLE_WEBGL` | ON | OFF |

The `system` variant replaces the phone's frameworks under Mobile Safari, so it uses the real class
names. The `prefixed` variant is loaded beside the system engine in one process. See
[architecture.md](architecture.md#class-prefix-for-builds-that-share-a-process-with-the-system-engine).

## iOS 6 settings

| Setting | Value |
| --- | --- |
| `WEBKIT_IOS6` | ON |
| `WEBKIT_IOS6_SIZE_OPTIMIZED` | ON |
| `WEBKIT_NO_AVAILABILITY_OVERLAY` | ON |
| `USE_WEBP`, `USE_WOFF2` | ON |
| `ENABLE_WEBKIT_LEGACY` | ON |
| `ENABLE_WEBKIT` | OFF |
| `USE_SYSTEM_MALLOC` | ON |
| `ENABLE_FTL_JIT` | OFF |
| `ENABLE_JIT`, `ENABLE_DFG_JIT` | ON |
| `ENABLE_C_LOOP` | OFF |

The JIT settings are explained in [armv7-jit.md](armv7-jit.md).

## Features

| Setting | Value |
| --- | --- |
| `ENABLE_TOUCH_EVENTS` | ON |
| `ENABLE_IOS_TOUCH_EVENTS` | OFF |
| `ENABLE_WEBKIT_OVERFLOW_SCROLLING_CSS_PROPERTY` | ON |
| `ENABLE_FULLSCREEN_API` | ON |
| `ENABLE_NOTIFICATIONS` | ON |
| `ENABLE_WEBGL` | ON |
| `ENABLE_MEDIA_STREAM` | ON |
| `ENABLE_WEBGPU`, `ENABLE_WEBDRIVER`, `ENABLE_REMOTE_INSPECTOR`, `ENABLE_TOOLS`, `ENABLE_MINIBROWSER`, `ENABLE_WRITING_TOOLS` | OFF |
| `ENABLE_WEB_RTC`, `ENABLE_MEDIA_SOURCE`, `ENABLE_ENCRYPTED_MEDIA`, `ENABLE_APPLE_PAY` | OFF |

`ENABLE_WEBGL` and `ENABLE_MEDIA_STREAM` are described in [WebGL](webgl.md) and
[features](../../reference/webkit/features.md).

## Libraries

- **libxml2 and libxslt** come from their packages. `LibXml2_DIR` and `LibXslt_DIR` point at the
  package configs, and `find_package(LibXml2 CONFIG REQUIRED)` and `find_package(LibXslt CONFIG REQUIRED)`
  are added to the project.
- **The project include file** (`project-include.cmake`) is written by `engine.lua` into the `packages` folder of
  the build tree. It holds the `find_package` lines above, the `IOS6_DEFINES` below, and the include path for `stubs`
  with the variant's prefix header.
- **ICU** is built with `U_STATIC_IMPLEMENTATION` and `U_DISABLE_RENAMING=1`.

## Defines

`IOS6_DEFINES` in `engine.lua` sets `WEBKIT_IOS6=1`, `ENABLE_UNFAIR_LOCK=0`, `ENABLE_OPUS=0`,
`WEBKIT_IOS6_NO_READLINE`, `U_STATIC_IMPLEMENTATION` and `U_DISABLE_RENAMING=1`.
