// SetLoggingView.swift
//
// One exercise, one set: pick the exercise, adjust reps and weight, set
// RPE, then tap the big checkmark to complete the set.
//
// Rules from the phone's strength logger, applied here:
// - Weight snaps to owned equipment only. The weight stepper steps through
//   the owned-weight list the phone sent in the snapshot — it never offers
//   an arbitrary weight, and never a weight the user does not own. At the
//   top of the rack the weight stays put (progress with reps / tempo
//   instead); bodyweight exercises show "Bodyweight" and no weight stepper.
// - Target vs actual is shown on every row: the coach's target first, the
//   draft actual underneath it, so the user can see what was prescribed
//   against what they are about to log.
// - Completing the set sends the log to the phone immediately and starts
//   the rest timer (see WatchSessionStore / RestTimerView).

import SwiftUI

struct SetLoggingView: View {

    let exerciseId: String

    @EnvironmentObject private var store: WatchSessionStore

    var body: some View {
        Group {
            if let exercise = exercise {
                loggingForm(exercise)
            } else {
                Text("Exercise not found in this session.")
                    .multilineTextAlignment(.center)
                    .padding()
            }
        }
        .navigationTitle(exercise?.name ?? "Log set")
        .onAppear {
            store.selectExercise(id: exerciseId)
        }
    }

    private var exercise: WatchMessage.WatchExercise? {
        store.snapshot?.exercises.first(where: { $0.id == exerciseId })
            ?? store.currentExercise
    }

    // MARK: - Form

    private func loggingForm(_ exercise: WatchMessage.WatchExercise) -> some View {
        List {
            // Exercise picker: switch exercises without going back.
            Section("Exercise") {
                Picker("Exercise", selection: exercisePickerBinding) {
                    ForEach(store.snapshot?.exercises ?? [], id: \.id) { item in
                        Text(item.name).tag(item.id as String?)
                    }
                }
            }

            Section("Target vs actual") {
                targetRow(exercise)
                actualRow(exercise)
            }

            Section("Reps") {
                Stepper(value: repsBinding, in: 0...100) {
                    Text("\(store.draftReps) reps")
                }
            }

            if !exercise.isBodyweight {
                Section("Weight") {
                    weightStepper(exercise)
                    Text("Snaps to weights you own.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Section("Weight") {
                    Text("Bodyweight")
                }
            }

            Section("Effort (RPE)") {
                Stepper(value: rpeBinding, in: 1...10) {
                    if let rpe = store.draftRPE {
                        Text("RPE \(rpe)")
                    } else {
                        Text("RPE — not set")
                    }
                }
                Text("1 = very easy, 10 = maximal. Never to failure.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                completeSetButton(exercise)
            }

            if store.restState != nil {
                Section("Rest") {
                    RestTimerView()
                }
            }
        }
    }

    // MARK: - Rows

    private func targetRow(_ exercise: WatchMessage.WatchExercise) -> some View {
        HStack {
            Text("Target")
            Spacer()
            Text(targetText(for: exercise))
                .foregroundStyle(.secondary)
        }
    }

    private func actualRow(_ exercise: WatchMessage.WatchExercise) -> some View {
        HStack {
            Text("This set")
            Spacer()
            Text(actualText(for: exercise))
        }
    }

    private func targetText(for exercise: WatchMessage.WatchExercise) -> String {
        let reps = exercise.targetRepsMin == exercise.targetRepsMax
            ? "\(exercise.targetRepsMin)"
            : "\(exercise.targetRepsMin)–\(exercise.targetRepsMax)"
        let setNumber = exercise.completedSets + 1
        if exercise.isBodyweight {
            return "Set \(setNumber): \(reps) reps"
        }
        if let weight = exercise.targetWeightKg {
            return "Set \(setNumber): \(reps) reps · \(formattedWeight(weight))"
        }
        return "Set \(setNumber): \(reps) reps"
    }

    private func actualText(for exercise: WatchMessage.WatchExercise) -> String {
        if exercise.isBodyweight {
            return "\(store.draftReps) reps"
        }
        if let weight = store.draftWeightKg {
            return "\(store.draftReps) reps · \(formattedWeight(weight))"
        }
        return "\(store.draftReps) reps"
    }

    // MARK: - Steppers

    private var exercisePickerBinding: Binding<String?> {
        Binding(
            get: { store.selectedExerciseId },
            set: { newId in
                if let newId { store.selectExercise(id: newId) }
            }
        )
    }

    private var repsBinding: Binding<Int> {
        Binding(
            get: { store.draftReps },
            set: { store.draftReps = max(0, $0) }
        )
    }

    private var rpeBinding: Binding<Int> {
        Binding(
            get: { store.draftRPE ?? 7 },
            set: { store.draftRPE = min(10, max(1, $0)) }
        )
    }

    /// Weight stepper that moves through the owned-weight list only.
    /// A plain numeric stepper would offer weights the user does not own;
    /// this one cannot.
    private func weightStepper(_ exercise: WatchMessage.WatchExercise) -> some View {
        let owned = store.ownedWeights(for: exercise)
        return VStack(spacing: 4) {
            HStack {
                Button {
                    store.stepWeight(up: false)
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.title2)
                }
                .buttonStyle(.plain)
                .disabled(owned.isEmpty)

                Spacer()

                if let weight = store.draftWeightKg {
                    Text(formattedWeight(weight))
                        .font(.title3)
                        .fontWeight(.semibold)
                } else {
                    Text("—")
                        .font(.title3)
                }

                Spacer()

                Button {
                    store.stepWeight(up: true)
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                }
                .buttonStyle(.plain)
                .disabled(owned.isEmpty)
            }
            if let weight = store.draftWeightKg, weight == owned.last, owned.count > 1 {
                Text("Top of your rack — progress with reps / tempo instead.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    // MARK: - Complete set

    private func completeSetButton(_ exercise: WatchMessage.WatchExercise) -> some View {
        Button {
            store.completeCurrentSet()
        } label: {
            HStack {
                Spacer()
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 44))
                Text("Done — set \(exercise.completedSets + 1)")
                    .font(.headline)
                Spacer()
            }
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.accentColor)
    }

    // MARK: - Formatting

    private func formattedWeight(_ kg: Double) -> String {
        if kg.truncatingRemainder(dividingBy: 1) == 0 {
            return "\(Int(kg)) kg"
        }
        return String(format: "%.1f kg", kg)
    }
}
