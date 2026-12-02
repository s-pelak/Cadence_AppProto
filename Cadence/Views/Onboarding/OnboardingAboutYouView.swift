// OnboardingAboutYouView.swift
//
// "About you": name (the coach uses it), date of birth, sex, height,
// weight. Height: feet + inches for Imperial, cm for Metric, with LIVE
// conversion on unit swap — if the user types a height in one unit then
// taps the other, the value persists and converts, it is never cleared.
// Same live conversion for weight and every other unit-switched field.
// Units are selectable (Imperial default), stored metric underneath.
// Date of birth and Sex are stacked full-width, never overlapping.
// No red "Missing" shaming badges. One Save per form (the flow's
// Continue button is the save).

import SwiftUI

struct OnboardingAboutYouView: View {
    @Binding var draft: OnboardingDraft

    // Display values, kept in sync with the stored metric values.
    @State private var heightFeetText = ""
    @State private var heightInchesText = ""
    @State private var heightCmText = ""
    @State private var weightLbText = ""
    @State private var weightKgText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("About you")
                .font(.cadenceDisplay(size: 28))

            TextField("Name", text: $draft.name)
                .textFieldStyle(.roundedBorder)
                .textContentType(.name)
                .autocorrectionDisabled()

            // Units are selectable; Imperial is the default.
            Picker("Units", selection: $draft.unitsImperial) {
                Text("Imperial").tag(true)
                Text("Metric").tag(false)
            }
            .pickerStyle(.segmented)
            .onChange(of: draft.unitsImperial) { _, _ in
                // Live conversion: the stored metric value persists and the
                // display converts — nothing is cleared on swap.
                syncDisplayFromStored()
            }

            // Date of birth and Sex stacked full-width, never overlapping.
            VStack(alignment: .leading, spacing: 8) {
                Text("Date of birth")
                    .font(.system(size: 15, weight: .semibold))
                DatePicker(
                    "Date of birth",
                    selection: Binding(
                        get: { draft.dateOfBirth ?? Calendar.current.date(byAdding: .year, value: -30, to: Date()) ?? Date() },
                        set: { draft.dateOfBirth = $0 }
                    ),
                    in: ...Date(),
                    displayedComponents: .date
                )
                .labelsHidden()
                .datePickerStyle(.compact)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Sex")
                    .font(.system(size: 15, weight: .semibold))
                Picker("Sex", selection: $draft.sex) {
                    Text("Prefer not to say").tag("")
                    Text("Female").tag("Female")
                    Text("Male").tag("Male")
                    Text("Another identity").tag("Another identity")
                }
                .pickerStyle(.segmented)
            }

            heightSection
            weightSection

            Text("Stored metric underneath — switching units converts, never clears.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
        .onAppear(perform: syncDisplayFromStored)
    }

    // MARK: - Height

    private var heightSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Height")
                .font(.system(size: 15, weight: .semibold))
            if draft.unitsImperial {
                HStack(spacing: 12) {
                    HStack(spacing: 4) {
                        TextField("Feet", text: $heightFeetText)
                            .keyboardType(.numberPad)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 80)
                            .onChange(of: heightFeetText) { _, _ in storeHeightFromImperial() }
                        Text("ft").foregroundStyle(.secondary)
                    }
                    HStack(spacing: 4) {
                        TextField("Inches", text: $heightInchesText)
                            .keyboardType(.decimalPad)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 80)
                            .onChange(of: heightInchesText) { _, _ in storeHeightFromImperial() }
                        Text("in").foregroundStyle(.secondary)
                    }
                }
            } else {
                HStack(spacing: 4) {
                    TextField("Centimetres", text: $heightCmText)
                        .keyboardType(.decimalPad)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 120)
                        .onChange(of: heightCmText) { _, _ in storeHeightFromMetric() }
                    Text("cm").foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Weight

    private var weightSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Weight")
                .font(.system(size: 15, weight: .semibold))
            if draft.unitsImperial {
                HStack(spacing: 4) {
                    TextField("Pounds", text: $weightLbText)
                        .keyboardType(.decimalPad)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 120)
                        .onChange(of: weightLbText) { _, _ in storeWeightFromImperial() }
                    Text("lb").foregroundStyle(.secondary)
                }
            } else {
                HStack(spacing: 4) {
                    TextField("Kilograms", text: $weightKgText)
                        .keyboardType(.decimalPad)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 120)
                        .onChange(of: weightKgText) { _, _ in storeWeightFromMetric() }
                    Text("kg").foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Conversion (stored metric underneath)

    private func syncDisplayFromStored() {
        if let cm = draft.heightCm {
            heightCmText = formatted(cm)
            let totalInches = cm / 2.54
            heightFeetText = "\(Int(totalInches / 12))"
            heightInchesText = formatted(totalInches.truncatingRemainder(dividingBy: 12))
        }
        if let kg = draft.weightKg {
            weightKgText = formatted(kg)
            weightLbText = formatted(kg * 2.20462)
        }
    }

    private func storeHeightFromImperial() {
        let feet = Double(heightFeetText) ?? 0
        let inches = Double(heightInchesText) ?? 0
        guard feet > 0 || inches > 0 else { draft.heightCm = nil; return }
        draft.heightCm = (feet * 12 + inches) * 2.54
        heightCmText = formatted(draft.heightCm ?? 0)
    }

    private func storeHeightFromMetric() {
        guard let cm = Double(heightCmText), cm > 0 else { draft.heightCm = nil; return }
        draft.heightCm = cm
        let totalInches = cm / 2.54
        heightFeetText = "\(Int(totalInches / 12))"
        heightInchesText = formatted(totalInches.truncatingRemainder(dividingBy: 12))
    }

    private func storeWeightFromImperial() {
        guard let lb = Double(weightLbText), lb > 0 else { draft.weightKg = nil; return }
        draft.weightKg = lb / 2.20462
        weightKgText = formatted(draft.weightKg ?? 0)
    }

    private func storeWeightFromMetric() {
        guard let kg = Double(weightKgText), kg > 0 else { draft.weightKg = nil; return }
        draft.weightKg = kg
        weightLbText = formatted(kg * 2.20462)
    }

    private func formatted(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        if rounded.truncatingRemainder(dividingBy: 1) == 0 {
            return "\(Int(rounded))"
        }
        return "\(rounded)"
    }
}
