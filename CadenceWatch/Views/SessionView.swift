// SessionView.swift
//
// Watch root view: the current strength session as a list of exercises.
// The exercise the user is currently on is highlighted; tapping any
// exercise opens the set-logging view for it. While a rest is running, the
// rest timer is shown at the top so it stays visible without scrolling.
//
// Empty state is honest: with no active session the watch shows
// "No active session — start one on your phone" and a button to ask the
// phone again. It never invents a session.

import SwiftUI

struct SessionView: View {

    @EnvironmentObject private var store: WatchSessionStore

    var body: some View {
        Group {
            if let snapshot = store.snapshot {
                sessionList(snapshot)
            } else {
                emptyState
            }
        }
        .navigationTitle("Cadence")
    }

    // MARK: - Active session

    private func sessionList(_ snapshot: WatchMessage.SessionSnapshot) -> some View {
        List {
            if store.restState != nil {
                Section {
                    RestTimerView()
                }
            }

            Section(snapshot.title) {
                ForEach(Array(snapshot.exercises.enumerated()), id: \.element.id) { index, exercise in
                    NavigationLink {
                        SetLoggingView(exerciseId: exercise.id)
                    } label: {
                        exerciseRow(exercise, isCurrent: index == snapshot.currentExerciseIndex)
                    }
                }
            }

            Section {
                Button("Refresh from phone") {
                    store.requestSession()
                }
            } footer: {
                if !store.manager.isReachable {
                    Text("Phone unreachable — showing the last snapshot received.")
                }
            }
        }
    }

    private func exerciseRow(_ exercise: WatchMessage.WatchExercise, isCurrent: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(exercise.name)
                    .font(.headline)
                if isCurrent {
                    Text("Current")
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor)
                        .foregroundStyle(Color.white)
                        .clipShape(Capsule())
                }
            }
            Text(targetLine(for: exercise))
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("\(exercise.completedSets) of \(exercise.targetSets) sets done")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        // Current-set highlight: a tinted row background, not colour used
        // as decoration on the text itself.
        .listRowBackground(isCurrent ? Color.accentColor.opacity(0.15) : Color.clear)
    }

    private func targetLine(for exercise: WatchMessage.WatchExercise) -> String {
        let reps = exercise.targetRepsMin == exercise.targetRepsMax
            ? "\(exercise.targetRepsMin) reps"
            : "\(exercise.targetRepsMin)–\(exercise.targetRepsMax) reps"
        if exercise.isBodyweight {
            return "\(exercise.targetSets) × \(reps)"
        }
        if let weight = exercise.targetWeightKg {
            return "\(exercise.targetSets) × \(reps) · \(formattedWeight(weight))"
        }
        return "\(exercise.targetSets) × \(reps)"
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(spacing: 12) {
            Text("No active session — start one on your phone")
                .font(.headline)
                .multilineTextAlignment(.center)
            Button("Check phone") {
                store.requestSession()
            }
            if !store.manager.isReachable {
                Text("Phone unreachable")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
    }

    // MARK: - Formatting

    private func formattedWeight(_ kg: Double) -> String {
        if kg.truncatingRemainder(dividingBy: 1) == 0 {
            return "\(Int(kg)) kg"
        }
        return String(format: "%.1f kg", kg)
    }
}
