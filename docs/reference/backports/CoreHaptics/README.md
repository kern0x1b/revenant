# CoreHaptics on iOS 6

CoreHaptics is an iOS 13 framework. The backport covers the haptic surface Telegram uses in
`Display/Source/HapticFeedback.swift` (`ContinuousHaptic`): the event parameter, the event, the pattern, the engine
and the pattern player. It maps haptic events to the phone's vibration motor. The motor has one strength and no
sharpness, so only the timing of a haptic is mapped.

## What the iPhone 4S has

The iOS 6.1.3 armv7 shared cache exports the private vibration API:

| Symbol | Library |
|---|---|
| `FigVibratorIsVibratorAvailable`, `FigVibratorGetMinMaxDurations`, `FigVibratorStop`, `FigVibratorInitialize`, `FigVibratorStartOneShot`, `FigVibratorStartRepeating`, `FigVibratorPlayVibration`, `FigVibratorPlayVibrationWithDictionary` | CoreMedia |
| `kFigVibratorParamKey_Intensity`, `kFigVibratorParamKey_OnDuration`, `kFigVibratorParamKey_OffDuration`, `kFigVibratorParamKey_Period`, `kFigVibratorParamKey_TotalDuration`, `kFigVibratorParamKey_VibePattern` | CoreMedia |
| `AudioServicesPlaySystemSoundWithVibration` | AudioToolbox |

`AudioServicesPlaySystemSound` and `kSystemSoundID_Vibrate` are public AudioToolbox API and are there on iOS 6.

On the device, `frameworks/Backports/tests/device_probe/corehaptics_main.m` reports a vibrator (`FigVibratorIsVibratorAvailable` is 1)
and `FigVibratorGetMinMaxDurations` answers `-5555`: the FigVibrator of CoreMedia is not initialized in a plain process, and the
minimum and maximum pulse lengths are not readable that way. The backport therefore does not use that call.

No pulse length is measured on this phone, and the backport does not claim one. The accelerometer and the microphone show no
difference that the motor causes, and the system log records nothing for a vibration.

## The mapping

| Haptic | What the phone is asked to do |
|---|---|
| A transient event | one vibration of the event's length, or of 40 ms when the event has none |
| A continuous event | one vibration of the event's length |
| An event's intensity | below 0.5 nothing is played, above it the vibration is played at the intensity asked for |
| Sharpness | not expressed; the motor has no sharpness |
| A dynamic intensity control | scales the intensity of the events at or after its time |
| `supportsHaptics` | whether the phone has a vibrator (`FigVibratorIsVibratorAvailable`) |
| `supportsAudio` | NO: the phone plays no audio with a haptic |

The vibration goes through `AudioServicesPlaySystemSoundWithVibration` (AudioToolbox, `dlsym`) with the sound ID
`kSystemSoundID_Vibrate`, a `VibePattern` array of millisecond durations that alternate on and off and start with on, and an
`Intensity` value. The UIKit feedback generators use the same call ([the generators](../UIKit/FeedbackGenerators.md)).

The threshold of 0.5 is a choice: the motor has one strength, so a haptic the phone cannot play weakly is not played at all.
Whether iOS 6 uses the `Intensity` key is not measured, so the intensity is passed to the system as it is.

## The engine

`CHHapticEngine` is the phone's vibration motor. `initAndReturnError:` fails with `CHHapticErrorCodeNotSupported`
on a device without a vibrator, as CoreHaptics does without haptics hardware. `startAndReturnError:` starts it,
`stopWithCompletionHandler:` stops the players and the vibration, and `notifyWhenPlayersFinished:` runs the handler
when the last player has finished. `currentTime` is the system uptime.

The player plays the events of its pattern at their times, with `dispatch_after` on a queue of its own, and finishes
when the pattern's length has passed. `stopAtTime:error:` and `cancelAndReturnError:` stop the player, and with it
the motor: the phone has one motor, so stopping one player stops the vibration of another.

## What is not there

- The advanced player (`createAdvancedPlayerWithPattern:error:`) and the parameter curves
  (`initWithEvents:parameterCurves:error:`) fail with `CHHapticErrorCodeOperationNotPermitted`: a motor has no
  playback rate and no curve.
- The audio resources (`registerAudioResource:options:error:`, `unregisterAudioResource:error:`,
  `initWithAudioResourceID:...`) fail with the same code: the phone plays no audio with a haptic.
- An event of an audio type in a pattern dictionary is refused with the same code, for the same reason.

The AHAP dictionary is read and written as CoreHaptics reads and writes it on macOS: the version is optional and only 1 is
accepted, an event needs its type and its time, an event parameter needs its identifier and its value, a dynamic parameter
needs its identifier, its value and its time, and the exported dictionary carries no version and gives every event its
duration. A pattern that carries a parameter curve is refused.

## Checks

The host test compares the backport with CoreHaptics on macOS: the constants, the property round trips of the event parameter
and the event, the pattern length of six cases, the length of a pattern of two events, the exported pattern dictionary, and
the reading of eleven dictionaries with their error codes. The device probe runs the surface on the phone: the engine is created,
started, the pattern of a 0.5 second continuous event has that length, the player is created and starts and stops, and the
engine stops.
