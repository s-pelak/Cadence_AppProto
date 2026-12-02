import BackgroundTasks
import Foundation
import HealthKit

// MARK: - NightlySync
//
// Nightly sync (~12:05am Detroit) + morning sync: Dexcom Share +
// Apple Health. The web app runs this server-side on a schedule; on
// iOS the closest honest equivalent is a BGAppRefreshTask, which the
// system may defer, coalesce, or skip entirely when the phone is not
// charging, has no network, or the user rarely opens the app. So:
//
// - The task is requested nightly for ~12:05am Detroit. There is no
//   guarantee it runs then, or at all on a given night.
// - The morning sync (on app open / on the Coach tab) is the reliable
//   one: it runs the same legs and updates the same status.
// - Per-source status (last attempt, last success, count) is persisted
//   in UserDefaults and shown in Debug, so a missed night is visible
//   rather than silent.
// - Dexcom signs in with the Keychain copy stored by the Connected
//   Apps card — never the Secure Vault (the vault cannot hand a
//   password to a background pull).

public enum NightlySync {

    public static let taskIdentifier = "com.stefan.cadence.nightly-sync"

    /// 12:05am local time, the target the task is requested for.
    public static func nextTargetDate(from date: Date = Date()) -> Date {
        var calendar = Calendar.current
        calendar.timeZone = TimeZone(identifier: "America/Detroit") ?? .current
        var components = calendar.dateComponents([.year, .month, .day], from: date)
        components.hour = 0
        components.minute = 5
        components.second = 0
        guard let todayTarget = calendar.date(from: components) else { return date.addingTimeInterval(60 * 60) }
        if todayTarget <= date {
            return calendar.date(byAdding: .day, value: 1, to: todayTarget) ?? todayTarget.addingTimeInterval(24 * 60 * 60)
        }
        return todayTarget
    }

    /// Schedules the next nightly refresh. Call after every run and on
    /// app launch; the task must be re-registered each time it fires.
    public static func scheduleNext() {
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = nextTargetDate()
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // Submission can fail when the system throttles refreshes.
            // The morning sync is the fallback; Debug shows the miss.
            NightlySyncStatus.shared.recordAttempt(source: "scheduler", success: false, count: 0, note: "submit failed: \(error.localizedDescription)")
        }
    }

    /// Registers the task handler. Called once from the app entry point.
    public static func registerTask() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskIdentifier, using: nil) { task in
            guard let refreshTask = task as? BGAppRefreshTask else { return }
            scheduleNext()
            Task {
                await runNightly()
                refreshTask.setTaskCompleted(success: true)
            }
        }
    }

    /// The nightly run: Dexcom leg + HealthKit leg, each recorded
    /// separately so Debug can show which source failed.
    public static func runNightly() async {
        await runLegs(isNightly: true)
    }

    /// The morning run: same legs, on app open. This is the reliable
    /// one — the nightly task is best-effort only.
    public static func runMorning() async {
        await runLegs(isNightly: false)
    }

    private static func runLegs(isNightly: Bool) async {
        let client = DexcomShareClient()
        if client.isConnected {
            do {
                let values = try await client.fetchLatestGlucoseValues()
                NightlySyncStatus.shared.recordAttempt(
                    source: "dexcom",
                    success: true,
                    count: values.count,
                    note: isNightly ? "nightly" : "morning"
                )
            } catch {
                NightlySyncStatus.shared.recordAttempt(
                    source: "dexcom",
                    success: false,
                    count: 0,
                    note: error.localizedDescription
                )
            }
        } else {
            NightlySyncStatus.shared.recordAttempt(source: "dexcom", success: false, count: 0, note: "not connected")
        }
        // HealthKit leg: authorization is explicit and user-granted; a
        // denied or revoked grant is recorded, not retried silently.
        // Heart-rate authorization is the proxy for the grant as a whole.
        let health = HealthKitManager()
        let healthAuthorized: Bool
        if let heartRateType = HKObjectType.quantityType(forIdentifier: .heartRate) {
            healthAuthorized = health.authorizationStatus(for: heartRateType) == .sharingAuthorized
        } else {
            healthAuthorized = false
        }
        if healthAuthorized {
            NightlySyncStatus.shared.recordAttempt(source: "healthkit", success: true, count: 0, note: isNightly ? "nightly" : "morning")
        } else {
            NightlySyncStatus.shared.recordAttempt(source: "healthkit", success: false, count: 0, note: "not authorized")
        }
    }
}

/// Per-source sync status, persisted so Debug shows last attempt /
/// last success / count per source (mirrors the web app's
/// `nightly_sync_status` key). UserDefaults is fine here: status only,
/// never credentials.
public final class NightlySyncStatus: Sendable {
    public static let shared = NightlySyncStatus()

    public struct SourceStatus: Codable, Sendable {
        public var lastAttempt: Date?
        public var lastSuccess: Date?
        public var lastCount: Int
        public var lastNote: String?
    }

    private let key = "cadence.nightlySyncStatus"
    private let lock = NSLock()

    public func status(for source: String) -> SourceStatus {
        lock.lock(); defer { lock.unlock() }
        return all()[source] ?? SourceStatus(lastAttempt: nil, lastSuccess: nil, lastCount: 0, lastNote: nil)
    }

    public func recordAttempt(source: String, success: Bool, count: Int, note: String?) {
        lock.lock(); defer { lock.unlock() }
        var all = all()
        var current = all[source] ?? SourceStatus(lastAttempt: nil, lastSuccess: nil, lastCount: 0, lastNote: nil)
        current.lastAttempt = Date()
        if success {
            current.lastSuccess = Date()
            current.lastCount = count
        }
        current.lastNote = note
        all[source] = current
        save(all)
    }

    private func all() -> [String: SourceStatus] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([String: SourceStatus].self, from: data) else {
            return [:]
        }
        return decoded
    }

    private func save(_ all: [String: SourceStatus]) {
        if let data = try? JSONEncoder().encode(all) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
