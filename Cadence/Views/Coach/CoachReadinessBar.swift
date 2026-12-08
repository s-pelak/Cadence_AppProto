// CoachReadinessBar.swift
//
// The readiness bar, drawn on a band scale of five EQUAL fifths — Poor,
// Low, Moderate, High, Prime each get exactly one fifth of the bar width,
// and each label is centred under its own fifth. The bar fill is the SOLID
// colour of the band the score lands in, never a gradient.
//
// Known reference-build bug, fixed here: "Prime" clipped ~9px and
// "95–100" clipped ~11px at 390px. The fix: labels live in equal fifths
// with two short lines (band name, then range) at 11pt/10pt, each centred
// in its own fifth, so Prime / 95–100 fits fully inside the phone width.

import SwiftUI

struct CoachReadinessBar: View {
    /// Score 1-100, or nil when there is not enough data.
    let score: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let score {
                let band = ReadinessBand.band(forScore: score)
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color(.systemGray5))
                            .frame(height: 10)
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color(hex: band.colorHex))
                            .frame(width: geometry.size.width * CGFloat(score) / 100, height: 10)
                    }
                }
                .frame(height: 10)
                .accessibilityLabel("Readiness \(score), \(band.rawValue)")

                // Five equal fifths; each label centred under its own fifth.
                HStack(spacing: 0) {
                    ForEach(ReadinessBand.allCases, id: \.self) { band in
                        VStack(spacing: 1) {
                            Text(band.rawValue)
                                .font(.system(size: 11, weight: .semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Text(band.rangeText)
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity)
                        // The active band's label picks up its colour; the
                        // others stay neutral text.
                        .foregroundStyle(
                            scoreBand == band ? Color(hex: band.colorHex) : Color.primary
                        )
                    }
                }
            } else {
                // Honest empty state — never a default score.
                Text("Not enough data yet")
                    .font(.system(size: 15, weight: .semibold))
                Text("Log sleep, HRV, or a workout and readiness will appear here.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var scoreBand: ReadinessBand? {
        guard let score else { return nil }
        return ReadinessBand.band(forScore: score)
    }
}

#Preview {
    VStack(spacing: 20) {
        CoachReadinessBar(score: 69)
        CoachReadinessBar(score: 97)
        CoachReadinessBar(score: nil)
    }
    .padding()
}
