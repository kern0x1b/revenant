# Metal on iOS 6

The Metal backport runs Metal calls on the iOS 6 GL ES 2.0 driver. This page describes which route each part of Metal
takes, the limits of each route, and the device facts that bound the design. Open members and refusals are in
[Open Backports members](../backports-open-members.md).

The device facts below are from an iPhone 4S (iPhone4,1) on iOS 6.1.3. Every other statement is from the sources of this
tree or the SDK.

## Routes

| Metal part | Route | Limit |
| --- | --- | --- |
| Render pipelines | AIR translated by air2es to GLSL ES 1.00, run through the GL driver | Shaders written in MSL text have no route (see below). |
| Compute kernels that air2es translates | One ES 2.0 fragment pass, see [air2es kernels](air2es-kernels.md) | No barriers, threadgroup memory, atomics, or buffer writes. |
| Compute kernels that air2es refuses | `air2cpu` table, run on the CPU | Known debt. Each pipeline on this route logs once. Needs a table produced from AIR. |
| `MPSImageConvolution`, `MPSImageBox`, `MPSImageLaplacian` | One GL fragment pass for single-slice 4-channel RGBA8 images | Other formats run on the CPU route, which logs each call. |
| `MPSImageGaussianBlur` | Refused by name | Its tap count is not in the release's headers. |
| `MPSImageBilinearScale` | Implemented in `frameworks/Backports/src/MetalPerformanceShaders/MPSImageBilinearScale11.m` | Edge modes other than zero and clamp are refused by name. |
| `MPSImageHistogram` | Implemented in `frameworks/Backports/src/MetalPerformanceShaders/MPSImageHistogram13.m` | Calls the backport does not carry are refused by name. |
| `CIContext` on a Metal device | CoreImage's GL path draws into the framebuffer of the `RevenantMetalTexture` | The case without a colour space is C54 in [crutches](../../reference/backports/crutches.md). |
| `MTLBinaryArchive` | Stores pipeline descriptors in a property list | No compiled programs are stored; see [open members](../backports-open-members.md#metal). |

`MTLCreateSystemDefaultDevice` returns a device backed by an `EAGLContext` created with
`kEAGLRenderingAPIOpenGLES2` (`frameworks/Backports/src/Metal/RevenantMetalDevice.m`).

## Shader translation

- air2es reads AIR from a precompiled metallib. It reads no MSL text. Code that builds MSL at run time has no route:
  `RevenantMetalLibrary` keeps the source, and `RevenantMetalPipeline.m` passes it to `glShaderSource` unchanged.
- The Telegram 13.0.0 corpus has 89 entry points. 66 translate and 23 are refused by name. The refusals and their reasons
  are in [open members](../backports-open-members.md#air2es-refusals-in-the-telegram-corpus).
- A refusal is named at pipeline creation. A kernel that cannot be expressed is never run on a silent fallback.
- Translated fragment shaders declare `precision mediump float;`, or `highp` for sample coordinates, size queries and the
  flip uniform (`frameworks/Backports/src/air2es/translate.cpp`).
- GLSL ES 1.00 has no bitwise operators, and `%` is reserved. A bitwise `and` is translated in two forms only: a mask of
  the form `2^k - 1` on a value with a known bound, and a constant mask that keeps bit 31, applied to an unsigned
  float-to-integer conversion. Any other bitwise `and` is refused by name. A mask that clears the sign bit is refused.

### Constexpr samplers

- `frameworks/Backports/src/air2es/samplers.inc` holds 795 sampler states. `frameworks/Backports/tools/metal_sampler_table.lua`
  generates it from the Metal compiler's output for each combination of address modes, filters, coordinate mode, compare
  function, LOD clamp and anisotropy. Pixel coordinates are generated only with equal filters and no mipmap filter.
- `frameworks/Backports/src/air2es/samplers.cpp` decodes a state. It refuses by name: a mirrored repeat address (OpenGL
  ES 2 has none), a mipmap filter (translated textures have no mipmaps), pixel coordinates, and a clamp-to-zero address
  with minification and magnification filters that differ. A clamp-to-zero linear sample is emulated in the shader.
- The iOS target declares no border colour, so `clamp_to_border` does not compile for iOS. The table has no border field.
- The reflection carries the wrap and filter of a constexpr texture. The loader applies them at each draw. A repeat wrap
  on a texture that is not power-of-two is drawn clamped, with one logged line per texture.

## Compute

- The kernel route is the one in [air2es kernels](air2es-kernels.md). A translated kernel never runs on the CPU.
- The `air2cpu` route is for kernels that air2es refuses. It needs a table `air2cpu_kernels` in the process. A library
  without one refuses the kernel with error 20.
- `MTLComputeCommandEncoder8.m` refuses, with a logged reason, a dispatch with no pipeline, a threadgroup block without a
  length, an empty grid dimension, an index past the slots of the encoder, and a translated kernel with threadgroup memory
  or a grid of depth other than 1.

## Device facts

These bound the design. Nothing in the tree uses them beyond what is listed here.

- GL: vendor "Imagination Technologies", renderer "PowerVR SGX 543", version "OpenGL ES 2.0 IMGSGX543-73.16.1",
  `GL_MAX_TEXTURE_SIZE` 4096, no GL error on the baseline.
- Not read on the device: `GL_EXTENSIONS`, `GL_NUM_SHADER_BINARY_FORMATS`, `GL_FRAGMENT_PRECISION_HIGH`, and the
  RGBA16F render and blend behaviour.
- Kernel service: `IOServiceMatching("IOAcceleratorES")` matches one service, of class `SGXDriver543`. Its GL user-client
  types 0, 1 and 2 open. Types 3 to 8 return `kIOReturnUnsupported` with no connection. Type 3 is the compute client that
  the CL path uses, so the compute queue is not available. `gldCreateQueue` returns an error and no queue.
- The GL driver's compute entry points are stubs in the 6.1.3 image: `gldCreateComputeContext` returns -1, and the other
  compute entries return 0 or nothing.
- No binary shader path: `GL_IMG_shader_binary`, `GL_IMG_program_binary` and `OES_get_program_binary` are not in the cache.
  `glGetProgramBinary` and `glProgramBinary` are stubs in the backport.
- OpenCL on the 6.1.3 image has a CPU plugin only.

Compute through the kernel service and a driver of the port's own are not in the tree. The GL route is the only GPU route.

## Not in the tree

- A custom SGX driver, a GL user-client compute route, and a third-party OpenCL plugin. No code in the tree uses the kernel
  service directly.
- Leaked vendor source. It is not opened, read or copied.
- The GPU probe sources in `frameworks/Backports/tests/gpu_probe` are built only on request: their xmake targets
  (`MetalDeviceTrace`, `MetalDeviceProbe`, `MetalQueueProbe` in `frameworks/Backports/xmake.lua`) are not default.

## Limits

- The `fmod` lowering runs its quotient at mediump, so large quotients may lose integer precision.
- No test in the tree compares the blur accumulators (`vec4` sums of many samples at mediump) with Metal's output on a device.
- No test in the tree checks the `[[position]]` flip on a device. The flip is derived from the encoder.
- Translated shaders are compiled and linked on the device. No test in the tree compares sampled values on a device beyond
  the cases named in [air2es kernels](air2es-kernels.md).
- `CVMetalTextureCache` is implemented on `CVOpenGLESTextureCache` (`frameworks/Backports/src/CoreVideo/CVMetalTexture80.m`).
  No test runs the round-video kernels end to end.
