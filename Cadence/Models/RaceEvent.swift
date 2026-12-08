import Foundation
import SwiftData

// MARK: - RaceEvent
//
// A user-entered race or event. Events are user-entered in the rebuild:
// NO specific race, date or stage list is seeded as a default. Events
// are one shared list between Calendar and My plan — add in either
// place, shows in the other.
//
// A/B/C priority:
// - A race = peak: the whole plan is built around it, full taper week
//   before, peak form.
// - B race = important but not the peak: short taper, a couple of easy
//   days before, reduced volume that week, no full peak; also a
//   rehearsal for fuel / pacing / gear.
// - C race = fun / training race: no taper, no peak, no plan change;
//   it slots in as a training day and the coach uses the effort to
//   adjust the next day. A staged race as a C race must NOT affect
//   the training plan.

@Model
public final class RaceEvent {
    public var id: UUID
    var name: String
    var date: Date
    var type: RaceType
    /// Stored metric (km). Nil when the user has not given a distance.
    var distanceKm: Double?
    var priority: RacePriority
    /// Fun events (e.g. a multi-week challenge) are marked, not raced.
    var isFunEvent: Bool
    /// A staged race (stages on different days) lets the user set
    /// stage dates.
    var isStaged: Bool
    var stageDates: [Date]
    /// Completion flag: set when the event is done (event-finish awards
    /// evaluate against this — without it they evaluate to 0).
    var isCompleted: Bool
    /// A-race race-day plan: fueling in g carbs / hour.
    var fuelingCarbsPerHour: Double?
    /// A-race race-day plan: pacing cap in watts.
    var pacingCapWatts: Int?
    var racePlanNotes: String?

    init(
        id: UUID = UUID(),
        name: String = "",
        date: Date = Date(),
        type: RaceType = .gravel,
        distanceKm: Double? = nil,
        priority: RacePriority = .c,
        isFunEvent: Bool = false,
        isStaged: Bool = false,
        stageDates: [Date] = [],
        isCompleted: Bool = false,
        fuelingCarbsPerHour: Double? = nil,
        pacingCapWatts: Int? = nil,
        racePlanNotes: String? = nil
    ) {
        self.id = id
        self.name = name
        self.date = date
        self.type = type
        self.distanceKm = distanceKm
        self.priority = priority
        self.isFunEvent = isFunEvent
        self.isStaged = isStaged
        self.stageDates = stageDates
        self.isCompleted = isCompleted
        self.fuelingCarbsPerHour = fuelingCarbsPerHour
        self.pacingCapWatts = pacingCapWatts
        self.racePlanNotes = racePlanNotes
    }

    /// Days from today until the event. Negative once it has passed.
    var daysUntil: Int {
        let startOfToday = Calendar.current.startOfDay(for: Date())
        let startOfEvent = Calendar.current.startOfDay(for: date)
        return Calendar.current.dateComponents([.day], from: startOfToday, to: startOfEvent).day ?? 0
    }

    /// Whether this event shapes the plan at all. C races (including
    /// staged C races) never do.
    var shapesPlan: Bool {
        priority != .c
    }
}
