// DesignTokens.swift
//
// Shared design tokens for Cadence (Fitness Tracker v3).
//
// What this file owns:
// - The locked accent teal (#0E7C86) and the sport / readiness colour systems.
// - Typography: Archivo for display and numbers (via Font.custom, which falls
//   back to the system font automatically when the font files are absent),
//   system sans for body text.
// - Layout tokens: screen padding, card padding, corner radius, spacing.
// - Small shared primitives: HeroNumber (large bold value + smaller dimmer
//   unit), CadenceCard (flat solid-grey card — glass is reserved for the tab
//   bar, the pinned header, and pinned bars only, never cards).
//
// FONT NOTE: Archivo font files must be added to the app bundle (target
// membership + Info.plist UIAppFonts) before Archivo renders. Until then
// Font.custom("Archivo", ...) falls back to the system font at runtime, so
// nothing breaks — display type simply renders in SF. Do not ship a public
// build on the fallback without adding the files.
//
// COLOUR NOTE: the readiness hex values below are PROPOSED starting values
// (the spec locks the colour *names* and relationships, not the hexes).
// The accent teal #0E7C86 is locked. The slate gradient start is UNDECIDED
// in the spec; the value below is a proposal, not a decision.

import SwiftUI

// MARK: - Colour

extension Color {
    /// Initialise from a 0xRRGGBB hex value.
    init(hex: UInt32, opacity: Double = 1.0) {
        let red = Double((hex >> 16) & 0xFF) / 255.0
        let green = Double((hex >> 8) & 0xFF) / 255.0
        let blue = Double(hex & 0xFF) / 255.0
        self.init(red: red, green: green, blue: blue, opacity: opacity)
    }

    // MARK: Brand

    /// Locked app accent teal.
    static let cadenceAccent = Color(hex: 0x0E7C86)

    /// PROPOSED slate start of the logo gradient (slate -> teal, left to right).
    /// The spec leaves the exact slate hex UNDECIDED; this is a starting value.
    static let cadenceSlate = Color(hex: 0x475569)

    /// The five logo-bar gradient steps, slate -> teal, left to right.
    static let cadenceLogoGradient: [Color] = [
        Color(hex: 0x475569),
        Color(hex: 0x3B6B74),
        Color(hex: 0x2B7A80),
        Color(hex: 0x1B7D84),
        Color(hex: 0x0E7C86),
    ]

    // MARK: Sport colours (locked — used consistently everywhere)

    /// Cycling: sky blue.
    static let sportCycling = Color(hex: 0x38BDF8)
    /// Running: green.
    static let sportRunning = Color(hex: 0x22C55E)
    /// Swimming: violet.
    static let sportSwimming = Color(hex: 0x8B5CF6)
    /// Strength: orange.
    static let sportStrength = Color(hex: 0xF97316)

    // MARK: Readiness colours (locked mapping; hex values PROPOSED)

    /// Poor (1-24): red.
    static let readinessPoor = Color(hex: 0xEF4444)
    /// Low (25-49): orange.
    static let readinessLow = Color(hex: 0xF97316)
    /// Moderate (50-74): yellow.
    static let readinessModerate = Color(hex: 0xEAB308)
    /// High (75-94): green.
    static let readinessHigh = Color(hex: 0x22C55E)
    /// Prime (95-100): blue.
    static let readinessPrime = Color(hex: 0x3B82F6)

    // MARK: Surfaces

    /// Flat solid-grey card surface. Cards are flat solid grey; glass is used
    /// only on the tab bar, the pinned header, and pinned bars.
    static var cadenceCardBackground: Color { Color(.secondarySystemBackground) }

    /// App background (system).
    static var cadenceBackground: Color { Color(.systemBackground) }
}

// MARK: - Typography

extension Font {
    /// Display type in Archivo, falling back to the system font when the
    /// Archivo files are not in the bundle. Scales with Dynamic Type.
    static func cadenceDisplay(size: CGFloat, weight: Font.Weight = .bold) -> Font {
        Font.custom("Archivo", size: size, relativeTo: .title).weight(weight)
    }

    /// Numbers in Archivo (same fallback behaviour as display type).
    static func cadenceNumber(size: CGFloat, weight: Font.Weight = .bold) -> Font {
        Font.custom("Archivo", size: size, relativeTo: .body).weight(weight)
    }
}

// MARK: - Layout tokens

/// Spacing / radius tokens. Values are the style guide's PROPOSED set
/// (16pt screen padding, 16pt card padding, 12-16pt card gaps) until signed off.
enum CadenceLayout {
    /// Screen edge padding.
    static let screenPadding: CGFloat = 16
    /// Padding inside a card.
    static let cardPadding: CGFloat = 16
    /// Gap between cards.
    static let cardSpacing: CGFloat = 12
    /// Corner radius for cards.
    static let cardRadius: CGFloat = 20
    /// Corner radius for pills (fully rounded).
    static let pillRadius: CGFloat = 999
    /// Minimum touch target.
    static let minTouchTarget: CGFloat = 44
}

// MARK: - Hero number

/// A number is the hero: the value is large and bold, the unit is smaller
/// and dimmer. Power-to-weight is always in watts per kilogram.
struct HeroNumber: View {
    let value: String
    let unit: String
    var size: CGFloat = 34

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value)
                .font(.cadenceNumber(size: size))
            Text(unit)
                .font(.system(size: size * 0.6, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(value) \(unit)")
    }
}

// MARK: - Card

/// Flat solid-grey card. Glass is never used on cards.
struct CadenceCard<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(CadenceLayout.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.cadenceCardBackground)
            .clipShape(RoundedRectangle(cornerRadius: CadenceLayout.cardRadius, style: .continuous))
    }
}

/// Card headline style: bold, one line where possible.
struct CadenceCardTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 20, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.85)
    }
}
