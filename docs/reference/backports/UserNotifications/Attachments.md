# UserNotifications attachments on iOS 6

`UNNotificationAttachment`, the `UNNotificationAttachmentOptions*` keys and the `UNErrorCodeAttachment*` codes are iOS 10
API. Swift code (expo-notifications among them) sees them lowered for an iOS 6 target: they are in
`frameworks/Backports/modules/revenant/apple/lowering/lowered-members.txt`, and their Objective-C implementations are in
`frameworks/Backports/src/UserNotifications/UNNotificationAttachment.m`. The lowering is generated from the source tree
and the SDK by `frameworks/Backports/tools/lowered_members.lua`. How a notification is presented is in `Delegate.md`.

## What the class does

`+attachmentWithIdentifier:URL:options:error:` checks the URL and the type, then keeps the identifier, the URL and the type.

- The URL must be a file URL that names a readable file that is not a directory. A remote URL, a missing file, a directory
  or an unreadable file is refused with `UNErrorCodeAttachmentInvalidURL`.
- The type is the `UNNotificationAttachmentOptionsTypeHintKey` value when it is a non-empty string. Otherwise it comes
  from the file's extension, case-insensitively, through a fixed table: JPEG (`jpg`, `jpeg`), PNG, GIF, MP3, M4A, WAV,
  AIFF (`aif`, `aiff`), CAF, MP4, M4V and QuickTime movies (`mov`). An extension outside the table, without a hint, is
  refused with `UNErrorCodeAttachmentUnrecognizedType`.
- The file's content is not read. The type is decided from its name, so a file that is named as a PNG but is not one is
  accepted.
- The file is not copied into a data store, and its size is not checked against a limit. The attachment keeps the URL
  it was given.
- The `UNNotificationAttachmentOptions*` keys other than the type hint are accepted and not used.
- The class supports `NSSecureCoding` and `NSCopying`; `copyWithZone:` returns the same object.

## What iOS 6 does not do

iOS 6 has no notification attachments. A notification scheduled with an attachment is delivered without it: the
attachment is validated when it is made, and nothing shows it. The thumbnail and clipping options have no effect.

## Checks

`frameworks/Backports/tests/UserNotifications/attachment.m` runs the class against the cases above and a secure-coding
round trip. `user_notifications_test.lua` requires its `attachment ok` line. The same test compares the backport's output
for the existing UserNotifications cases with the host's output.
