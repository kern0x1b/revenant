# Metal and OpenGL ES across the background on iOS 6

On iOS 6.1.3 an app whose OpenGL ES context exists when it goes to the background is killed by `backboardd` with `0xdead10cc`
("suspended with locked system files"). The Backports Metal layer is an OpenGL ES 2.0 layer, so it follows the same rule.

## Where the lock is held

The lock is held while an `EAGLContext` exists, not while it is current. Shaders and draws are not needed for the lock.

- A context that is destroyed before the suspension does not hold the lock.
- A context that is destroyed in the background and recreated, with a program and a draw, in the foreground, survives the next background.
  The context is recreated in the same process, so `WillEnterForeground` still fires and the pid stays the same.

## What the Backports layer does

`DidEnterBackground` (`RevenantMetalDevice revenantSuspend`):

1. Synchronise the surface-backed textures into their IOSurfaces (`RevenantMetalSynchroniseSurfaceTextures`).
2. `glFinish`, so every command issued before the background has completed.
3. Evict every resident object: each texture saves what it can (below) and deletes its GL names; each pipeline and the
   layer's framebuffers drop their GL names. Then `RevenantMetalDropPrograms` deletes the shared program cache.
4. Flush and release the CoreVideo texture cache.
5. Release the `EAGLContext`.

`WillEnterForeground` (`RevenantMetalDevice revenantResume`):

1. Create a new `EAGLContext` and increment the device generation. A drawable or command buffer from the earlier
   generation is stale.
2. Make the new context current and restore every resident object: textures are allocated again and filled, pipelines
   are linked again, and layers rebuild their framebuffers on the next drawable request.

What each texture keeps across the background (`RevenantMetalResidencyPlanFor`, `frameworks/Backports/src/Metal/RevenantMetalResidency.h`):

| Texture | Kept | How |
| --- | --- | --- |
| Plain colour, 8 bits per channel | yes | read back with `glReadPixels` into a CPU snapshot, written back on resume |
| IOSurface-backed | yes | the IOSurface holds the content, uploaded again on resume |
| CoreVideo-backed | yes | recreated from the image buffer through a new texture cache |
| Depth, stencil, float, half float | no | recreated empty; the first eviction logs this once, because OpenGL ES 2.0 cannot read them back |

Drawables and command buffers are not restored. A drawable made before the background is refused at `present` and logs once.
The frame after the return draws into a new drawable. The screen content is the last frame the system kept, until the app draws again.

## Limits

- Encoders open across the background are not covered; their commands are refused while suspended.
- The snapshot is held in memory between the background and the return. Its size is the sum of the 8-bit colour textures.
- No test on a device covers the cost of the suspension and the restore.
