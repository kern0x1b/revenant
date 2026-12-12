# The keyboard notification for a new input on iOS 6

When the first responder moves to another text input and the keyboard stays on the screen, iOS 6 posts no keyboard notification,
not even when the keyboard changes its layout. An application that places its views from the window's keyboard height never
hears that the new input has focus. The backports post the notification that a later iOS posts in this case.

## What the backports do

`frameworks/Backports/src/UIKit/UIKeyboard+InputSwitch.m` keeps the frame of the keyboard from the notifications UIKit posts, and the
keyboard type of the input that began editing last (`UITextFieldTextDidBeginEditingNotification`,
`UITextViewTextDidBeginEditingNotification`). When an input begins editing with a keyboard type that differs from the last one's, the
keyboard is up, and no keyboard notification arrives for 0.15 s, it posts what a later iOS posts around a keyboard that changed:
`UIKeyboardWillChangeFrameNotification` to a hidden frame (zero height on the bottom edge), and back to the shown frame. Both go out in
one run-loop turn with a layout pass of every window between them.

- Only a portrait keyboard that spans the screen's width and ends at its bottom edge is handled. A landscape or upside-down keyboard
  gets nothing.
- A notification UIKit posts itself within the 0.15 s keeps the shim out.
- The notifications carry `UIKeyboardIsLocalUserInfoKey`, the animation duration 0.25 and the begin and end frames. Only the will
  notification is posted, not the did notification.

## Scope: who is affected

The shim lives in `libUIKitBackports.dylib` and runs in every process that loads it: any application built with the Revenant toolchain
that links the Backports, on any phone that has the package. Stock iOS 6 applications do not load the library and are not touched. The
pair is posted only when all of these hold:

1. a `UITextField` or `UITextView` posts its begin-editing notification (a `UISearchBar`'s text field is a `UITextField` and counts);
2. the last keyboard notification left a keyboard on the screen: full screen width, ending at the bottom edge, portrait;
3. the `keyboardType` of that input differs from the one of the input that began editing before it;
4. UIKit posted no keyboard notification for 0.15 s after the input began editing.

It is not posted for the first input after launch, for an input of the same keyboard type, for a landscape or upside-down keyboard, when
the keyboard is hidden, and for inputs in web views (no begin-editing notification reaches it). There is no switch to turn it off for one
application.

What an application sees: two `UIKeyboardWillChangeFrameNotification` in one run-loop turn, the first with an end frame of zero height on
the bottom edge, the second with the keyboard's frame (begin and end frames swapped, duration 0.25, `UIKeyboardIsLocalUserInfoKey` set).
An application that moves a scroll inset or a toolbar from the notification starts a second animation back to the value it already has.
An application that does something else on a keyboard change does it twice.

Limit: no test in the tree covers how other applications, or a later iOS, react to the same sequence. The 0.15 s wait and the choice
of the keyboard type as the trigger are design choices.

## Where it is not claimed

- Inputs of the same keyboard type: iOS 6 posts nothing and so do the backports.
- `UIKeyboardDidChangeFrameNotification` is not posted.

## Tests

`frameworks/Backports/tests/UIKit/keyboard_switch_test.m` (host, target `UIKitBackports_keyboard_switch_test`) checks the decision
(`RevenantKeyboardSwitch.m`): no switch for the first input or the same type, a switch for a new type with the keyboard up, the shim
staying out when UIKit posted, no switch without a keyboard, the hidden frame, and the frames it leaves alone (a keyboard below the
screen, an empty frame, landscape, upside-down). No test in the tree covers the posting itself on a device.
