# UserNotifications delegate on iOS 6

The UserNotifications backport calls the app's `UNUserNotificationCenterDelegate` for a local notification, as iOS 10 does.
The calls are in `frameworks/Backports/src/UserNotifications/UNUserNotificationCenter.m` (`revenant_deliverRequest:state:`).

## Which call

- A notification that fires while the application is active calls `userNotificationCenter:willPresentNotification:withCompletionHandler:`.
  The completion handler receives `UNNotificationPresentationOptions`, and the backport applies what iOS 6 can show.
- A notification that is opened from the notification centre, or that launches the application, calls
  `userNotificationCenter:didReceiveNotificationResponse:withCompletionHandler:` with the default action identifier.
- A remote notification that the application receives goes through the same path, with its payload as the request.

## What the options do on iOS 6

| Option | iOS 6 behaviour |
|---|---|
| `UNNotificationPresentationOptionBadge` | sets the application icon's badge to the content's badge |
| `UNNotificationPresentationOptionSound` | plays through AudioServices the named file of the main bundle when the content names one that loads. Without a name it plays `/System/Library/Audio/UISounds/sms-received1.caf` where that file exists. Otherwise it only vibrates |
| `UNNotificationPresentationOptionAlert` | accepted and nothing is drawn: iOS 6 has no banner for a notification while the application is in front. The backport logs this once |
| `UNNotificationPresentationOptionNone` | nothing |

The iOS 10 options `UNNotificationPresentationOptionList` and `UNNotificationPresentationOptionBanner` are not in iOS 6's
SDK. The backport does not test for them, so a delegate that passes them gets no effect beyond the options above.

## Default delegate

When the app sets no delegate, or its delegate does not implement the method, the backport uses
`RevenantUserNotificationDefaultDelegate`, a class in the same file that adopts the protocol. Its
`willPresent` completes with no options, so nothing is presented while the application is in front. Its
`didReceiveNotificationResponse` completes at once. The protocol's members are lowered for an iOS 6 target by
`protocol_status` in `frameworks/Backports/modules/revenant/apple/lowered.lua`.

## Checks

No test in the tree calls the delegate methods. `UNUserNotificationCenter.m` imports UIKit and AudioToolbox.
