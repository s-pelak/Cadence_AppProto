// LogoBarsView.swift
//
// The approved Cadence logo: five vertical bars, different heights trending
// up (leftmost shorter, tallest close to the top), equal width, centred,
// bottom-justified, slate-to-teal gradient left to right, rounded outer
// corners top and bottom. Used on the onboarding welcome screen and in the
// building animation. Also renders the Coach tab icon (five thin solid
// lines, same positions/heights, round caps, same colours) as a UIImage.
//
// Animation rules (locked): on onboarding the bars dissolve/fade in from
// left to right; while the first week is building, the same dissolve loops
// (dissolve in, hold, soft fade, repeat). With Reduce Motion on, the bars
// show static — no dissolve, no loop.

import SwiftUI
import UIKit

/// The five logo-bar heights, as fractions of the available height,
/// trending up left to right. Locked proportions — do not redesign.
enum CadenceLogoBars {
    static let heights: [CGFloat] = [0.45, 0.60, 0.72, 0.86, 1.0]
}

/// Five logo bars as a SwiftUI view.
struct LogoBarsView: View {
    /// If true, loop the dissolve-in animation (building screen).
    var looping: Bool = false
    /// Height of the tallest bar.
    var height: CGFloat = 120

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed: [Bool] = Array(repeating: false, count: 5)
    @State private var fadeOut = false
    /// Generation counter: scheduled animation steps check it, and it is
    /// bumped on disappear so no step fires after the view goes away.
    @State private var animationGeneration = 0
    @State private var loopTimer: Timer? = nil

    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(0..<5, id: \.self) { index in
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.cadenceLogoGradient[index])
                    .frame(
                        width: barWidth,
                        height: height * CadenceLogoBars.heights[index]
                    )
                    .opacity(barOpacity(for: index))
            }
        }
        .frame(height: height, alignment: .bottom)
        .onAppear {
            animationGeneration += 1
            startAnimation(generation: animationGeneration)
        }
        .onDisappear {
            // Stop the building loop; scheduled steps check the
            // generation and no-op.
            animationGeneration += 1
            loopTimer?.invalidate()
            loopTimer = nil
        }
        .accessibilityHidden(true)
    }

    private var barWidth: CGFloat {
        // Bars fill the width well: five bars plus spacing in ~120pt.
        16
    }

    private func barOpacity(for index: Int) -> Double {
        if reduceMotion { return 1 }
        if looping { return fadeOut ? 0 : (revealed[index] ? 1 : 0) }
        return revealed[index] ? 1 : 0
    }

    private func startAnimation(generation: Int) {
        guard !reduceMotion else { return }
        // Dissolve in from left to right, one bar at a time.
        for index in 0..<5 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * 0.14) {
                guard generation == animationGeneration else { return }
                withAnimation(.easeIn(duration: 0.35)) {
                    revealed[index] = true
                }
            }
        }
        guard looping else { return }
        // Hold, soft fade, repeat. The timer is invalidated on disappear.
        let cycle: TimeInterval = 0.14 * 4 + 0.35 + 0.9 + 0.6
        loopTimer = Timer.scheduledTimer(withTimeInterval: cycle, repeats: true) { _ in
            guard generation == animationGeneration else { return }
            withAnimation(.easeOut(duration: 0.6)) { fadeOut = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                guard generation == animationGeneration else { return }
                revealed = Array(repeating: false, count: 5)
                fadeOut = false
                for index in 0..<5 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * 0.14) {
                        guard generation == animationGeneration else { return }
                        withAnimation(.easeIn(duration: 0.35)) {
                            revealed[index] = true
                        }
                    }
                }
            }
        }
    }
}

/// Renders the Coach tab icon — the same five bars as five thin solid lines
/// (not filled bars, not outlines), same positions/heights, bottom-justified,
/// round caps, each line in its slate-to-teal logo colour — as a UIImage so
/// it can be used in a TabView tab item. Rendered with `.alwaysOriginal`
/// so the tab bar does not re-tint it.
enum CadenceLogoImages {
    static func coachTabIcon(size: CGSize = CGSize(width: 30, height: 30)) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { context in
            let ctx = context.cgContext
            let count = 5
            let spacing: CGFloat = 3
            let lineWidth: CGFloat = 2.5
            let totalSpacing = spacing * CGFloat(count - 1)
            let slotWidth = (size.width - totalSpacing) / CGFloat(count)
            for index in 0..<count {
                let heightFraction = CadenceLogoBars.heights[index]
                let barHeight = size.height * 0.92 * heightFraction
                let x = CGFloat(index) * (slotWidth + spacing) + slotWidth / 2
                let yTop = size.height - barHeight - 1
                let yBottom = size.height - 1
                ctx.setStrokeColor(UIColor(Color.cadenceLogoGradient[index]).cgColor)
                ctx.setLineWidth(lineWidth)
                ctx.setLineCap(.round)
                ctx.move(to: CGPoint(x: x, y: yBottom))
                ctx.addLine(to: CGPoint(x: x, y: yTop))
                ctx.strokePath()
            }
        }
        return image.withRenderingMode(.alwaysOriginal)
    }
}

#Preview {
    VStack(spacing: 24) {
        LogoBarsView(height: 120)
        LogoBarsView(looping: true, height: 90)
    }
    .padding()
}
