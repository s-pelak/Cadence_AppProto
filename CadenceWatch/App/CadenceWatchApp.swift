// CadenceWatchApp.swift
//
// watchOS companion app entry point (watchOS 10+, SwiftUI).
// Activates WatchConnectivity on launch and hosts the prototype UI:
// a session view, a set-logging view, and a rest timer.
//
// ---------------------------------------------------------------------------
// WATCH_README — read this before touching the watch target
// ---------------------------------------------------------------------------
// HOW TO ADD THE WATCH TARGET IN XCODE
//  1. Open the Cadence Xcode project. File -> New -> Target -> watchOS ->
//     App. Name it "CadenceWatch", language Swift, interface SwiftUI,
//     and include a Notification Scene only if you need one (this
//     prototype does not).
//  2. In the new watch target's Build Settings / Build Phases, add the
//     files under Shared/WatchConnectivity/ (WatchMessage.swift,
//     WatchSessionManager.swift, PhoneWatchBridge.swift is phone-only in
//     use but compiles cleanly anywhere; only WatchMessage.swift and
//     WatchSessionManager.swift need watch membership) and the files
//     under CadenceWatch/ to the watch target. Do NOT add the iPhone
//     app's store or model files to the watch target: the watch talks to
//     the phone only through WatchMessage.
//  3. Make sure the watch target's bundle id is the iPhone app's bundle
//     id with a watch suffix (e.g. <app>.watchkitapp) and that the App
//     Groups / WatchConnectivity pairing is the standard paired-watch
//     setup — no extra entitlements are needed for WatchConnectivity.
//  4. Build & run on a paired Apple Watch (or the watch simulator paired
//     to the iPhone simulator). There is no .xcodeproj in this repo by
//     design; the coordinator assembles it.
//
// WHAT THE PROTOTYPE DOES
//  - Shows the strength session the phone started (title, exercises,
//    target sets / reps / weight, current set highlighted).
//  - Logs sets on the wrist: reps and weight steppers (weight snaps to
//    the owned-equipment list the phone sent in the snapshot), an RPE
//    stepper, and a big checkmark to complete the set. Each completed
//    set is sent to the phone as it happens.
//  - Runs a rest timer that starts automatically when a set is marked
//    Done, always resets on a new set, counts down from an absolute end
//    date (so it survives the watch sleeping), plays a haptic when it
//    finishes, and has a Skip / End rest button.
//
// WHAT THE PROTOTYPE DOES NOT DO
//  - It cannot start a session on its own. With no active session it
//    shows "No active session — start one on your phone" and nothing
//    else. No coaching, no charts, no plan editing, no full app.
//  - It does not keep history, does not edit past sets, and does not
//    resolve conflicts: the phone's store is the source of truth and a
//    set is deduped by its per-set UUID only.
//  - It does not sync while the phone is unreachable beyond the small
//    queued-set-log path in WatchSessionManager (queued sets flush when
//    reachability returns).
//
// HOW PAIRING / SYNC WORKS
//  - The watch app requires the phone app running / paired for a session
//    snapshot. On launch (and on foreground) it asks the phone for the
//    current session (`requestSession`); the phone answers with a
//    `sessionSnapshot` if a strength session is active, and with nothing
//    if none is active. The phone also pushes the snapshot whenever a
//    session starts or changes, and as application context so the watch
//    picks it up even if it was asleep.
//  - Logged sets and rest-timer events go watch -> phone immediately
//    when reachable, or via the queued transfer path when not.
//  - The watch never invents session data: no snapshot means the honest
//    empty state, never a fabricated session.
//
// ---------------------------------------------------------------------------

import SwiftUI

@main
struct CadenceWatchApp: App {

    @StateObject private var store = WatchSessionStore()

    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                SessionView()
            }
            .environmentObject(store)
        }
        .onChange(of: scenePhase) { _, newPhase in
            // Recompute the rest timer from its persisted end date when the
            // app comes back to the foreground (see WatchSessionStore).
            if newPhase == .active {
                store.restoreOnForeground()
            }
        }
    }
}
