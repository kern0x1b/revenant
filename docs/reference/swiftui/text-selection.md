# `TextSelection` on iOS 6, and the one range the release can carry

`TextSelection` is the value SwiftUI 26.2 puts in `EnvironmentValues.textSelection`: an `Indices`
(`selection(Range<String.Index>)` or `multiSelection(RangeSet<String.Index>)`), an `affinity`, and
`isInsertion`. The module declares Apple's shape exactly and hands the selection to the `UITextView` of the editor node.

**The release carries one range.** The iOS 26.2 SDK's `UITextView.h` says so in its own availability annotations:

```objc
/// A union of all the `selectedRanges`.
@property(nonatomic) NSRange selectedRange API_DEPRECATED_WITH_REPLACEMENT("selectedRanges", ios(2.0, API_TO_BE_DEPRECATED));
@property(nonatomic, copy, nonnull) NSArray<NSValue *> *selectedRanges API_AVAILABLE(ios(26.0), tvos(26.0), visionos(26.0), watchos(26.0));
```

`selectedRange` is the whole selection from iOS 2.0. The first API that holds more than one range is `selectedRanges`, in
iOS 26.0. iOS 6.1.3 has no multi-range selection on `UITextView`, so a `TextSelection` with several ranges is stored, handed
out and read back as **the lowest of them**. `TextSelection.nsRange(in:)` walks `RangeSet.ranges` and takes the range with the
smallest `lowerBound`. `TextSelection.init(nsRange:in:)` puts the text view's one range back as a `TextSelection`; a range the
text does not have comes back as a caret at its end. Both are internal, since they are not 26.2 API.
