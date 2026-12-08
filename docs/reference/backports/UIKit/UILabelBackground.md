# The default background of a `UILabel` on iOS 6

A `UILabel` made in code has an opaque white background on iOS 6. On iOS 7 and later it has none. The backports give the label the later
default.

## What iOS 6.1.3 does

`[[UILabel alloc] init]`, `initWithFrame:` and `[UILabel new]` answer `backgroundColor` = white (gray 1, alpha 1) with `opaque` YES. A plain
`UIView` answers `nil` and `opaque` YES. `UILabel` implements `initWithFrame:` and `initWithCoder:` itself and does not implement `init`, so
`init` ends in `initWithFrame:`.

## What the backports do

`frameworks/Backports/src/UIKit/UILabel+Background7.m` replaces `-[UILabel initWithFrame:]` on a system older than iOS 7. After the original
initialiser it looks at the label's background. When it is the default white (a gray or RGB colour with every component 1, see
`RevenantLabelBackground.m`), it sets `backgroundColor` to `nil` and `opaque` to NO, as iOS 7 has it. Another colour or a translucent white
is the application's and stays. A label loaded from a nib keeps what the nib says (`initWithCoder:` is not touched), and a background an
application sets after the initialiser is its own.

An application written for iOS 6 that relied on the default white (a label on a coloured view, meant to show white) sees a transparent label.

## Tests

`frameworks/Backports/tests/UIKit/label_background_test.m` (host, target `UIKitBackports_label_background_test`) checks the decision: gray and
RGB white at full alpha are the default; a grey, a translucent white, clear, black, a tinted white, three components and no components are not.
No test in the tree covers the initialiser swap on a device.
