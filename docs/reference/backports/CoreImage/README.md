# CIImage orientation by CGImagePropertyOrientation on iOS 6

`-[CIImage imageByApplyingCGOrientation:]` (Swift `oriented(_:)`) and `-[CIImage imageTransformForCGOrientation:]` (Swift
`orientationTransform(for:)`) are iOS 11 members. The iOS 6.0 CoreImage has neither.

The iOS 6.0 class inventory has `CIImage` `imageByApplyingOrientation:` and `imageTransformForOrientation:`, the EXIF-number forms
that the SDK marks iOS 8.0 (Swift `oriented(forExifOrientation:)` and `orientationTransform(forExifOrientation:)`). They are device members
that the lowering lists in `device-members.txt`, and the backport does not replace them.

`frameworks/Backports/src/Graphics/CIImageCGOrientation11.m` adds the two missing selectors and forwards each to the EXIF form with the
same number. `CGImagePropertyOrientation` and the EXIF orientation are the same numbers, 1 to 8.

- `frameworks/Backports/tests/CoreImage/orientation_test.m` (host) checks on a system that has both forms that they agree for every
  number from -1 to 9 on three extents, that an image of infinite extent keeps the identity transform in both, and that the right
  orientation swaps the sides.
- `frameworks/Backports/tests/lowering_test.lua` compiles calls of all four selectors at armv7 iOS 6.0 with
  `-Werror=unguarded-availability`.

No test on a device covers that iOS 6's EXIF forms give the transforms the host's give.

# CIColor named colours and the Metal bridge of CIContext and CIImage on iOS 6

Telegram's MediaEditor uses `CIColor.clear`, `CIColor.black`, `CIColor.white` (iOS 10), `CIContext(mtlDevice:options:)` (iOS 9) and, in its
renderer, `CIImage(mtlTexture:options:)` and `render(_:to:commandBuffer:bounds:colorSpace:)` (iOS 9). Each is implemented, not guarded.

## CIColor

`frameworks/Backports/src/Graphics/CIColor10.m` defines the class methods `blackColor`, `whiteColor`, `grayColor`, `redColor`, `greenColor`,
`blueColor`, `cyanColor`, `magentaColor`, `yellowColor` and `clearColor` (Swift `CIColor.black` and the others), the colour-space initialisers
and factories of iOS 10 (`init(red:green:blue:colorSpace:)`, `init(red:green:blue:alpha:colorSpace:)` and `CIColor(red:green:blue:colorSpace:)`
forms) and `initWithRed:green:blue:`. A colour is built from a `CGColor` in the given colour space, or in device RGB when the space is `NULL`;
each named colour is made once. Gray is 0.5 in each channel and clear is 0 in every channel including alpha.

`frameworks/Backports/tests/CoreImage/color_test.m` checks the components and alpha of every named colour and of a colour made with a colour
space, on the host.

## The Metal bridge

On iOS 6 a Metal device is `RevenantMetalDevice`, which owns an `EAGLContext` ([Metal on iOS 6](../../../explanation/backports/metal-on-ios6.md)),
and a Metal texture is a `RevenantMetalTexture` with a GL texture name. CoreImage on iOS 6 has `+[CIContext contextWithEAGLContext:options:]`,
`-[CIImage initWithTexture:size:flipped:colorSpace:]` and `-[CIContext render:toBitmap:rowBytes:bounds:format:colorSpace:]`; the backport maps the
iOS 9 Metal calls onto them.

- `frameworks/Backports/src/Graphics/CIContextMetal9.m`: `contextWithMTLDevice:` and `contextWithMTLDevice:options:` return
  `contextWithEAGLContext:options:` of the device's context, or nil for a device that is not the backport's, and keep the options on the context.
  The command-queue forms use the queue's device. `render:toMTLTexture:commandBuffer:bounds:colorSpace:` draws into the texture without a copy
  through memory: it makes the device's GL context current, binds the framebuffer of the texture, clears the part of the texture the bounds cover
  to transparent (`drawImage:` blends over what is there, a Metal render replaces it), and calls `drawImage:inRect:fromRect:` of a context for the
  call's colour space. The framebuffer binding, viewport, scissor, clear colour and colour mask of the GL context are restored afterwards. The
  texture's row 0 is the bottom row of the image, the orientation `drawImage:` gives, so there is no flip. `drawImage:` uses the output colour space
  of its context, so the first call with a colour space makes a context of the same EAGL context and the options of the first one with that output
  colour space, and keeps it. A call with no colour space uses the working colour space of the context as the output, or none when the working
  colour space is `NSNull`. Texture formats are BGRA8, RGBA8 and RGBA16F; another format, an image of null or infinite bounds, a texture of a type
  other than 2D, and RGBA32F draw nothing.
- `frameworks/Backports/src/Graphics/CIImageMetalTexture9.m`: `imageWithMTLTexture:options:` and `initWithMTLTexture:options:` wrap the texture's GL
  name with `initWithTexture:size:flipped:colorSpace:` (`flipped:NO`, the colour space from `kCIImageColorSpace`, where `NSNull` means none). Only a
  2D texture of the backport in BGRA8 or RGBA8 gives an image; any other gives nil. `metalTexture` returns the texture for an image made with no
  options and nil for any other image.
- `render:toCVPixelBuffer:` is CoreImage's own.

Known gaps (see [crutches](../crutches.md), C54):

1. With no colour space in the call and CoreImage's default working colour space, `drawImage:` cannot give the working-space values that
   `render:toBitmap:colorSpace:NULL` gives, because iOS 6 has no `kCGColorSpaceGenericRGBLinear`. That call keeps the route through memory,
   `render:toBitmap:` and `replaceRegion:`.
2. RGBA32F: the GPU has no framebuffer for the texture (`glCheckFramebufferStatus` 0x8cdd) and iOS 6.1.3 does not export `kCIFormatRGBAf`, so the
   call draws nothing.
3. The `commandBuffer` argument is not used: the backport's encoders and this draw both issue GL commands on the same context, so a render is ordered
   with the passes encoded before and after it.

On iOS 6.1.3, `frameworks/Backports/tests/device_probe/ci_metal_main.m` (target `CIMetalProbe`) is the device check of the bridge: the context
for the device with and without options, the size of an image of a texture, `metalTexture`, the row order, a render into a texture giving the same
rows back, the BGRA channel order, a pixel buffer rendered from the image holding the top row first, the values equal to CoreImage's own render through
memory for each working colour space and colour space in the call, a render replacing the texture's contents, no GL error, and the restored GL state,
a half-float texture receiving the image, and a texture of an unsupported format giving no image.

The draw is faster than the route through memory, which gap 1 keeps for that call.

No test covers a Metal pass of the backport that reads the texture after such a render, nor MediaEditor's own frames.

# CIContext initWithOptions: on iOS 6

The SDK declares `-[CIContext initWithOptions:]` as `NS_AVAILABLE(10_4, 5_0)`, so the lowering treats it as a device member and lists nothing for it. The iOS 6.1.3
CoreImage has only the factory `+[CIContext contextWithOptions:]`: the class has `init`, `initWithEAGLContext:`, `initWithEAGLContext:options:` and the class
methods `context`, `contextWithOptions:`, `contextWithEAGLContext:` and `contextWithEAGLContext:options:`. Swift's `CIContext(options:)` compiles to the
initialiser. On iOS 6 a call raises `unrecognized selector` for `-[CIContext initWithOptions:]`. expo-blur's patched `BlurEffectView` calls it.

`frameworks/Backports/src/Graphics/CIContextInitWithOptions.m` adds the selector in `+load`, only when `class_getInstanceMethod` finds none on `CIContext`,
so a later iOS that has the real `-initWithOptions:` keeps it. The method replaces the allocated object with the result of `+contextWithOptions:` of the
object's own class. An initialiser consumes `self` and returns one owned reference; under ARC the assignment to `self` releases the allocation and the
return retains the factory's autoreleased context, so the caller owns exactly one reference.

The SDK's CoreImage headers (`CIContext`, `CIImage`, `CIFilter`, `CIColor`, `CIVector`, `CIDetector`, `CIFeature`) compared with the 6.1.3 inventory show no
other member that the SDK marks as iOS 6 or earlier and the release lacks.

`frameworks/Backports/tests/CoreImage/context_init_test.m` (host) checks that the initialiser gives a `CIContext` with and without options, that the
context renders a red image to red pixels, that each call gives its own context, that dropping the only reference frees it, and that installing for
`initWithOptions:` on a system that has it adds nothing. On the host the method has the selector `initWithRevenantOptions:` (`REVENANT_HOST_BUILD`),
because macOS already has `initWithOptions:`.

No test on a device covers the selector name `initWithOptions:` itself, or expo-blur's view with it.
