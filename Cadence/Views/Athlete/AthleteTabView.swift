// AthleteTabView.swift
//
// Athlete tab root: exactly three sub-tabs — Activity History |
// Progress | Awards. Learn lives in Settings, not here. Data is
// passed in by the parent (wired from the store); this view owns
// only the selected sub-tab.

import SwiftUI

struct AthleteTabView: View {
    enum SubTab: String, CaseIterable {
        case history = "Activity History"
        case progress = "Progress"
        case awards = "Awards"
    }

    let inputs: AthleteProgressInputs
    let events: [RaceEvent]

    @State private var subTab: SubTab = .history

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Athlete", selection: $subTab) {
                    ForEach(SubTab.allCases, id: \.self) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 8)

                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        switch subTab {
                        case .history:
                            AthleteActivityHistoryView(
                                rides: inputs.rides,
                                strengthSessions: inputs.strengthSessions
                            )
                        case .progress:
                            AthleteProgressView(inputs: inputs)
                        case .awards:
                            AthleteAwardsView(inputs: inputs, events: events)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
            }
            .navigationTitle("Athlete")
            .navigationBarTitleDisplayMode(.large)
        }
    }
}
