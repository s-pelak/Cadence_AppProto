// FormControls.swift
//
// Shared form controls used by onboarding and Settings.
//
// - MinMaxStepperRow: training-load ranges are set with min/max STEPPERS
//   (- / +), never a dual-thumb slider.
// - ChipField: multi-value fields use tap-to-add removable chips, never a
//   comma-separated text field (a numeric keyboard has no comma key).
// - WeekdayPicker: tap days of the week (soft preference / can't-train days).
// - GentleWarning: a one-line, non-blocking warning on risky inputs.

import SwiftUI

/// A min/max range set with two steppers (- / +). The min can never exceed
/// the max, and the max can never drop below the min.
struct MinMaxStepperRow: View {
    let title: String
    let unit: String
    @Binding var minValue: Int
    @Binding var maxValue: Int
    var range: ClosedRange<Int> = 0...7

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
            HStack(spacing: 16) {
                stepper(label: "Min", value: $minValue, limit: range.lowerBound...maxValue)
                stepper(label: "Max", value: $maxValue, limit: minValue...range.upperBound)
                Spacer()
                Text(unit)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func stepper(label: String, value: Binding<Int>, limit: ClosedRange<Int>) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            Button(action: { if value.wrappedValue > limit.lowerBound { value.wrappedValue -= 1 } }) {
                Image(systemName: "minus")
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.bordered)
            .disabled(value.wrappedValue <= limit.lowerBound)
            .accessibilityLabel("Decrease \(label.lowercased()) \(title)")
            Text("\(value.wrappedValue)")
                .font(.cadenceNumber(size: 20))
                .frame(minWidth: 28)
            Button(action: { if value.wrappedValue < limit.upperBound { value.wrappedValue += 1 } }) {
                Image(systemName: "plus")
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.bordered)
            .disabled(value.wrappedValue >= limit.upperBound)
            .accessibilityLabel("Increase \(label.lowercased()) \(title)")
        }
    }
}

/// A single numeric stepper (- / +) with a label.
struct CadenceStepperRow: View {
    let title: String
    let unit: String
    @Binding var value: Int
    var range: ClosedRange<Int> = 0...20

    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
            Spacer()
            Button(action: { if value > range.lowerBound { value -= 1 } }) {
                Image(systemName: "minus")
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.bordered)
            .disabled(value <= range.lowerBound)
            Text("\(value)")
                .font(.cadenceNumber(size: 20))
                .frame(minWidth: 28)
            Button(action: { if value < range.upperBound { value += 1 } }) {
                Image(systemName: "plus")
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.bordered)
            .disabled(value >= range.upperBound)
            if !unit.isEmpty {
                Text(unit)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Tap-to-add removable chips for multi-value fields. Type one value,
/// tap Add — no commas needed. Tap x on a chip to remove it.
struct ChipField: View {
    let title: String
    let placeholder: String
    @Binding var values: [String]
    var suggestions: [String] = []

    @State private var draft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))

            if !values.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(values, id: \.self) { value in
                        HStack(spacing: 4) {
                            Text(value)
                                .font(.system(size: 13, weight: .medium))
                            Button(action: { values.removeAll { $0 == value } }) {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10, weight: .bold))
                                    .frame(width: 24, height: 24)
                            }
                            .accessibilityLabel("Remove \(value)")
                        }
                        .padding(.leading, 10)
                        .padding(.trailing, 4)
                        .padding(.vertical, 5)
                        .background(Color(.systemGray5))
                        .clipShape(Capsule())
                    }
                }
            }

            HStack(spacing: 8) {
                TextField(placeholder, text: $draft)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.done)
                    .onSubmit(addDraft)
                Button("Add") { addDraft() }
                    .buttonStyle(.borderedProminent)
                    .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            if !suggestions.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(suggestions.filter { !values.contains($0) }, id: \.self) { suggestion in
                        Button(suggestion) {
                            values.append(suggestion)
                        }
                        .font(.system(size: 13, weight: .medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.cadenceAccent.opacity(0.12))
                        .foregroundStyle(Color.cadenceAccent)
                        .clipShape(Capsule())
                    }
                }
            }
        }
    }

    private func addDraft() {
        let cleaned = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, !values.contains(cleaned) else { return }
        values.append(cleaned)
        draft = ""
    }
}

/// Tap days of the week. Used for soft preferred days and for hard
/// can't-train days. Selected days get the accent fill.
struct WeekdayPicker: View {
    /// Weekdays as Calendar weekday numbers (1 = Sunday ... 7 = Saturday).
    @Binding var selected: Set<Int>
    var accent: Color = Color.cadenceAccent

    private let days: [(number: Int, label: String)] = [
        (2, "Mon"), (3, "Tue"), (4, "Wed"), (5, "Thu"), (6, "Fri"), (7, "Sat"), (1, "Sun"),
    ]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(days, id: \.number) { day in
                let isSelected = selected.contains(day.number)
                Button(day.label) {
                    if isSelected {
                        selected.remove(day.number)
                    } else {
                        selected.insert(day.number)
                    }
                }
                .font(.system(size: 13, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(isSelected ? accent : Color(.systemGray5))
                .foregroundStyle(isSelected ? .white : .primary)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityLabel("\(day.label), \(isSelected ? "selected" : "not selected")")
            }
        }
    }
}

/// A gentle one-line warning on a risky input. Never blocking, never a
/// lecture — one line, fired on input and re-fired on change.
struct GentleWarning: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 13))
            Text(text)
                .font(.system(size: 13))
        }
        .foregroundStyle(.orange)
        .accessibilityLabel("Note: \(text)")
    }
}
