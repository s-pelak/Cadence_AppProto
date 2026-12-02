// CalendarSupport.swift
//
// View-local support types for the Calendar tab. These are presentation-only
// helpers owned by the Calendar views; they do not redefine any model or
// engine type. Model types (RaceEvent, Ride, StrengthSession, WeeklyPlan,
// AthleteProfile, AppSettings) are owned by other builders and are only
// referenced here.
//
// Wiring contract (for the coordinator assembling the app):
// - The parent passes real data into CalendarTabView: rides, strength
//   sessions, events, planned items mapped from WeeklyPlan, the plan
//   summary, and the user's start date.
// - Planned items arrive as CalendarPlannedItem because the WeeklyPlan
//   field layout is owned elsewhere; the parent maps each prescribed
//   session to one CalendarPlannedItem.
// - Saving an event calls onSaveEvent with a CalendarEventDraft; the
//   parent inserts/updates the RaceEvent in the store. Taper/recovery
//   generation for an A race is the Coach/engine's job; this tab only
//   displays the resulting phases and tells the user what saving an
//   A race will do.
// - Stage dates: the handoff spec's RaceEvent table (§4.17) has no
//   stage-dates field. The editor collects them and hands them back via
//   onSaveEvent's stageDates parameter so the model owner can persist
//   them; nothing here invents a model field.
//
// Colour rule (locked, v3 spec §9): Ride, Strength, A race, B race and
// Planned each have their own colour. Planned items are hollow dots in
// their kind colour. Hex values are still PROPOSED in the style guide,
// so these use named SwiftUI colours that read in light and dark mode.

import SwiftUI

// MARK: - Kinds

/// What a calendar item is. Drives dot colour and the combined-list rows.
enum CalendarKind: String, CaseIterable, Hashable {
    case ride
    case strength
    case aRace
    case bRace
    case planned

    var label: String {
        switch self {
        case .ride: return "Ride"
        case .strength: return "Strength"
        case .aRace: return "A race"
        case .bRace: return "B race"
        case .planned: return "Planned"
        }
    }

    /// Fill colour for completed/logged items of this kind.
    var color: Color {
        switch self {
        case .ride: return .blue
        case .strength: return .orange
        case .aRace: return .red
        case .bRace: return Color(red: 0.85, green: 0.6, blue: 0.0) // amber
        case .planned: return .teal
        }
    }
}

/// A prescribed (not yet done) session, mapped in by the parent from
/// WeeklyPlan. `kind` is .ride or .strength; the dot renders hollow.
struct CalendarPlannedItem: Identifiable, Hashable {
    let id: UUID
    let date: Date
    let kind: CalendarKind
    let title: String
    let expectedLoad: Double?

    init(id: UUID = UUID(), date: Date, kind: CalendarKind, title: String, expectedLoad: Double? = nil) {
        self.id = id
        self.date = date
        self.kind = kind
        self.title = title
        self.expectedLoad = expectedLoad
    }
}

/// Draft passed back to the parent when an event is saved. The parent
/// owns creating/updating the RaceEvent (and persisting stage dates).
struct CalendarEventDraft: Hashable {
    var name: String = ""
    var date: Date = Date()
    var type: String = "gravel"
    var distanceKm: Double?
    var priority: String = "C"
    var isFunEvent: Bool = false
    var isStaged: Bool = false
    var fuelingCarbsPerHour: Double?
    var pacingCapWatts: Int?
    var racePlanNotes: String = ""

    static let eventTypes = ["gravel", "XC", "road", "MTB", "fat bike"]
    static let priorities = ["A", "B", "C"]
}

// MARK: - Phases

/// Training phase shown on Mondays and in the calendar header.
/// Display-only mapping of the §6.5 template: Pre-base, then Base, then
/// Build cycles of 3 build weeks + 1 recovery week. A-race weeks override
/// everything (race week, taper week before, recovery week after).
/// The canonical phase generation lives with the Coach/engine; this
/// resolver only colours the calendar from the dates it is given.
enum CalendarPhase: String, CaseIterable, Hashable {
    case preBase = "Pre-base"
    case base = "Base"
    case build1 = "Build 1"
    case build2 = "Build 2"
    case build3 = "Build 3"
    case taper = "Taper"
    case raceWeek = "Race week"
    case recovery = "Recovery"

    var color: Color {
        switch self {
        case .preBase: return .gray
        case .base: return .blue
        case .build1: return .teal
        case .build2: return .orange
        case .build3: return .purple
        case .taper: return .yellow
        case .raceWeek: return .red
        case .recovery: return .green
        }
    }
}

struct CalendarPhaseResolver {
    let startDate: Date?
    let aRaceDates: [Date]
    private let calendar = Calendar.current

    /// Phase for a date, plus the week number within that phase (1-based).
    func phase(for date: Date) -> (phase: CalendarPhase, weekInPhase: Int) {
        let day = calendar.startOfDay(for: date)
        for raceDate in aRaceDates {
            let raceDay = calendar.startOfDay(for: raceDate)
            let days = calendar.dateComponents([.day], from: day, to: raceDay).day ?? 0
            if days == 0 {
                return (.raceWeek, 1)
            }
            if days > 0 && days <= 7 {
                return (.taper, 1) // full taper week before an A race
            }
            if days < 0 && days >= -7 {
                return (.recovery, 1) // recovery week after an A race
            }
        }
        guard let start = startDate else { return (.base, 1) }
        let startDay = calendar.startOfDay(for: start)
        let week = max(1, (calendar.dateComponents([.day], from: startDay, to: day).day ?? 0) / 7 + 1)
        switch week {
        case 1, 2: return (.preBase, week)
        case 3...6: return (.base, week - 2)
        default:
            // Build cycles: 3 build weeks + 1 recovery week, repeating.
            let cycleWeek = (week - 7) % 4 // 0,1,2 = build; 3 = recovery
            let cycle = (week - 7) / 4
            if cycleWeek == 3 { return (.recovery, 1) }
            let build: CalendarPhase = cycle % 3 == 0 ? .build1 : (cycle % 3 == 1 ? .build2 : .build3)
            return (build, cycleWeek + 1)
        }
    }

    /// Short phase label for a Monday cell, e.g. "Base · week 2 of 4".
    func mondayLabel(for date: Date) -> String {
        let result = phase(for: date)
        return "\(result.phase.rawValue) · week \(result.weekInPhase)"
    }
}

// MARK: - Date helpers

enum CalendarDateHelper {
    static let calendar = Calendar.current

    static func startOfMonth(_ date: Date) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
    }

    static func monthTitle(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"
        return formatter.string(from: date)
    }

    static func dayNumber(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "d"
        return formatter.string(from: date)
    }

    static func shortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE d MMM"
        return formatter.string(from: date)
    }

    static func isSameDay(_ a: Date, _ b: Date) -> Bool {
        calendar.isDate(a, inSameDayAs: b)
    }

    /// Days to show in a month grid, including leading blanks from the
    /// previous month so weeks start on Monday.
    static func gridDays(for month: Date) -> [Date?] {
        let start = startOfMonth(month)
        let range = calendar.range(of: .day, in: .month, for: month) ?? 1..<31
        // Weekday with Monday first: Sunday (1) -> 6 leading blanks.
        let weekday = calendar.component(.weekday, from: start)
        let leading = (weekday + 5) % 7
        var days: [Date?] = Array(repeating: nil, count: leading)
        for day in range {
            if let date = calendar.date(bySetting: .day, value: day, of: start) {
                days.append(date)
            }
        }
        return days
    }

    /// Countdown text for an event date, e.g. "in 87 days", "Today".
    static func countdownText(to date: Date, from today: Date = Date()) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: today), to: calendar.startOfDay(for: date)).day ?? 0
        if days == 0 { return "Today" }
        if days == 1 { return "Tomorrow" }
        if days > 1 { return "in \(days) days" }
        if days == -1 { return "Yesterday" }
        return "\(-days) days ago"
    }
}
