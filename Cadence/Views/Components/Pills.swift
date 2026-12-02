// Pills.swift
//
// Pills: justified, evenly spaced, consistent padding/alignment. A pill
// with no colour gets a grey background, not an outline.
//
// Locked rule: pills appear ONLY on collapsed cards as a summary, or as
// status / attention flags — never restating expanded-card content.

import SwiftUI

/// Data for one pill. `color` is nil for a plain grey pill.
struct CadencePillData: Identifiable, Equatable {
    let id = UUID()
    let text: String
    var color: Color? = nil

    init(_ text: String, color: Color? = nil) {
        self.text = text
        self.color = color
    }
}

/// A single pill. Text stays on one line; the pill shrinks to fit.
struct CadencePill: View {
    let data: CadencePillData

    var body: some View {
        Text(data.text)
            .font(.system(size: 12, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(pillBackground)
            .foregroundStyle(pillForeground)
            .clipShape(Capsule())
            .accessibilityLabel(data.text)
    }

    private var pillBackground: Color {
        if let color = data.color {
            return color.opacity(0.18)
        }
        // A pill with no colour gets a grey background, not an outline.
        return Color(.systemGray5)
    }

    private var pillForeground: Color {
        if let color = data.color {
            return color
        }
        return Color.primary
    }
}

/// A row of pills, evenly spaced and wrapping cleanly at phone width.
struct PillRow: View {
    let pills: [CadencePillData]

    var body: some View {
        // Flexible wrapping layout: pills flow onto the next line instead of
        // clipping at 390px.
        FlowLayout(spacing: 6) {
            ForEach(pills) { pill in
                CadencePill(data: pill)
            }
        }
    }
}

/// Minimal flow layout for pill rows (wraps to the next line).
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: .unspecified)
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 12) {
        PillRow(pills: [
            CadencePillData("Synced", color: .green),
            CadencePillData("Base · Week 2 of 3"),
            CadencePillData("Needs attention", color: .orange),
        ])
    }
    .padding()
}
