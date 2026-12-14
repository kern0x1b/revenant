# `CABackdropLayer` on iOS 6

`CABackdropLayer` is the QuartzCore layer that shows what is behind it, through the filters set on it. It is not public:
no SDK header declares it and no `.tbd` exports it (`NSClassFromString` finds it by name only), so the exports report has no
key for it and counts it nowhere. It is in the backports as an exception to the rule that they cover public SDK members,
beside `__NSConcreteUUID` (`frameworks/Backports/README.md`, "Public symbols"), because applications look it up by name and
an iOS 6 target has no class of that name.

## Callers

Telegram's glass views create the layer with `NSClassFromString("CABackdropLayer")` and message it through method
pointers, so no link-time symbol is involved and a missing class gives `nil` and a view that draws nothing. Five components do
it (`LegacyGlassView` for the alerts and glass buttons, `EdgeEffect`, `LiquidGlassShapes`, `SpaceWarpView`,
`PeerInfoAvatarListNode`). The class answers to the name for all of them and for any other application that looks the class up
the same way.

On iOS 6.1.3 `CABackdropLayer` is missing, `CAFilter` is present (`gaussianBlur`, `colorMatrix` and `variableBlur` answer
`filterWithName:`), and `UIVisualEffectView` and `UIBlurEffect` come from `libUIKitBackports.dylib`.

## What it does

- The class has the surface the callers use: `scale` (default `1.0`), `groupName`, `enabled` (default `YES`) and `filters`.
  The filters are stored and read back; they are never handed to `CALayer`, so the render server never sees a `CAFilter`
  it does not draw on iOS 6. Other keys the callers set by `setValue:forKey:` (`meshTransform` and the like) are kept by
  `CALayer`'s own key-value storage.
- It draws nothing itself. When the layer holds a `gaussianBlur` filter, belongs to a layer that is a `UIView`'s layer, and is
  enabled, it keeps a `UIVisualEffectView` (the backport: a capture of what is behind, blurred on the CPU at a quarter of
  the scale) as the bottom subview of that view, with the layer's frame, and follows the layer's frame and bounds.
  Removing the layer, disabling it, or setting filters without a `gaussianBlur` removes the effect view.
- It only blurs a panel: a layer whose smaller side is under 100 points (a glass button, a search pill, a toolbar) gets no effect
  view and stays as the caller draws it without the class, a translucent fill. See "Cost" for why.
- The blur style follows the filter: a `gaussianBlur` with `inputRadius` above 4 (Telegram's clear glass on iOS 6) takes
  `UIBlurEffectStyleExtraLight`, the others `UIBlurEffectStyleLight`.
- A `variableBlur` filter (the progressive blur of `EdgeEffect`, with a mask image) is stored and not drawn: a uniform blur
  would show a hard edge where the mask fades, which is worse than no blur.
- `scale`, `groupName`, the colour matrix and the mesh transform change nothing on screen on iOS 6.

## Registration

The file is `frameworks/Backports/src/UIKit/CABackdropLayer.m`, in `libUIKitBackports.dylib` beside `CASpringAnimation.m`
(the QuartzCore classes of the backports are built in that library). It uses `REVENANT_ALIAS_STATE` (`revenant_alias.h`): the
class is `RevenantCABackdropLayer`, a `CALayer` subclass, and its `+load` registers `CABackdropLayer` as a subclass of it
only when the runtime has no such class. Where the system has the class (iOS 7 and later), the system's answers every message
(`alloc`, `class`, `respondsToSelector:`) and this one is never instantiated. The package registers it when the library loads: nothing
is injected and no application is patched.

## Cost

The effect view is the backport's `UIVisualEffectView`, so the cost is that of its capture and blur: it renders the window layer
with the host view and everything above it hidden, and blurs the result at a quarter of the scale. The capture is the cost, not
the blur. On a jailbroken iOS 6 device `renderInContext:` of the window takes a noticeable time per view and runs on the main
thread. Every capture that the rules below do not skip is taken again, so the rules are what keeps the cost down.

Three rules keep it affordable (`CABackdropLayer.m`, `RevenantBackdrop.m`):

- A layer with a side under 100 points gets no effect view (above). Only panels are blurred: the confirmation alert is about 300
  by 150 points, a glass button or pill 40 to 50 high.
- A capture that matches the last delivered one is not blurred again, and the next capture waits longer: 0.5, 1, 2, then 4
  seconds, never less than three times what the last capture cost. "Matches" tolerates a change of up to 16 levels in a
  channel, and of up to 1 % of the pixels. The wait is dropped at once, to the cost floor, while the run loop is in
  `UITrackingRunLoopMode` (a finger on a scroll view, a deceleration), and when the host is laid out or its effect is set.
- A change that is not a layout or a touch (an animation that starts by itself behind a panel that has been still) is seen at the
  next capture, up to 4 seconds later.

On a jailbroken iOS 6 device, a panel on screen makes the class raise CPU use and lower the frame rate, and the confirmation alert is the
case where the increase is largest. Screens without a panel have no effect view. The alert keeps its blur, and each of its
captures stops the main thread while it runs.
