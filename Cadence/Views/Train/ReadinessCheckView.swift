// ReadinessCheckView.swift
//
// Readiness check: sliders for Sleep / Energy / Soreness / Mood — kept
// exactly as sliders. Do not replace them with a wedge/fan graphic or an
// effort dial; that idea was tried and rejected.
//
// The check is collected per workout (strength logger, ride entry) and shown
// in debriefs. It never feeds a composite score on its own — there is no
// numeric readiness formula in the original spec.

import SwiftUI

/// One readiness check: four 0–10 sliders.
struct TrainReadinessCheck {
    var sleep: Int = 5
    var energy: Int = 5
    var soreness: Int = 5
    var mood: Int = 5

    var summary: String {
        "Sleep \(sleep)/10 · Energy \(energy)/10 · Soreness \(soreness)/10 · Mood \(mood)/10"
    }
}

struct ReadinessCheckView: View {
    @Binding var check: TrainReadinessCheck

    var body: some View {
        VStack(spacing: 12) {
            TrainReadinessSlider(label: "Sleep", value: $check.sleep)
            TrainReadinessSlider(label: "Energy", value: $check.energy)
            TrainReadinessSlider(label: "Soreness", value: $check.soreness)
            TrainReadinessSlider(label: "Mood", value: $check.mood)
        }
    }
}

struct TrainReadinessSlider: View {
    let label: String
    @Binding var value: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(label).font(.subheadline)
                Spacer()
                Text("\(value) / 10").font(.subheadline).foregroundStyle(.secondary)
            }
            Slider(value: Binding(
                get: { Double(value) },
                set: { value = Int($0.rounded()) }
            ), in: 0...10, step: 1)
        }
    }
}
