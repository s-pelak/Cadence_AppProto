// RestTimerView.swift
//
// The rest timer: starts automatically when a set is marked Done, counts
// down the configured rest duration, ALWAYS resets on a new set, shows the
// remaining time big, plays a haptic when it finishes, and offers a
// Skip / End rest button.
//
// HOW IT SURVIVES SLEEP (design decision, read before changing):
// The timer is driven by an absolute end date (`RestTimerState.endsAt`),
// not by a ticking counter. This view only displays
// `store.restRemainingSeconds`, which the store recomputes once a second
// as `endsAt - now`. When the watch sleeps, the tick stops — but the end
// date does not move. On wake / foreground the store recomputes the
// remaining time from the same end date (`restoreOnForeground()`), so the
// countdown resumes where it should be instead of having lost ticks or
// restarted. The end date is persisted to UserDefaults on the watch, so
// even a killed app resumes the same rest. If the end date already passed
// while asleep, the rest finishes immediately (haptic + notify the phone)
// instead of showing a stale countdown.
// Starting a new rest ALWAYS resets the end date unconditionally — see
// `WatchSessionStore.startRest(_:)`.

import SwiftUI

struct RestTimerView: View {

    @EnvironmentObject private var store: WatchSessionStore

    var body: some View {
        Group {
            if let state = store.restState {
                restContent(state)
            } else {
                Text("No rest running")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func restContent(_ state: WatchMessage.RestTimerState) -> some View {
        VStack(spacing: 8) {
            Text("Rest")
                .font(.caption)
                .foregroundStyle(.secondary)

            // Remaining time, big: the number is the hero, the unit smaller.
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(formattedRemaining(store.restRemainingSeconds))
                    .font(.system(size: 44, weight: .bold, design: .monospaced))
                Text("left")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ProgressView(value: progress(for: state))
                .progressViewStyle(.linear)

            Button("Skip rest") {
                store.skipRest()
            }
            .buttonStyle(.bordered)
        }
        .padding(.vertical, 4)
    }

    /// Fraction of the rest elapsed, for the progress bar. Derived from the
    /// end date, like everything else in this view.
    private func progress(for state: WatchMessage.RestTimerState) -> Double {
        guard state.durationSeconds > 0 else { return 0 }
        let elapsed = Double(state.durationSeconds - store.restRemainingSeconds)
        return min(1, max(0, elapsed / Double(state.durationSeconds)))
    }

    private func formattedRemaining(_ seconds: Int) -> String {
        let minutes = seconds / 60
        let remainder = seconds % 60
        return String(format: "%d:%02d", minutes, remainder)
    }
}
