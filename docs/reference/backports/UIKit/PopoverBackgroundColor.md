# The background color of a `UIPopoverController` on iOS 6

`-[UIPopoverController backgroundColor]` is iOS 7. On iOS 6 the selector `setBackgroundColor:` is not implemented, so an application that calls it
fails. An application that checks it first with `respondsToSelector:` is answered by a stub that does not implement it.

## What the backports do

`frameworks/Backports/src/UIKit/UIPopoverController+BackgroundColor7.m` keeps the color and, for it, sets `popoverBackgroundViewClass` (iOS 5) to a background view
of its own: a rounded body of radius 7 and an arrow 37 wide and 13 high, filled with the color
(`RevenantPopoverArrow.c` computes the shape). The class is made once per color, because UIKit takes a class and gives the view no
way back to its popover. `nil` puts back the system background. An application that has set a `popoverBackgroundViewClass` of its
own keeps it; the color is then only stored.

## What differs from iOS 7

- The color is drawn when a popover is next presented. A popover already on screen keeps the background it was presented with.
- `popoverBackgroundViewClass` reads back the class the backports made, not `nil`.
- The radius and the arrow size are chosen values, not taken from a later system.
- The class does not override `+wantsDefaultContentAppearance`, so UIKit keeps drawing its own content inset and shadow inside the
  popover, as the header of `UIPopoverBackgroundView` says.
- The content view insets are zero: opaque content reaches the edges of the body and hides the color there.
- A class and its color are kept for the life of the process, one for each different color; an application that animates the color
  makes a class for every step.
- `UIPopoverPresentationController.backgroundColor` (iOS 8) is stored and still not drawn.

## Tests

`frameworks/Backports/tests/UIKit/popover_arrow_test.m` (host, target `UIKitBackports_popover_arrow_test`) checks the shape for each
arrow direction; the negative run fails. `frameworks/Backports/tests/runtime/cases/popover_controller_background_color.m` runs on
the iOS 6.1.3 userland. A popover cannot be initialised there, so the case sends the members to an allocated
`UIPopoverController`, so UIKit's own setter takes the class, and lays out the background view itself: the fill color, points inside
and beside the arrow, and the arrow after a new offset and direction. With the arrow left out of the path the arrow checks fail.
No test covers how the popover looks on an iPad.
