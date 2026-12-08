# air2es kernel lowering

air2es lowers a Metal compute kernel from AIR to one GLSL ES 1.00 fragment shader. The Metal port runs that shader as one
render pass. A kernel that air2es refuses runs through the `air2cpu` table instead. The shaders that air2es refuses, and
the refusal reasons, are listed in [Open Backports members](../backports-open-members.md#air2es-refusals-in-the-telegram-corpus).
Routes are described in [Metal on iOS 6](metal-on-ios6.md).

The code is in `frameworks/Backports/src/air2es/translate.cpp`, and the kernel route in the port is in
`frameworks/Backports/src/Metal/MTLComputePipeline8.m` and `MTLComputeCommandEncoder8.m`.

## Translated

- A kernel becomes one ES 1.00 fragment shader.
- `gid` is `ivec2(floor(gl_FragCoord.xy))`. Row `r` of a GL texture is memory row `r`, so no flip is applied.
- The write texture (`air.write_texture_2d.v4f32` or `.v4f16`) is the output. The write must be at level 0, and its
  coordinate must be the thread position. Its value becomes `gl_FragColor`, and `revenant_written` is set.
- A thread whose path never writes runs `discard`, which leaves the texel as it was.
- Locals: an `alloca` of a scalar, vector, array of held types, or struct of held types becomes a GLSL local. Stores and
  loads are emitted in program order. A helper that takes a reference is inlined.
- Unsigned 32-bit compares use the sign-aware form `((a < 0) != (b < 0)) ? (a >= 0) : (a < b)`.
- `air.sample_texture_cube.v4f32` becomes `textureCube` on a `samplerCube` uniform, and the cube gets a texture entry with
  `"cube": true`. The sampler must be an argument; a constexpr sampler is refused.
- `air.fast_rsqrt.f32` becomes `inversesqrt`. Pointer bitcasts of arguments and locals are followed.
- The reflection carries `outputTexture`: the name and index of the write texture.
- Bounded integers: division, remainder, shift left and logical shift right are lowered when the operands have a bound
  below 2^16 (for division) or 2^22 (for results). A bound is a constant, a vertex or instance id (instance ids have no
  bound), a buffer member, or a float converted to unsigned.
- Clamp-to-zero linear samples are emulated: four nearest fetches per sample, each masked to zero outside the texture. The
  texel count comes from the `<texture>_size` uniform that the host sets. A clamp-to-edge or repeat axis is handled in the
  shader, so the host binds nearest and clamp-to-edge for those textures.
- Half values are declared `mediump float` at each declaration site. A fragment shader already defaults to mediump.
- Samples and size queries are declared `highp`, and so is the `revenant_flip` uniform.
- Integer varyings are not in ES 1.00. A scalar integer fragment input or vertex output travels as a float, and the
  fragment rounds it back with `int(floor(x + 0.5))`.

## Refused by name

Refused by name, with the reason in the translator's message:

- a kernel with no write, two output textures, a write at another coordinate, or a write at a level other than 0;
- a threadgroup argument (`air.threadgroup` tag) and a threadgroup barrier (`air.wg.barrier`);
- an atomic (`air.atomic`);
- an alloca of an array of an unheld type, or of a struct member that is not held;
- a load from an address the emitter does not read, and an integer divide or shift with no known bound;
- a clamp-to-zero sample with a cube texture, or a linear clamp-to-zero sample whose minification and magnification
  filters differ;
- a sample with a minimum level of detail clamp other than the constant 0.0, or an access other than sample.

## Dispatch in the port

- `MTLComputePipeline8.m` takes a translated fragment shader as the fragment stage of a render pipeline, with a
  full-viewport quad as the vertex stage.
- `MTLComputeCommandEncoder8.m` draws the grid into `outputTexture`. The grid is the viewport and the scissor. Buffers,
  textures and samplers bind to the fragment slots that the reflection names. The encoder has `setTexture:atIndex:` and
  `setSamplerState:atIndex:`.
- The grid is the dispatch size. A grid that does not divide evenly is run exactly. The `air2cpu` path truncates it.
- The encoder refuses at dispatch: a threadgroup block, a grid of depth other than 1, and an output texture that is not
  bound. A cube texture is refused when the pipeline is made.
- Each pipeline that runs through the `air2cpu` route logs once with `Metal: <kernel> runs on the air2cpu CPU route`.
  That route is known debt. It is retired only when air2es lowers the kernels it serves.

## Verification

- `./xmakew l -P frameworks/Backports frameworks/Backports/tests/air2es_test.lua` runs the translator's checker
  cases and the sampler checks. `frameworks/Backports/tools/air2es_check.lua` runs `glslangValidator` in ES 1.00 mode over
  translated folders.
- The Telegram corpus is run by `frameworks/Backports/tools/metal_corpus.lua`. Its results are in
  [Open Backports members](../backports-open-members.md#air2es-refusals-in-the-telegram-corpus).
- Accuracy against Metal is checked on macOS with `frameworks/Backports/tools/shader_harness`. The harness draws each
  shader with Metal and with its GLSL on ANGLE; the ANGLE libraries are named by `REVENANT_ANGLE_CEF`
  (`frameworks/Backports/xmake.lua`).
- On the iPhone 4S (iPhone4,1, iOS 6.1.3), `frameworks/Backports/tests/device_probe/dispatch_main.m` loads a kernel library
  built from `frameworks/Backports/tests/device_probe/dispatch/fixtures` and dispatches the translated kernels through the GL
  route. The cube kernel is refused by name and leaves its texture as it was.
- The intrinsic maps are checked on the device with `frameworks/Backports/tests/device_probe/intrinsics`, and the instance
  and matrix path with `frameworks/Backports/tests/device_probe/instance_main.m`.
## Open items

1. Indexed buffer reads with a non-constant index need a texture. Not implemented.
2. The loader reads `outputTexture` and the kernel's bindings from the reflection. The host side of the output-size
   uniforms (`<tex>_size`) runs in the encoder, and no device test covers it.
3. Accuracy of translated kernels against Metal on a real Metal compiler, for every kernel that translates.
4. Float textures on the A5 (`OES_texture_float`), needed only for indexed float buffers.
5. Kernels that need barriers (threadgroup memory) have no fragment form. Two designs are possible: one fragment per output
   pixel that recomputes its block, or one draw per barrier interval. The choice is open.
6. A kernel that writes a device buffer (for example `particles[gid] = particle`) has no form: the translator writes only
   textures.
7. No test in the tree covers per-kernel performance on a device.
