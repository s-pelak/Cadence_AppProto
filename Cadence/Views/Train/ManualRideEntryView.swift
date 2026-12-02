// ManualRideEntryView.swift
//
// Manual ride entry: title, date/time, duration, distance, plus the three
// per-ride fields the spec collects on entry — RPE, pre-ride readiness /
// how the legs felt, and on-bike fueling (what, and how many grams of carbs).
// Fueling entries flow to Glucose, aligned by timestamp.
//
// The form emits a TrainManualRideDraft; the coordinator turns it into a Ride.
// No power or HR is entered here — those come only from a .fit file.

import SwiftUI

struct ManualRideEntryView: View {
    var onSave: (TrainManualRideDraft) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var startDate = Date()
    @State private var durationMinutes = 60
    @State private var distanceKm: Double? = nil
    @State private var hasDistance = false
    @State private var rpe: Int? = nil
    @State private var readinessNote = ""
    @State private var fuelingDescription = ""
    @State private var fuelingCarbs: Double? = nil
    @State private var hasFueling = false

    private var canSave: Bool { !title.trimmingCharacters(in: .whitespaces).isEmpty && durationMinutes > 0 }

    var body: some View {
        NavigationStack {
            Form {
                Section("Ride") {
                    TextField("Title", text: $title)
                    DatePicker("Start", selection: $startDate)
                    Stepper("Duration: \(durationMinutes) min", value: $durationMinutes, in: 1...600)
                    Toggle("Distance known", isOn: $hasDistance)
                    if hasDistance {
                        HStack {
                            Text("Distance")
                            Spacer()
                            TextField("km", value: $distanceKm, format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                            Text("km").foregroundStyle(.secondary)
                        }
                    }
                }

                Section("How it felt") {
                    Picker("RPE", selection: $rpe) {
                        Text("Not logged").tag(nil as Int?)
                        ForEach(1...10, id: \.self) { value in
                            Text("\(value)").tag(value as Int?)
                        }
                    }
                    TextField("Pre-ride readiness — how the legs felt", text: $readinessNote, axis: .vertical)
                }

                Section("On-bike fueling") {
                    Toggle("I fueled on the bike", isOn: $hasFueling)
                    if hasFueling {
                        TextField("What did you eat / drink?", text: $fuelingDescription)
                        HStack {
                            Text("Carbs")
                            Spacer()
                            TextField("g", value: $fuelingCarbs, format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                            Text("g").foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Log a ride")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(TrainManualRideDraft(
                            title: title.trimmingCharacters(in: .whitespaces),
                            startDate: startDate,
                            durationSec: durationMinutes * 60,
                            distanceKm: hasDistance ? distanceKm : nil,
                            rpe: rpe,
                            readinessNote: readinessNote,
                            fuelingDescription: fuelingDescription,
                            fuelingCarbsGrams: hasFueling ? fuelingCarbs : nil))
                    }
                    .disabled(!canSave)
                }
            }
        }
    }
}
