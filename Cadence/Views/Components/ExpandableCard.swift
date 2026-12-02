// ExpandableCard.swift
//
// One reusable expandable card template, used for every stat card (Athlete
// and anywhere else a headline + graph collapses to details).
//
// Collapsed: headline number + graph only, details hidden. Tap the card or
// the small chevron in the corner to expand IN PLACE — the card grows, no
// open-then-back-button navigation. Tap again to shrink. Expanded: bigger
// content area, more stats. Collapsed/open state persists per card, per
// user, across launches (via AppStorage keyed by the card id).
//
// Pills on the collapsed card carry the summary / status flags only — they
// never restate expanded-card content (see Pills.swift).

import SwiftUI

struct ExpandableCard<Header: View, Collapsed: View, Expanded: View>: View {
    /// Stable id used to persist the collapsed/open state.
    let id: String
    let header: Header
    let collapsed: Collapsed
    let expanded: Expanded

    @AppStorage private var isExpandedStorage: Bool

    init(
        id: String,
        @ViewBuilder header: () -> Header,
        @ViewBuilder collapsed: () -> Collapsed,
        @ViewBuilder expanded: () -> Expanded
    ) {
        self.id = id
        self.header = header()
        self.collapsed = collapsed()
        self.expanded = expanded()
        // AppStorage key is derived from the card id so each card persists
        // its own state independently.
        self._isExpandedStorage = AppStorage(wrappedValue: false, "cadence.cardExpanded.\(id)")
    }

    var body: some View {
        CadenceCard {
            VStack(alignment: .leading, spacing: 8) {
                Button(action: toggle) {
                    HStack(alignment: .top) {
                        header
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(isExpandedStorage ? 180 : 0))
                            .frame(width: 44, height: 44, alignment: .topTrailing)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isExpandedStorage ? "Collapse" : "Expand")

                collapsed

                if isExpandedStorage {
                    Divider()
                    expanded
                }
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: isExpandedStorage)
    }

    private func toggle() {
        isExpandedStorage.toggle()
    }
}

/// Simpler expandable card for a titled section with a headline value and
/// an optional pill row on the collapsed card.
struct ExpandableStatCard<Collapsed: View, Expanded: View>: View {
    let id: String
    let title: String
    let headline: String
    let unit: String
    var pills: [CadencePillData] = []
    let collapsed: Collapsed
    let expanded: Expanded

    init(
        id: String,
        title: String,
        headline: String,
        unit: String,
        pills: [CadencePillData] = [],
        @ViewBuilder collapsed: () -> Collapsed,
        @ViewBuilder expanded: () -> Expanded
    ) {
        self.id = id
        self.title = title
        self.headline = headline
        self.unit = unit
        self.pills = pills
        self.collapsed = collapsed()
        self.expanded = expanded()
    }

    var body: some View {
        ExpandableCard(id: id) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)
                HeroNumber(value: headline, unit: unit, size: 34)
                if !pills.isEmpty {
                    PillRow(pills: pills)
                        .padding(.top, 4)
                }
            }
        } collapsed: {
            collapsed
        } expanded: {
            expanded
        }
    }
}
