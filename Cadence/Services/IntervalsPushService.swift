import Foundation

// MARK: - IntervalsPushService (v59 — push planned week to intervals.icu)
//
// Pushes one planned week (the Monday given) to intervals.icu as
// calendar events: cycling rides as structured workouts carrying
// their .zwo content, strength sessions as plain calendar entries
// (name + exercise list, no structured file — intervals has no
// sets/reps structure). Upsert by deterministic external_id
// (`ftv3-<date>-<kind>-<slug>`) via the intervals bulk endpoint
// (upsert=true, updatePlanApplied=true), tracked locally, so
// re-pushing the same week updates in place and never duplicates —
// a plan change re-pushes as an update. Reports in plain language
// what was newly pushed, what was updated, what was unchanged, and
// any per-session failures; never claims success for a failed push.
//
// This pushes PLANNED workouts only — it never pushes .fit files
// (that stays the per-ride manual rule, Ride.canPushToIntervals /
// uploadFitFile). Never push the Nov 1 Zwift .fit. intervals then
// syncs the rides on to Zwift and the Wahoo in its rolling 7-day
// window, IF the Zwift connection is enabled on intervals.icu
// (Settings → Connections) — whether they appear inside Zwift is a
// device-side check only the athlete can make; this service never
// claims Zwift receipt.

public struct IntervalsEventPayload: Sendable, Codable {
    public let external_id: String
    public let category: String
    public let start_date_local: String
    public let end_date_local: String
    public let name: String
    public let description: String
    public let type: String
    public let indoor: Bool?
    public let file_contents: String?

    public init(externalId: String, category: String, startDateLocal: String, endDateLocal: String, name: String, description: String, type: String, indoor: Bool? = nil, fileContents: String? = nil) {
        self.external_id = externalId
        self.category = category
        self.start_date_local = startDateLocal
        self.end_date_local = endDateLocal
        self.name = name
        self.description = description
        self.type = type
        self.indoor = indoor
        self.file_contents = fileContents
    }

    // Omit absent optionals rather than sending null — intervals
    // treats a missing `indoor` / `file_contents` as unset.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(external_id, forKey: .external_id)
        try container.encode(category, forKey: .category)
        try container.encode(start_date_local, forKey: .start_date_local)
        try container.encode(end_date_local, forKey: .end_date_local)
        try container.encode(name, forKey: .name)
        try container.encode(description, forKey: .description)
        try container.encode(type, forKey: .type)
        try container.encodeIfPresent(indoor, forKey: .indoor)
        try container.encodeIfPresent(file_contents, forKey: .file_contents)
    }

    private enum CodingKeys: String, CodingKey {
        case external_id, category, start_date_local, end_date_local, name, description, type, indoor, file_contents
    }
}

public struct PlannedPushItem: Sendable {
    public let monday: String
    public let date: String
    public let kind: String // ride / strength
    public let title: String
    public let externalId: String
    public let contentHash: String
    public let payload: IntervalsEventPayload
}

public struct IntervalsPushResult: Sendable {
    public let ok: Bool
    public let monday: String
    public let message: String
    public let created: Int
    public let updated: Int
    public let unchanged: Int
    public let failed: Int
    public let events: [IntervalsPushEvent]
}

public struct IntervalsPushEvent: Sendable, Codable {
    public let date: String
    public let kind: String
    public let name: String
    public let intervalsEventId: String?
    public let externalId: String
    public let status: String // pushed / updated / failed
    public let error: String
}

public struct IntervalsPushStatus: Sendable {
    public let connected: Bool
    public let monday: String
    public let needsPush: Bool
    public let lastPushAt: Date?
    public let lastMessage: String
    public let events: [IntervalsPushStatusEvent]
}

public struct IntervalsPushStatusEvent: Sendable {
    public let date: String
    public let kind: String
    public let name: String
    public let intervalsEventId: String?
    public let externalId: String
    public let status: String
    public let changedSincePush: Bool
}

/// One tracked pushed event (the native intervals_pushed_events row).
/// Stored in UserDefaults as JSON, keyed by external_id.
public struct TrackedPushedEvent: Sendable, Codable {
    public var monday: String
    public var plannedDate: String
    public var kind: String
    public var title: String
    public var externalId: String
    public var intervalsEventId: String?
    public var contentHash: String
    public var status: String
    public var error: String
    public var lastPushedAt: Date?
}

public final class IntervalsPushService: Sendable {
    public static let notConnectedMessage = "intervals.icu isn't connected yet — open Settings → Connected Apps and enter your own intervals.icu API key and athlete ID first. Syncs only ever use the account you enter there."

    private let client: IntervalsClient
    private let session: URLSession
    private let defaults: UserDefaults

    private static let trackedKey = "cadence.intervalsPushedEvents"
    private static let lastPushKeyPrefix = "cadence.intervalsPush_"
    public static let autoPushKey = "cadence.intervalsAutoPush"

    public init(client: IntervalsClient = IntervalsClient(), session: URLSession = .shared, defaults: UserDefaults = .standard) {
        self.client = client
        self.session = session
        self.defaults = defaults
    }

    public var isAutoPushEnabled: Bool {
        get { defaults.bool(forKey: Self.autoPushKey) }
        set { defaults.set(newValue, forKey: Self.autoPushKey) }
    }

    // MARK: - Item building

    public static func cleanTitle(_ title: String) -> String {
        let stripped = title.replacingOccurrences(of: "^(Mon|Tue|Wed|Thu|Fri|Sat|Sun)\\s*·\\s*", with: "", options: .regularExpression)
        let trimmed = stripped.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? title : trimmed
    }

    public static func slugOf(_ title: String) -> String {
        var s = title.lowercased()
        s = s.replacingOccurrences(of: "^(mon|tue|wed|thu|fri|sat|sun)\\s*·\\s*", with: "", options: .regularExpression)
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789")
        var out = ""
        var lastWasDash = false
        for scalar in s.unicodeScalars {
            if allowed.contains(scalar) {
                out.append(Character(scalar))
                lastWasDash = false
            } else if !lastWasDash {
                out.append("-")
                lastWasDash = true
            }
        }
        while out.hasPrefix("-") { out.removeFirst() }
        while out.hasSuffix("-") { out.removeLast() }
        let slug = String(out.prefix(48))
        return slug.isEmpty ? "session" : slug
    }

    /// The web pushHashOf (cyrb53-style): two 32-bit hashes over the
    /// payload JSON, hex-joined. Deterministic across runs, so a
    /// content change is detected by hash alone.
    public static func hashOf(_ text: String) -> String {
        var h1: UInt32 = 0xdeadbeef
        var h2: UInt32 = 0x41c6ce57
        for scalar in text.unicodeScalars {
            let ch = UInt32(scalar.value)
            h1 = (h1 ^ ch) &* 2654435761
            h2 = (h2 ^ ch) &* 1597334677
        }
        h1 = (h1 ^ (h1 >> 16)) &* 2246822507 ^ (h2 ^ (h2 >> 13)) &* 3266489909
        h2 = (h2 ^ (h2 >> 16)) &* 2246822507 ^ (h1 ^ (h1 >> 13)) &* 3266489909
        return String(format: "%08x%08x", h2, h1)
    }

    public struct PlannedWeekSession: Sendable {
        public let date: Date
        public let kind: String // ride / strength
        public let title: String
        public let note: String?
        /// .zwo XML for a cycling session, when one exists.
        public let zwoText: String?
        public let zwoDescription: String?
        /// Exercise lines for a strength session, e.g. "Goblet squat — 3 × 10 @ 22 kg".
        public let strengthLines: [String]
        public let why: String?

        public init(date: Date, kind: String, title: String, note: String? = nil, zwoText: String? = nil, zwoDescription: String? = nil, strengthLines: [String] = [], why: String? = nil) {
            self.date = date
            self.kind = kind
            self.title = title
            self.note = note
            self.zwoText = zwoText
            self.zwoDescription = zwoDescription
            self.strengthLines = strengthLines
            self.why = why
        }
    }

    /// Builds the push items for one planned week from the week's
    /// PlannedSession rows. Cycling rides carry their .zwo content
    /// when the session has one (via `zwoTextFor`, supplied by the
    /// caller from the week's .zwo library); strength sessions are
    /// plain calendar entries.
    public func buildPushItems(monday: Date, sessions: [PlannedWeekSession]) -> [PlannedPushItem] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let mondayStr = formatter.string(from: monday)
        return sessions.map { it in
            let dateStr = formatter.string(from: it.date)
            let clean = Self.cleanTitle(it.title)
            let externalId = "ftv3-\(dateStr)-\(it.kind)-\(Self.slugOf(it.title))"
            let payload: IntervalsEventPayload
            if it.kind == "ride" {
                payload = IntervalsEventPayload(
                    externalId: externalId, category: "WORKOUT",
                    startDateLocal: "\(dateStr)T00:00:00", endDateLocal: "\(dateStr)T00:00:00",
                    name: clean, description: it.zwoDescription ?? it.note ?? "",
                    type: it.zwoText != nil ? "VirtualRide" : "Ride",
                    indoor: it.zwoText != nil ? true : nil,
                    fileContents: it.zwoText)
            } else {
                var lines: [String] = []
                if let why = it.why, !why.isEmpty { lines.append(why) }
                lines.append(contentsOf: it.strengthLines)
                if let note = it.note, !note.isEmpty { lines.append(note) }
                payload = IntervalsEventPayload(
                    externalId: externalId, category: "WORKOUT",
                    startDateLocal: "\(dateStr)T00:00:00", endDateLocal: "\(dateStr)T00:00:00",
                    name: clean, description: lines.joined(separator: "\n"),
                    type: "WeightTraining")
            }
            let json = (try? JSONEncoder().encode(payload)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
            return PlannedPushItem(monday: mondayStr, date: dateStr, kind: it.kind, title: clean, externalId: externalId, contentHash: Self.hashOf(json), payload: payload)
        }
    }

    // MARK: - Tracking store

    private func loadTracked() -> [String: TrackedPushedEvent] {
        guard let data = defaults.data(forKey: Self.trackedKey),
              let rows = try? JSONDecoder().decode([TrackedPushedEvent].self, from: data) else { return [:] }
        return Dictionary(uniqueKeysWithValues: rows.map { ($0.externalId, $0) })
    }

    private func saveTracked(_ map: [String: TrackedPushedEvent]) {
        let rows = Array(map.values)
        if let data = try? JSONEncoder().encode(rows) {
            defaults.set(data, forKey: Self.trackedKey)
        }
    }

    private func lastPushSummary(monday: String) -> (at: Date?, message: String) {
        guard let data = defaults.data(forKey: Self.lastPushKeyPrefix + monday),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return (nil, "") }
        let at = (obj["at"] as? String).flatMap { ISO8601DateFormatter().date(from: $0) }
        return (at, obj["message"] as? String ?? "")
    }

    // MARK: - Push

    /// Pushes one planned week. Bulk upsert first; if the bulk call
    /// fails, falls back to one POST per event so a single bad event
    /// can't block the rest, and every failure is reported per event
    /// — never a silent success.
    public func pushWeek(monday: Date, sessions: [PlannedWeekSession]) async -> IntervalsPushResult {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let mondayStr = formatter.string(from: monday)
        guard client.isConnected else {
            return IntervalsPushResult(ok: false, monday: mondayStr, message: Self.notConnectedMessage, created: 0, updated: 0, unchanged: 0, failed: 0, events: [])
        }
        let items = buildPushItems(monday: monday, sessions: sessions)
        guard !items.isEmpty else {
            return IntervalsPushResult(ok: false, monday: mondayStr, message: "No sessions are planned for that week yet — nothing to push.", created: 0, updated: 0, unchanged: 0, failed: 0, events: [])
        }
        let athlete: IntervalsAthlete
        do {
            athlete = try await client.detectAthlete()
        } catch {
            return IntervalsPushResult(ok: false, monday: mondayStr, message: "Couldn't reach intervals.icu to check the account — the push will need a retry.", created: 0, updated: 0, unchanged: 0, failed: 0, events: [])
        }
        var tracked = loadTracked()
        let existing = Dictionary(uniqueKeysWithValues: tracked.values.filter { $0.monday == mondayStr }.map { ($0.externalId, $0) })
        var returnedByExt: [String: String] = [:]
        var errorByExt: [String: String] = [:]
        var bulkOk = false
        do {
            let ids = try await client.pushEventsBulk(athleteId: athlete.id, payloads: items.map(\.payload))
            returnedByExt = ids
            bulkOk = true
        } catch let error as IntervalsClientError {
            switch error {
            case .requestFailed(let code), .uploadFailed(let code):
                for i in items { errorByExt[i.externalId] = "intervals bulk push failed (HTTP \(code))" }
            default:
                for i in items { errorByExt[i.externalId] = "Couldn't reach intervals.icu — the push will need a retry." }
            }
        } catch {
            for i in items { errorByExt[i.externalId] = "Couldn't reach intervals.icu — the push will need a retry." }
        }
        if !bulkOk {
            for i in items {
                do {
                    if let id = try await client.pushEvent(athleteId: athlete.id, payload: i.payload) {
                        errorByExt.removeValue(forKey: i.externalId)
                        returnedByExt[i.externalId] = id
                    }
                } catch let error as IntervalsClientError {
                    switch error {
                    case .requestFailed(let code), .uploadFailed(let code):
                        errorByExt[i.externalId] = "intervals push failed (HTTP \(code))"
                    default:
                        errorByExt[i.externalId] = "Couldn't reach intervals.icu — the push will need a retry."
                    }
                } catch {
                    errorByExt[i.externalId] = "Couldn't reach intervals.icu — the push will need a retry."
                }
            }
        }
        var created = 0, updated = 0, unchanged = 0, failed = 0
        var events: [IntervalsPushEvent] = []
        let now = Date()
        for i in items {
            if let err = errorByExt[i.externalId] {
                failed += 1
                events.append(IntervalsPushEvent(date: i.date, kind: i.kind, name: i.title, intervalsEventId: existing[i.externalId]?.intervalsEventId, externalId: i.externalId, status: "failed", error: err))
                continue
            }
            let prev = existing[i.externalId]
            let intervalsId = returnedByExt[i.externalId] ?? prev?.intervalsEventId
            let status: String
            if prev == nil { created += 1; status = "pushed" }
            else if prev!.contentHash != i.contentHash { updated += 1; status = "updated" }
            else { unchanged += 1; status = "pushed" }
            events.append(IntervalsPushEvent(date: i.date, kind: i.kind, name: i.title, intervalsEventId: intervalsId, externalId: i.externalId, status: prev != nil && prev!.contentHash != i.contentHash ? "updated" : "pushed", error: ""))
            tracked[i.externalId] = TrackedPushedEvent(
                monday: mondayStr, plannedDate: i.date, kind: i.kind, title: i.title,
                externalId: i.externalId, intervalsEventId: intervalsId,
                contentHash: i.contentHash, status: status, error: "", lastPushedAt: now)
        }
        saveTracked(tracked)
        let summary: String
        if failed > 0 {
            summary = "Pushed \(created + updated + unchanged) of \(items.count) sessions for the week of \(mondayStr) — \(failed) failed. Check the list below and push again to retry the failed ones."
        } else if created > 0 && updated == 0 && unchanged == 0 {
            summary = "Pushed \(created) new session\(created == 1 ? "" : "s") to intervals.icu for the week of \(mondayStr). intervals will sync the rides on to Zwift and your Wahoo in its rolling 7-day window."
        } else if updated > 0 {
            summary = "Updated \(updated) session\(updated == 1 ? "" : "s") on intervals.icu for the week of \(mondayStr)\(created > 0 ? " and pushed \(created) new" : "")\(unchanged > 0 ? " — \(unchanged) unchanged" : ""). No duplicates were created."
        } else {
            summary = "That week is already on intervals.icu — \(unchanged) session\(unchanged == 1 ? "" : "s") unchanged, no duplicates created."
        }
        let record: [String: Any] = [
            "at": ISO8601DateFormatter().string(from: now),
            "created": created, "updated": updated, "unchanged": unchanged, "failed": failed,
            "message": summary,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: record) {
            defaults.set(data, forKey: Self.lastPushKeyPrefix + mondayStr)
        }
        return IntervalsPushResult(ok: failed == 0, monday: mondayStr, message: summary, created: created, updated: updated, unchanged: unchanged, failed: failed, events: events)
    }

    // MARK: - Status / read-back / delete

    /// Push status for one planned week: whether intervals.icu is
    /// connected, whether the week's current live plan matches what
    /// was last pushed (needsPush when a session is missing or its
    /// content changed since the push), when it last pushed and its
    /// plain-language summary, and the tracked events for the week.
    public func pushStatus(monday: Date, sessions: [PlannedWeekSession]) -> IntervalsPushStatus {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let mondayStr = formatter.string(from: monday)
        let items = buildPushItems(monday: monday, sessions: sessions)
        let tracked = loadTracked()
        let byExt = Dictionary(uniqueKeysWithValues: tracked.values.filter { $0.monday == mondayStr }.map { ($0.externalId, $0) })
        let events = items.map { i -> IntervalsPushStatusEvent in
            let prev = byExt[i.externalId]
            return IntervalsPushStatusEvent(
                date: i.date, kind: i.kind, name: i.title,
                intervalsEventId: prev?.intervalsEventId, externalId: i.externalId,
                status: prev?.status ?? "not-pushed",
                changedSincePush: prev.map { $0.contentHash != i.contentHash } ?? true)
        }
        let needsPush = client.isConnected && events.contains { $0.changedSincePush }
        let (lastAt, lastMessage) = lastPushSummary(monday: mondayStr)
        let fallbackAt = lastAt ?? tracked.values.filter { $0.monday == mondayStr }.compactMap(\.lastPushedAt).max()
        return IntervalsPushStatus(
            connected: client.isConnected, monday: mondayStr, needsPush: needsPush,
            lastPushAt: fallbackAt, lastMessage: lastMessage, events: events)
    }

    /// Reads back the intervals.icu calendar events for one week, for
    /// verification. Returns ok:false with a plain message when
    /// intervals isn't connected or can't be reached — it never
    /// invents events.
    public func readWeekEvents(monday: Date) async -> (ok: Bool, message: String, events: [(id: String, date: String, name: String, category: String, type: String?, externalId: String?)]) {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let mondayStr = formatter.string(from: monday)
        let newest = Calendar.current.date(byAdding: .day, value: 6, to: monday) ?? monday
        let newestStr = formatter.string(from: newest)
        guard client.isConnected else {
            return (false, Self.notConnectedMessage, [])
        }
        do {
            let athlete = try await client.detectAthlete()
            let events = try await client.fetchWeekEvents(athleteId: athlete.id, oldest: mondayStr, newest: newestStr)
            return (true, "Read \(events.count) event\(events.count == 1 ? "" : "s") back from intervals.icu for the week of \(mondayStr).", events)
        } catch {
            return (false, "Couldn't reach intervals.icu to read that week back.", [])
        }
    }

    /// Removes this app's pushed events for one week from intervals.icu
    /// (DELETE each tracked intervals event id) and clears their
    /// tracking rows. Only events this app pushed are touched; nothing
    /// else on the intervals calendar is deleted.
    public func deleteWeekEvents(monday: Date) async -> (ok: Bool, deleted: Int, failed: Int, message: String) {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let mondayStr = formatter.string(from: monday)
        guard client.isConnected else {
            return (false, 0, 0, Self.notConnectedMessage)
        }
        var tracked = loadTracked()
        let rows = tracked.values.filter { $0.monday == mondayStr }
        var deleted = 0, failed = 0
        let athlete: IntervalsAthlete
        do {
            athlete = try await client.detectAthlete()
        } catch {
            return (false, 0, 0, "Couldn't reach intervals.icu to check the account.")
        }
        for r in rows {
            if let eventId = r.intervalsEventId {
                do {
                    try await client.deleteEvent(athleteId: athlete.id, eventId: eventId)
                    deleted += 1
                } catch {
                    failed += 1
                    continue
                }
            } else {
                deleted += 1
            }
            tracked.removeValue(forKey: r.externalId)
        }
        saveTracked(tracked)
        if failed == 0 {
            return (true, deleted, failed, "Deleted \(deleted) pushed event\(deleted == 1 ? "" : "s") for the week of \(mondayStr) from intervals.icu.")
        }
        return (false, deleted, failed, "Deleted \(deleted), but \(failed) couldn't be deleted — they are still tracked so a retry can find them.")
    }
}
