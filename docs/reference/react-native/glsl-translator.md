# GLSL ES 3.00 to GLSL ES 1.00 translator

The translator turns the GLSL ES 3.00 shaders that expo-gl uses into GLSL ES 1.00, because the iPhone 4S driver accepts
GLSL ES 1.00 only. The chain is glslang (front end, GLSL ES 3.00 to SPIR-V), then SPIRV-Cross (back end, SPIR-V to
GLSL ES 1.00). The translator runs in process inside the `OpenGLESBackports` library, and the same steps are available
as a command line. The ES 3.00 context is described in [OpenGL ES 3 on iOS 6](../backports/opengles-es3.md).

## Versions

| Part | Pin | Source checked |
| --- | --- | --- |
| three.js (the corpus) | 0.187.0 | npm tarball `ff540832ded0cfe919764d24a3d88f3e2a05f23303f876423e4f893841e90728`. expo-three 8.0.0 lists three as a peer, so no version is pinned by it |
| glslang (front end) | `b5782e52`, 1.4.335+0 (glslang 16.1.0 by its own numbering) | the fork `revenant-ios/glslang` at `ae8d9d088d59910acd532757b53f9e98c7b28a3e`, four commits on `b5782e52`; the emulator's pin |
| SPIRV-Cross (back end) | `2de1265f`, 1.3.268+0 | `3dcd276a804ad4f32543ddd45a88f28ccdaab59c05b51b6a2965f7390ef2d673` |

The packages are `packages/g/glslang` (the fork's four commits, listed below) and `packages/s/spirv-cross` (the upstream archive at `2de1265f`).

## The corpus

three.js does not write its shaders as one text: `WebGLRenderer` adds a prefix (`#version 300 es`, the `attribute` and
`varying` macros, the fragment output) and expands `#include` chunks. The corpus is what three hands to `gl.shaderSource`.

The captured text is not in the tree: the corpus and its expected ES 1.00 outputs were removed with the tests that read them
(commit `7919b0a24`). The capture ran three's `WebGLRenderer` against a recording WebGL2 stub. The stub
returns the ES 3.00 version strings and compile and link success, and its other answers are zero, so the captured source
depends on the parameters the scene sets. The scene has three programs:

- `meshbasic`: `MeshBasicMaterial`;
- `meshstandard`: `MeshStandardMaterial` with one directional light;
- `instanced-shadermaterial`: a `ShaderMaterial` on an `InstancedMesh` with two instances.

## Pipeline

`xmake l -P . frameworks/ReactNative/tools/glsl_translator.lua <spirv-cross> <glslang> <outdir> <corpus>` runs each stage of the
corpus folder through:

1. a rename of the user function `average(` to `revenant_average(`, because glslang rejects the name as a redeclaration;
2. glslang's ES 3.00 validation (`glslangValidator -S <stage>`);
3. a copy with `#version 310 es`, because glslang's SPIR-V path accepts ES only from 3.10;
4. `glslangValidator -G --aml`, the OpenGL SPIR-V output with automatic uniform locations;
5. `spirv-cross --es --version 100`;
6. glslang's ES validation of the ES 1.00 output.

Non-opaque uniforms outside a block need explicit locations, which `--aml` assigns. The shaders are refused in Vulkan
semantics, so the OpenGL mode (`-G`) is the one used. A source over 1 MiB is rejected (`MAX_SOURCE_BYTES`).

| Program (stage) | ES 3.00 validates | SPIR-V | ES 1.00 bytes | ES 1.00 validates |
| --- | --- | --- | --- | --- |
| meshbasic (vertex) | yes | yes | 472 | yes |
| meshbasic (fragment) | yes | yes | 1464 | yes |
| meshstandard (vertex) | yes | yes | 736 | yes |
| meshstandard (fragment) | yes | yes | 11740 | yes |
| instanced-shadermaterial (vertex) | yes | yes | 457 | yes |
| instanced-shadermaterial (fragment) | yes | yes | 269 | yes |

## Packages and the xmake build

- `glslang` builds with `DISABLE_THREAD_SUPPORT`, without HLSL, the SPIRV-Tools optimizer, tests and the standalone binaries.
  It installs `libglslang`, `libMachineIndependent`, `libGenericCodeGen`, `libOSDependent` and
  `libglslang-default-resource-limits`, with SPIR-V in `libglslang`. CMake writes `glslang/build_info.h`.
- `spirv-cross` installs `libspirv-cross-core` and `libspirv-cross-glsl`; its CLI and the other back ends are off.
- Both packages build for armv7 with the iPhoneOS 26.2 SDK and a 6.0 deployment target, through the `iphoneos` CMake helper
  (`toolchain/modules/revenant/apple/cmake.lua`).
- `OpenGLESBackports` (`frameworks/Backports/tools/library_list.lua`) takes the archives `glslang` and `spirv-cross`, which
  `frameworks/Backports/tools/subset.lua` maps to the packages, and the system `gcc_s.1`, which supplies the SjLj unwinder the
  glslang objects use.

```
REVENANT_CACHE=<private cache> xmake f -P . -p iphoneos -a armv7 --component=Backports -y
REVENANT_CACHE=<private cache> xmake build -P . OpenGLESBackports
```

The private cache must lie outside the checkout (see [Open](#open)).

The sources of the translator are in `frameworks/Backports/src/OpenGLES/`: `RevenantGLSLTranslator.cpp` (the translator, with
its C ABI in `RevenantGLSLTranslator.h`) and `RevenantShaderSource.c` (the shader intercept). Its two entry points,
`revenant_glsl_translate_es300` and `revenant_glsl_translation_free`, are hidden (`visibility("hidden")`).

The fork's commits on the upstream base, in order:

| Commit | Change |
| --- | --- |
| `20cfd24925` | `InfoSink` prints the shader name as given, without `std::filesystem::absolute`, which the SDK marks iOS 13. Error locations are not made absolute. |
| `090c094208` | With `DISABLE_THREAD_SUPPORT`, the default pool allocator is static storage instead of a stack local, so the pointer outlives the call. |
| `59640cedcc` | An allocation request whose size would wrap returns nullptr, the allocator's own failure value. |
| `ae8d9d088d` | The typed `pool_allocator<T>` refuses a count whose byte size would wrap: a count over `max_size()` calls `std::abort()`. |

## The shader intercept

`RevenantShaderSource.c` exports five GL entry points with default visibility (`REVENANT_GL_EXPORT`):
`glShaderSource`, `glCompileShader`, `glGetShaderiv`, `glGetShaderInfoLog` and `glDeleteShader`. The system functions
are found with `dlopen` and `dlsym` on the OpenGLES image, never `RTLD_DEFAULT`, following
[backports loading](../../explanation/backports-loading.md).

- `glShaderSource` joins the pieces (honouring `length`, with `-1` meaning NUL-terminated). Only a source whose first
  line is `#version 300 es` (followed by end of text, a newline, a carriage return, a space or a tab) is translated. The
  shader's type decides the stage. A successful translation goes to the driver as the ES 1.00 text. A failed one is
  recorded with its log, and the original text goes to the driver unchanged, so the driver's own error is still
  available.
- `glCompileShader` does not compile a recorded failure. `glGetShaderiv` reports `GL_COMPILE_STATUS` as `GL_FALSE` and
  the log length for it, and `glGetShaderInfoLog` returns the translator's log, truncated to the buffer, with the
  terminator. Any other shader goes to the driver unchanged.
- A new `glShaderSource` or a `glDeleteShader` on a shader forgets its earlier failure.

## Tests

No host test runs the translator now. Its fake-driver check and its corpus check were removed in commit `7919b0a24` (part of #286) with the other tests that
checked invented inputs or were never run.

## Device

On a jailbroken iOS 6.1.3 device (armv7), a probe that creates an `EAGLContext` (`kEAGLRenderingAPIOpenGLES2`) and calls
`glShaderSource` and `glCompileShader` on each file compiled the six expected ES 1.00 outputs (`expected/*.es100`, removed from the tree with the corpus), with `GL_COMPILE_STATUS`
`TRUE`, `glError` 0 and an empty log. The six raw ES 3.00 corpus sources failed with `version '300' is not supported`. The
probe calls the driver directly, so the intercept's translation of the corpus is tested on the host only.

## Open

- The intercept has not run on the device. The ES 1.00 outputs are not yet proven through it on a jailbroken iOS 6 device.
- The rendered result is not checked: the stub renders nothing.
- The thread-free configuration has not run on the device, and the 74 C library imports of the archives are not yet checked
  against the iOS 6.1.3 dyld shared cache.
- Skia is not in the corpus; its run-time MSL gap is in [Metal on iOS 6](../../explanation/backports/metal-on-ios6.md).
- The packages build from a cache outside the checkout.
