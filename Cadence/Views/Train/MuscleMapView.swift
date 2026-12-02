// MuscleMapView.swift
//
// Muscle map: the approved flat-vector figure, approximated with SwiftUI
// shapes (same figure, pose and background every time). Worked muscles
// highlight bright mint, graded by reps-equivalent; the rest stays dark
// slate. Session-driven only — NO cumulative map over time. The background
// matches the app background, never a blue panel.
//
// The coordinator resolves a StrengthSession's SessionExercise rows to
// muscle groups via the library and passes the per-group reps-equivalent in
// `worked`. Front and back views toggle; the figure is drawn from simple
// shapes (head, torso, arms, legs) positioned anatomically.

import SwiftUI

/// Per-group work for one session, graded by reps-equivalent volume.
struct TrainMuscleMapData {
    var worked: [TrainMuscleGroup: Double] = [:]

    /// Resolves a logged session to per-group reps-equivalent. The mapping
    /// from a session exercise to the library runs on the exercise id as
    /// stored (definition id or name). Sets with no logged reps count as one
    /// completed set's worth of work only when marked done. Unknown
    /// exercises are skipped rather than guessed, so the map never invents
    /// work — an unmapped session shows all-rest with its caption.
    static func from(session: StrengthSession, library: [TrainExercise] = ExerciseLibrary.all) -> TrainMuscleMapData {
        var data = TrainMuscleMapData()
        let byId = Dictionary(uniqueKeysWithValues: library.map { ($0.id, $0) })
        for sessionExercise in session.exercises {
            let key = String(describing: sessionExercise.exerciseId)
            guard let definition = byId[key] ?? library.first(where: { $0.name == key }) else { continue }
            let repsEquivalent = sessionExercise.sets.reduce(0.0) { total, set in
                if let reps = set.reps { return total + Double(reps) }
                return total + (set.isDone ? 1 : 0)
            }
            data.worked[definition.muscleGroup, default: 0] += repsEquivalent
        }
        return data
    }

    /// Builds map data from already-resolved per-group volumes.
    static func fromGroups(_ groups: [TrainMuscleGroup: Double]) -> TrainMuscleMapData {
        TrainMuscleMapData(worked: groups)
    }
}

struct MuscleMapView: View {
    var worked: TrainMuscleMapData
    @State private var showingBack = false

    /// Mint intensity graded by reps-equivalent: more work = brighter.
    private func color(for group: TrainMuscleGroup) -> Color {
        guard let volume = worked.worked[group], volume > 0 else {
            return TrainFuelStyle.muscleRest
        }
        // Grade 0...1 across a typical session volume (up to ~60 reps-equiv).
        let intensity = min(1.0, volume / 60.0)
        return TrainFuelStyle.muscleWorked.opacity(0.45 + 0.55 * intensity)
    }

    var body: some View {
        VStack(spacing: 8) {
            Picker("View", selection: $showingBack) {
                Text("Front").tag(false)
                Text("Back").tag(true)
            }
            .pickerStyle(.segmented)
            .frame(width: 200)

            // Flat-vector figure, drawn from shapes on the app background.
            ZStack {
                // Head.
                Circle()
                    .fill(TrainFuelStyle.muscleRest)
                    .frame(width: 44, height: 44)
                    .offset(y: -118)
                // Torso: chest (front) / back+lats (back).
                RoundedRectangle(cornerRadius: 18)
                    .fill(color(for: showingBack ? .backLats : .chest))
                    .frame(width: 92, height: 96)
                    .offset(y: -52)
                // Shoulders / arms.
                Capsule()
                    .fill(color(for: .armsShoulders))
                    .frame(width: 22, height: 96)
                    .offset(x: -62, y: -52)
                Capsule()
                    .fill(color(for: .armsShoulders))
                    .frame(width: 22, height: 96)
                    .offset(x: 62, y: -52)
                // Core.
                RoundedRectangle(cornerRadius: 12)
                    .fill(color(for: .core))
                    .frame(width: 76, height: 44)
                    .offset(y: 18)
                // Legs.
                Capsule()
                    .fill(color(for: .legs))
                    .frame(width: 30, height: 96)
                    .offset(x: -24, y: 88)
                Capsule()
                    .fill(color(for: .legs))
                    .frame(width: 30, height: 96)
                    .offset(x: 24, y: 88)
            }
            .frame(height: 280)
            .frame(maxWidth: .infinity)
            .background(Color.clear) // matches the app background — never a panel

            HStack(spacing: 16) {
                Label("Worked", systemImage: "circle.fill")
                    .foregroundStyle(TrainFuelStyle.muscleWorked)
                Label("Rest", systemImage: "circle.fill")
                    .foregroundStyle(TrainFuelStyle.muscleRest)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
}
