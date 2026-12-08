// TrainFuelStyle.swift
//
// Shared view-layer styling and small helpers for the Train and Fuel tabs.
// This file intentionally does NOT redefine DesignTokens (owned by another
// builder). It holds only the literal values these two tabs need today:
// the locked accent teal #0E7C86, the locked sport colours (cycling sky
// blue, strength orange), and the muscle-map mint/slate. When DesignTokens
// lands, point these at it and delete this file's colour literals.
// No personal data, no seeded values, no network calls in this file.

import SwiftUI
import UniformTypeIdentifiers

/// View-layer palette + formatting helpers shared by Train and Fuel views.
enum TrainFuelStyle {
    /// Locked accent teal.
    static let accent = Color(red: 0x0E / 255, green: 0x7C / 255, blue: 0x86 / 255)
    /// Cycling sport colour (locked: sky blue).
    static let cycling = Color(red: 0x38 / 255, green: 0xB6 / 255, blue: 0xFF / 255)
    /// Strength sport colour (locked: orange).
    static let strength = Color.orange
    /// Muscle-map worked-muscle highlight (locked: bright mint).
    static let muscleWorked = Color(red: 0x2E / 255, green: 0xE6 / 255, blue: 0xA8 / 255)
    /// Muscle-map resting muscle (locked: dark slate).
    static let muscleRest = Color(red: 0x2E / 255, green: 0x3A / 255, blue: 0x4A / 255)
    /// Zone colours for power-vs-time charts (zone 1...6).
    static func zoneColor(zone: Int) -> Color {
        switch zone {
        case 1: return .gray
        case 2: return .blue
        case 3: return .green
        case 4: return .yellow
        case 5: return .orange
        default: return .red
        }
    }
    /// Power zone (1...6) for a watt value against an FTP, using the spec's
    /// reference %FTP bands (Z2 ~56-75%, tempo ~76-90%, sweet spot ~88-94%,
    /// threshold ~91-105%, VO2max ~106-120%). Canonical zones are owned by
    /// ZoneCalculator; this mirrors the spec bands for chart colouring only.
    static func zone(forWatts watts: Double, ftp: Double?) -> Int {
        guard let ftp, ftp > 0 else { return 1 }
        let ratio = watts / ftp
        switch ratio {
        case ..<0.55: return 1
        case ..<0.76: return 2
        case ..<0.88: return 3
        case ..<0.91: return 4
        case ..<1.06: return 5
        default: return 6
        }
    }
}

/// Writes shareable file data to a temporary URL so ShareLink can hand it to
/// the system share sheet (Save to Files / AirDrop). The caller owns the
/// filename; nothing here claims the file was saved anywhere.
enum TrainFuelFileWriter {
    static func tempFileURL(fileName: String, data: Data) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}

/// Small display formatters. Units are stored metric underneath; display
/// conversion happens at the call site from the user's unit preference.
enum TrainFuelFormat {
    /// "1:42:10" or "55:00".
    static func duration(seconds: Int) -> String {
        let h = seconds / 3600
        let m = (seconds % 3600) / 60
        let s = seconds % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%d:%02d", m, s)
    }

    /// "42.6 km" / "26.5 mi" from stored kilometres.
    static func distance(kilometres: Double, useMetric: Bool) -> String {
        if useMetric { return String(format: "%.1f km", kilometres) }
        return String(format: "%.1f mi", kilometres * 0.621371)
    }

    /// Short date, e.g. "Nov 24".
    static func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day())
    }

    /// Date + short time, e.g. "Nov 24, 10:07 AM".
    static func shortDateTime(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }
}

/// A small labelled value: big bold number, small dim unit (style-guide rule:
/// units are never rendered at the same size/weight as the value).
struct TrainFuelHeroValue: View {
    let value: String
    let unit: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(value).font(.system(size: 34, weight: .bold))
            Text(unit).font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// Honest empty state used everywhere a metric or list has no data yet.
/// Never invents a value to fill the space.
struct TrainFuelEmptyState: View {
    let title: String
    let message: String
    var actionLabel: String? = nil
    var onAction: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 8) {
            Text(title).font(.headline)
            Text(message).font(.subheadline).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if let actionLabel, let onAction {
                Button(actionLabel, action: onAction)
                    .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity)
        .padding()
    }
}
