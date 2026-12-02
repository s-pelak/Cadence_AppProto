// PinnedHeaderView.swift
//
// The one pinned header: page title + profile badge + sub-tabs, together,
// never scrolling away. Selecting a new section snaps back to the top
// (the owning tab view resets its scroll position on sub-tab change).
//
// Glass is used here (and on the tab bar / pinned bars) — never on cards.

import SwiftUI

/// Sub-tab descriptor for the pinned header's segmented control.
struct HeaderSubTab: Identifiable, Equatable {
    let id: String
    let title: String
}

/// The pinned header. `subTabs` is nil for tabs without sub-tabs (Coach).
struct PinnedHeaderView: View {
    let title: String
    let displayName: String
    var subTabs: [HeaderSubTab]? = nil
    @Binding var selectedSubTab: String?
    let onProfileTap: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .center) {
                Text(title)
                    .font(.system(size: 34, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer()
                profileBadge
            }
            if let subTabs, !subTabs.isEmpty {
                Picker("Section", selection: $selectedSubTab) {
                    ForEach(subTabs) { tab in
                        Text(tab.title).tag(Optional(tab.id))
                    }
                }
                .pickerStyle(.segmented)
            }
        }
        .padding(.horizontal, CadenceLayout.screenPadding)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(.ultraThinMaterial)
    }

    /// Profile badge: initials from the display name, or a person icon when
    /// no name is set yet. Tapping it opens Settings (Settings is not a tab).
    private var profileBadge: some View {
        Button(action: onProfileTap) {
            ZStack {
                Circle()
                    .fill(Color.cadenceAccent)
                    .frame(width: 36, height: 36)
                if let initials = Self.initials(for: displayName) {
                    Text(initials)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                } else {
                    Image(systemName: "person.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
        }
        .frame(width: 44, height: 44)
        .accessibilityLabel("Open Settings")
    }

    static func initials(for name: String) -> String? {
        let parts = name
            .split(separator: " ")
            .map(String.init)
            .filter { !$0.isEmpty }
        guard let first = parts.first else { return nil }
        if parts.count > 1, let last = parts.last {
            return String(first.prefix(1) + last.prefix(1)).uppercased()
        }
        return String(first.prefix(2)).uppercased()
    }
}
