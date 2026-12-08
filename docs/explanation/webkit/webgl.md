# WebGL on an OpenGL ES 2.0 GPU

`canvas.getContext("webgl")` returns a WebGL 1.0 context on the device. Shaders compile,
and the GPU draws. WebGL 2.0 is not available: it needs OpenGL ES 3.0, and the GPU is an
OpenGL ES 2.0 part (PowerVR SGX543).

The device checks are the `webgl-*` entries of `frameworks/WebKit/tests/device/web-platform.html`,
run on the device by `frameworks/WebKit/tests/device/run.lua`.

## Why it takes a backend

`ENABLE_WEBGL` needs a GL backend. The only GL backend in the tree, `GraphicsContextGLCocoa`,
goes through ANGLE's Metal renderer, and Metal needs an A7. ANGLE has no backend for a device
whose only GL API is EAGL. The port adds one.

The WebCore side of WebGL is platform independent, including all of the WebGL validation in
`GraphicsContextGLANGLE.cpp`.

## The backend

The backend is in `libANGLE/renderer/gl/eagl/` of the ANGLE tree that the port carries
(patch 0019 of the series), modelled on `cgl/`:

- `DisplayEAGL` creates an `EAGLContext` for ES 2.0, makes it current, and opens
  `OpenGLES.framework` with `dlopen`, because EAGL has no `getProcAddress`.
- `PbufferSurfaceEAGL` is the renderbuffer and framebuffer surface, with no platform code.
- `IOSurfaceSurfaceEAGL` is the surface that a canvas presents through. It implements
  `EGL_ANGLE_iosurface_client_buffer` with `CVOpenGLESTextureCache`: the surface makes a
  texture from the IOSurface, `attachToFramebuffer` gives it to the framebuffer, and
  `EGL_BindTexImage` gives it to the texture object that the caller named. `SurfaceGL::getBindTexImageTextureID`
  returns the name that the texture holds, so the texture is not deleted as its own.
- `DeviceEAGL` has no device object to name.
- `Display.cpp` selects the backend in the three places that decide a display.

The build needs these, all in the port's patches:

- `OpenGL::GLES` is defined for iOS, where GLES is a framework and not a pkg-config package.
- The Metal renderer is not built. ANGLE's build does not require the iOS 17 SDK for a GLES build.
- `common/system_utils_ios.cpp` defines `GetSharedLibraryExtension`.

### IOSurface on the port

`HAVE(IOSURFACE)` is on, with these differences from upstream:

- The IOKit types that WTF needs are declared locally, because the iOS SDK has no public IOKit headers.
- `IOSurfaceAccelerator` is not linked, because it is an iOS 8 framework.
- `kIOSurfaceName` and `CGIOSurfaceContextCreateImageReference` are supplied by
  `frameworks/WebKit/src/compat/ios6_coregraphics.c` and `ios6_missing_constants.c`. The second
  calls the copying form of the function that this release has.
- Ownership identity is off, because it depends on a task identity token this release lacks.

Canvas image buffers keep the bitmap backend on this port. A CoreGraphics context over an
IOSurface does not support the four non-separable blend modes. WebGL makes its own IOSurfaces
and does not use the canvas path.

### WebCore side

`GraphicsContextGLCocoa` asks for the GLES platform rather than Metal. It does not set the
power preference, because the device has one GPU, and a display attribute that the backend
does not advertise is rejected. The Metal shared-event completion signal is replaced by
`glFinish`, so the frame is waited for rather than signalled.

## Presenting a canvas

A canvas gets to the screen through three rules:

- **Order of the schedulers.** `-[WebView _flushCompositingChanges]` prepares the page's
  canvases before it hands the layers over, through a `Page` entry point that the rendering
  update also uses. Otherwise the layer is displayed before the canvas has a surface, and a
  page that draws once never shows its frame.
- **Layer contents.** The layer's contents are a `CGImage` over the IOSurface, made by
  `IOSurface::createNativeImage`. The IOSurface itself is not used as the contents, because
  this release's CoreAnimation does not draw it.
- **Releasing the texture.** `releaseTexImage` releases the surface's texture and flushes
  `CVOpenGLESTextureCache`. A cache that is never flushed keeps every IOSurface it has wrapped
  referenced, so `IOSurfaceIsInUse` stays true for a drawing buffer that WebKit then tries to
  reuse.

`frameworks/WebKit/tests/device/gl-present.lua` clears a canvas to red, takes a screenshot,
and measures the share of the page area that is red.

## Conformance

`frameworks/WebKit/tests/device/conformance.lua` runs named tests of the Khronos WebGL
conformance suite on the device. The suite is not vendored. It is cloned separately and is
served from the build host.

Two conformance areas are not passing, and both are caused by the driver:

- **NPOT cube maps do not sample.** NPOT 2D textures are conformant. The driver samples
  black or a wrong colour from a non-power-of-two cube map, and it reports no extension for
  it. Passing these tests would need ANGLE to rescale NPOT cube maps to a power of two, which
  the GL backend does not do.
- **Face culling is unreliable when the colour attachment is an IOSurface texture.** The
  culling result changes between draws, although the GL state is correct, and the same draws
  are correct on a renderbuffer and on a plain texture. `glFlush`, `glFinish`, rebinding the
  framebuffer and a redundant `glEnable(GL_CULL_FACE)` do not change the result. A
  `GL_BGRA_EXT` texture makes the framebuffer incomplete, and CoreVideo does not create a texture
  for the other formats. The only working form is the one the port uses.

## Performance

`frameworks/WebKit/tests/device/gl-frame-rate.lua` prints the frame rate of a spinning
triangle. The cost is per frame (preparing the canvas, the `CGImage` over the surface, and the
drawing buffer's bookkeeping), not per pixel.
