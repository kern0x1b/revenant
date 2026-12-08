# UserNotifications authorization on iOS 6

`UNUserNotificationCenter` answers authorization from what the system holds: a request returns `granted` only when some
type is enabled. The code is in `frameworks/Backports/src/UserNotifications/UNUserNotificationCenter.m`.

## Status

The system's answer is `UIApplication.enabledRemoteNotificationTypes`: each of alert, badge and sound that is enabled
maps to the matching `UNAuthorizationOption`. The status is:

- authorized, when any of the three types is enabled: the settings carry the enabled options;
- denied, when none is enabled but the application has asked before (the requested options are stored under
  `org.revenant.backports.UIUserNotificationTypes`);
- not determined, when none is enabled and the application has not asked.

`getNotificationSettingsWithCompletionHandler:` reports that status on the main queue.

## Request

`requestAuthorizationWithOptions:completionHandler:` keeps the badge, sound and alert options, maps them to
`UIRemoteNotificationType` and calls `registerForRemoteNotificationTypes:`. The completion handler reports `granted` when some type is enabled at the time of the completion.

- A request with no options registers nothing and reports the current state.
- When the status is not determined, iOS shows its prompt. The backport waits for the application to resign and then
  become active again, and then reports what the system holds.
- If no prompt appears within 3 seconds, the completion reports the state at that time and stops waiting. A prompt that
  shows later is not reported to that request; the next `getNotificationSettingsWithCompletionHandler:` reads the answer.
- When the status is already decided, the completion reports at once.

## Limits

The 3-second wait is the backport's own value, not an Apple value. iOS 6 gives no callback for a denied prompt, so a
denial is seen only when the application becomes active again. No test in the tree covers the prompt wait on a device.
