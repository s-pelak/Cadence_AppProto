# Cadence watchOS companion — prototype notes

Prototype scope only: recording strength sets + rest timer. Nothing else
on the watch: no coaching, no charts, no plan editing, no full app.

## What it does

- Shows the strength session the phone started: title, exercises with
  target sets / reps / weight, current set highlighted.
- Logs sets on the wrist: reps + weight steppers (weight snaps to the
  owned-equipment list sent in the phone's snapshot), RPE stepper, and a
  big checkmark to complete the set. Each completed set is sent to the
  phone as it happens.
- Rest timer: starts automatically when a set is marked Done, always
  resets on a new set, counts down from an absolute end date (so it
  survives the watch sleeping), plays a haptic when it finishes, and has
  a Skip / End rest button.

## What it does not do

- It cannot start a session on its own. With no active session it shows
  "No active session — start one on your phone".
- It keeps no history, edits no past sets, and resolves no conflicts:
  the phone's store is the source of truth; a set is deduped by its
  per-set UUID only.
- No coaching, charts, plan editing, or full-app behaviour.

## How pairing / sync works

- The watch requires the phone app running / paired for a session
  snapshot. On launch and on foreground it asks the phone for the
  current session (`requestSession`); the phone answers with a
  `sessionSnapshot` when a strength session is active, and with nothing
  when none is active. The phone also pushes the snapshot whenever a
  session starts or changes, and as application context so the watch
  picks it up even if it was asleep.
- Logged sets and rest-timer events go watch -> phone immediately when
  reachable, or via the queued transfer path when not (queued sets flush
  when reachability returns).
- The watch never invents session data: no snapshot means the honest
  empty state, never a fabricated session.

## Adding the watch target in Xcode

1. File -> New -> Target -> watchOS -> App. Name it `CadenceWatch`,
   language Swift, interface SwiftUI. No notification scene needed.
2. Add `Shared/WatchConnectivity/WatchMessage.swift` and
   `WatchSessionManager.swift` plus all files under `CadenceWatch/` to
   the watch target. Do not add the iPhone app's store or model files:
   the watch talks to the phone only through `WatchMessage`.
   (`PhoneWatchBridge.swift` is phone-side; it compiles anywhere but is
   only used by the iPhone app.)
3. Bundle id: the iPhone app's bundle id with a watch suffix. No extra
   entitlements are needed for WatchConnectivity.
4. There is no `.xcodeproj` in this repo by design; the coordinator
   assembles it. This VM has no Xcode, so the code is syntax-reviewed
   only, not compiled.
