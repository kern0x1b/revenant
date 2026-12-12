# `ForegroundContinuableIntent`: the two rows and their shapes

The module declares both rows in `extension ForegroundContinuableIntent` in `frameworks/Backports/src/AppIntents/Remaining.swift`,
with the second overload of `needsToContinueInForegroundError` beside them.

The framework declares:

| row | the framework's declaration |
| --- | --- |
| `requestToContinueInForeground(_:continuation:)` | `public func requestToContinueInForeground<ResultValue>(_ dialog: AppIntents.IntentDialog? = nil, continuation: @MainActor () async throws -> Result) -> Result` |
| `needsToContinueInForegroundError(_:continuation:)` | `public func needsToContinueInForegroundError(_ dialog: AppIntents.IntentDialog? = nil, continuation: (@MainActor () async throws -> Void)? = nil) -> AppIntentError` |

Design:

* `requestToContinueInForeground` runs the continuation in place and carries the generic through. The port declares
  `requestToContinueInForeground<ResultValue>(_ dialog: IntentDialog? = nil, continuation: @MainActor () async throws -> ResultValue = { () }) async throws -> ResultValue`
  with `ResultValue: Sendable`. The closure's value comes back, and an error it throws is thrown on.
* Both `needsToContinueInForegroundError` overloads exist: the `continuation:` one runs the caller's continuation, and the
  `alwaysConfirm:` one, the framework's second overload, returns the empty `AppIntentError`.
* On a device the system shows the intent's window and asks the user. This port has no system dialog, and the intent runs
  inside the app's own process. The continuation runs in place, and `alwaysConfirm:` has no dialog to consult. This is a
  missing service, not a missing declaration.
