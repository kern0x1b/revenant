# Dynamic gesture failure requirements on iOS 6.1.3

`frameworks/Backports/src/UIKit/UIGestureRecognizer+Failure7.m` gives iOS 6 the iOS 7 `UIGestureRecognizerDelegate` failure methods. It adds UIKit 6's private names to a delegate class at `setDelegate:` time, when that class implements the public ones, and forwards from the private names to the public ones. Delegates that implement neither public method keep the stock `respondsToSelector:` answers, so UIKit leaves their capability bits clear and does not run the arbitration loop for them. The backport does no recognizer enumeration and no per-touch work.

## What iOS 6.1.3 has

In the iOS 6.1.3 shared cache:

- The failure selectors of UIKit 6 are `_gestureRecognizer:shouldRequireFailureOfGestureRecognizer:` and `_gestureRecognizer:shouldBeRequiredToFailByGestureRecognizer:`, and the recognizer hook is `_shouldRequireFailureOfGestureRecognizer:`. The public `gestureRecognizer:shouldRequireFailureOfGestureRecognizer:` and `gestureRecognizer:shouldBeRequiredToFailByGestureRecognizer:` are absent. Only `shouldReceiveTouch:` and `shouldRecognizeSimultaneouslyWithGestureRecognizer:` are public delegate methods.
- No class implements either public selector. The two private delegate methods are implemented on `UIPopoverController`, `PLStackView`, `MFDragManager` and `MPGobblerGestureRecognizer`; the private recognizer hook on `UIGestureRecognizer` and `UITapGestureRecognizer`.
- UIKit 6 never sends the public selectors.

## Arbitration

- When the delegate is set, UIKit probes it with `respondsToSelector:` for the two private names. The answers are cached as bits of a 16-bit field on the recognizer: `0x20` for the private shouldRequireFailureOf, `0x40` for the private shouldBeRequiredToFailBy, and `0x2000` for the recognizer hook.
- The dynamic arbitration returns early unless the cached mask intersects `0x2060`. Otherwise it walks the other recognizers, skipping the recognizer itself. It calls the private recognizer hook with `(self, other)`, the delegate's private shouldRequireFailureOf with `(self, other)`, and the delegate's private shouldBeRequiredToFailBy with `(self, other)`. A YES answer makes the other recognizer wait for this one. The argument order and both directions are the same as the iOS 7 public pair.

A delegate that implements only the iOS 7 public methods is never asked, because its `respondsToSelector:` answer to the private names is NO and the cached bits stay clear. With the private names present on the delegate class, a competing pan does not win the touch, and the edge swipe back closes the chat.

## The backport

`+[RevenantGestureFailure7 load]` replaces `-[UIGestureRecognizer setDelegate:]`. Before it calls the original, it adds the two private names to the delegate's class with `class_addMethod`, for each iOS 7 public method that the delegate responds to and whose private name the class lacks. Each added implementation calls the public method. A class that implements a private name itself keeps its own, so the system's own delegates keep their behaviour. A delegate that has neither public method gets nothing.

`UIGestureRecognizer (RevenantFailure7)` declares both public recognizer hooks, which answer NO by default. `+load` also replaces the private hook `_shouldRequireFailureOfGestureRecognizer:` on `UIGestureRecognizer` itself, with an implementation that calls the public `shouldRequireFailureOfGestureRecognizer:`. The replacement is made on the class, because on iOS 6.1.3 a category method on `UIGestureRecognizer` does not take over UIKit's own implementation of the private hook. A subclass that overrides the public hook therefore reaches UIKit's private path. System subclasses that override the private hook keep theirs. There is no private counterpart of `shouldBeRequiredToFailByGestureRecognizer:` in 6.1.3, so that public hook is available to callers but UIKit 6 does not consult it on a recognizer.

## Tests

The runtime case `gesture_failure` reads `_gestureFlags`, the 16-bit field of `UIGestureRecognizer` that UIKit's arbitration tests against `0x2060`. The case expects the field to be `0x4020` after `setDelegate:` with a delegate that has only the public require method, `0x4040` with only the public be-required method, and `0x4000` with no delegate. It also checks that a plain delegate leaves both bits clear, that the private names answer what the public methods answer, and that the private recognizer hook resolves to `libUIKitBackports.dylib` and answers the subclass's public hook.

Two more cases of the bridge are checked: a recognizer subclass that overrides `setDelegate:` and calls super reaches the replacement and gets the bit, and a delegate whose class already implements one of the private names keeps its own answer.

Not testable here: a subclass that overrides `setDelegate:` without calling super never reaches UIKit's own `setDelegate:` either, so UIKit caches no capability bit for it with or without the bridge. A delegate assigned before the Backports library loads is not prepared, because UIKit caches the bits when the delegate is set. The library loads with the application's other dependent libraries, before application code makes a recognizer.

Limit: the arbitration itself is not exercised by any test in the tree. `-[UIGestureRecognizer _queryFailureRequirements]` enumerates the recognizers of the gesture environment, which touch delivery fills, and with a window and two recognizers but no touches it records nothing. No test in the tree covers whether a swipe from the edge of a chat closes it; that is checked on a jailbroken iOS 6 device only.
