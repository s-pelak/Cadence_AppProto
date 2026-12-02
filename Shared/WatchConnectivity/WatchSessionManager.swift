// WatchSessionManager.swift
//
// The WatchConnectivity layer shared by BOTH targets (iPhone app and
// watchOS companion). It owns WCSession activation, reachability, sending,
// and receiving, and nothing else: it knows nothing about the phone's store
// types or the watch's UI. Receivers plug in through
// `WatchSessionManagerDelegate` and decide what a message means.
//
// Delivery strategy, in order:
//  1. If the counterpart is reachable, `sendMessageData` with a reply
//     handler (fast, interactive; used for snapshots, timer state, requests).
//  2. If it is not reachable, `transferUserInfo` as the fallback. The
//     system holds user-info transfers and delivers them when the
//     counterpart becomes reachable again.
//  3. The latest session snapshot is additionally pushed through
//     `updateApplicationContext`, so the watch always has the newest
//     snapshot even if it missed individual messages. Application context
//     is last-write-wins by design; that is fine for a snapshot, which is
//     a current-state value, not an event.
//
// Set logs are events, not state, so they never go through application
// context. A set log sent while unreachable is kept in a small persisted
// queue and flushed when reachability returns.
//
// Prototype-grade limits (stated plainly, not hidden):
// - Dedupe is by per-set UUID only (`WatchMessage.SetLog.logId`). There is
//   no conflict resolution beyond that: if the same set is edited on the
//   phone after the watch logged it, the two copies are not merged. The
//   phone's store is the source of truth and the watch copy is a log event.
// - The queue is best-effort FIFO with no retry back-off and no ordering
//   guarantee across a restart beyond the persisted order. It is bounded
//   (see `maxQueuedSetLogs`); if it ever fills, the oldest entries are
//   dropped and the drop is surfaced through `lastError`, never silently.
// - Unknown or newer-version messages are dropped, not crashed on.
// - No message is ever retried after a `sendMessage` error other than by
//   the queue path for set logs; everything else is re-sent by the caller
//   (e.g. the watch re-requests a snapshot when it foregrounds).

import Combine
import Foundation
import WatchConnectivity

/// Receives decoded messages from the counterpart. All callbacks are
/// delivered on the main queue.
protocol WatchSessionManagerDelegate: AnyObject {
    /// A message arrived and decoded successfully.
    func watchSessionManager(_ manager: WatchSessionManager, didReceive message: WatchMessage)
    /// Reachability changed. Use it to flush UI state or re-request a snapshot.
    func watchSessionManagerReachabilityDidChange(_ manager: WatchSessionManager, isReachable: Bool)
}

final class WatchSessionManager: NSObject, ObservableObject {

    // MARK: - Published state

    /// True when `sendMessage` can reach the counterpart right now.
    @Published private(set) var isReachable: Bool = false
    /// True when the counterpart app is installed (phone side: watch app
    /// installed; watch side: always true once paired).
    @Published private(set) var isCounterpartAppInstalled: Bool = false
    /// Last transport-level problem, for honest UI / debugging. `nil` when clear.
    @Published private(set) var lastError: String?

    // MARK: - Delegate

    weak var delegate: WatchSessionManagerDelegate?

    // MARK: - Private state

    private let session: WCSession = .default

    /// UserDefaults key for the persisted set-log queue.
    private let pendingQueueDefaultsKey = "cadence.watch.pendingSetLogs.v1"
    /// UserDefaults key for set-log ids already seen (receive-side dedupe).
    private let seenSetLogIdsDefaultsKey = "cadence.watch.seenSetLogIds.v1"
    /// Bound on the queue so an unreachable stretch cannot grow it forever.
    private let maxQueuedSetLogs = 50

    /// Set logs waiting for reachability, in send order. Persisted so a
    /// restart while unreachable does not lose logged sets.
    private var pendingSetLogs: [WatchMessage] = [] {
        didSet { persistPendingSetLogs() }
    }

    /// Ids of set logs already delivered to the delegate, so a retransmitted
    /// `setLogged` is never forwarded twice. Persisted across launches.
    private var seenSetLogIds: Set<UUID> = [] {
        didSet { persistSeenSetLogIds() }
    }

    private let userInfoMessageKey = "watchMessageData"
    private let contextSnapshotKey = "sessionSnapshotData"
    private let contextVersionKey = "version"

    // MARK: - Lifecycle

    override init() {
        super.init()
        restorePendingSetLogs()
        restoreSeenSetLogIds()
    }

    /// Assign the delegate and activate the session. Call once, on launch,
    /// on both targets. Safe to call again; activation is idempotent.
    func activate() {
        guard WCSession.isSupported() else {
            setError("WatchConnectivity is not supported on this device.")
            return
        }
        session.delegate = self
        session.activate()
    }

    /// Set `lastError` on the main queue: WCSession callbacks can arrive
    /// on a background queue, and @Published state must change on main.
    private func setError(_ message: String) {
        DispatchQueue.main.async { [weak self] in
            self?.lastError = message
        }
    }

    // MARK: - Sending

    /// Send a message to the counterpart.
    ///
    /// - If reachable, uses `sendMessageData` (with reply handling: a reply,
    ///   when the counterpart sends one, is decoded and forwarded to the
    ///   delegate like any other message).
    /// - If not reachable, falls back to `transferUserInfo`, except that
    ///   `setLogged` messages are also queued (see below) so they survive
    ///   even if the transfer is dropped.
    /// - `requestSession` and `sessionSnapshot` are also safe to re-send;
    ///   callers re-send them on foreground rather than relying on a retry.
    func send(_ message: WatchMessage) {
        guard WCSession.isSupported() else { return }
        let data: Data
        do {
            data = try encode(message)
        } catch {
            setError("Could not encode message: \(error.localizedDescription)")
            return
        }

        if session.isReachable {
            session.sendMessageData(data, replyHandler: { [weak self] replyData in
                guard let self else { return }
                // A reply is optional and best-effort: decode it if present.
                if let reply = try? self.decode(replyData) {
                    self.deliver(reply)
                }
            }, errorHandler: { [weak self] error in
                guard let self else { return }
                setError("Send failed: \(error.localizedDescription)")
                // A failed interactive send of a set log must not lose the set.
                if case .setLogged = message {
                    self.enqueueSetLog(message)
                    self.transfer(messageData: data)
                }
            })
        } else {
            // Unreachable: queue set logs (events) so they are not lost, and
            // hand everything to the system transfer queue as the fallback.
            if case .setLogged = message {
                enqueueSetLog(message)
            }
            transfer(messageData: data)
        }
    }

    /// Push the latest session snapshot as application context (last-write-
    /// wins). Call whenever a session starts or changes on the phone. The
    /// watch also receives it through `didReceiveApplicationContext`, even
    /// if it was asleep when the snapshot changed.
    func updateSessionSnapshot(_ snapshot: WatchMessage.SessionSnapshot) {
        guard WCSession.isSupported() else { return }
        do {
            let data = try JSONEncoder.watchMessageEncoder().encode(snapshot)
            try session.updateApplicationContext([
                contextSnapshotKey: data,
                contextVersionKey: WatchMessage.currentVersion,
            ])
        } catch {
            setError("Could not push session snapshot: \(error.localizedDescription)")
        }
    }

    /// Flush any queued set logs now that the counterpart is reachable.
    /// Called automatically on activation and on reachability changes.
    func flushPendingSetLogs() {
        guard session.isReachable, !pendingSetLogs.isEmpty else { return }
        let queued = pendingSetLogs
        pendingSetLogs = []
        for message in queued {
            send(message)
        }
    }

    // MARK: - Queue + dedupe

    private func enqueueSetLog(_ message: WatchMessage) {
        guard case .setLogged(let log) = message else { return }
        // Never queue the same set twice.
        guard !pendingSetLogs.contains(where: {
            if case .setLogged(let existing) = $0 { return existing.logId == log.logId }
            return false
        }) else { return }
        if pendingSetLogs.count >= maxQueuedSetLogs {
            // Bounded queue: drop the oldest and say so, never silently.
            pendingSetLogs.removeFirst()
            setError("Set-log queue was full; the oldest queued set was dropped.")
        }
        pendingSetLogs.append(message)
    }

    private func transfer(messageData data: Data) {
        session.transferUserInfo([userInfoMessageKey: data])
    }

    /// Receive-side dedupe: returns true the first time an id is seen.
    private func isFirstDelivery(of logId: UUID) -> Bool {
        guard !seenSetLogIds.contains(logId) else { return false }
        seenSetLogIds.insert(logId)
        return true
    }

    // MARK: - Incoming

    /// Decode and forward a message, applying receive-side dedupe to sets.
    private func deliver(_ message: WatchMessage) {
        if case .setLogged(let log) = message {
            guard isFirstDelivery(of: log.logId) else { return }
        }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.delegate?.watchSessionManager(self, didReceive: message)
        }
    }

    private func deliverData(_ data: Data) {
        do {
            deliver(try decode(data))
        } catch {
            // Newer-version or malformed messages are dropped, not crashed on.
            setError("Ignored a message that could not be decoded: \(error.localizedDescription)")
        }
    }

    // MARK: - Encoding helpers

    private func encode(_ message: WatchMessage) throws -> Data {
        try JSONEncoder.watchMessageEncoder().encode(message)
    }

    private func decode(_ data: Data) throws -> WatchMessage {
        try JSONDecoder.watchMessageDecoder().decode(WatchMessage.self, from: data)
    }

    // MARK: - Persistence (queue + seen ids)

    private func persistPendingSetLogs() {
        let data = pendingSetLogs.compactMap { try? JSONEncoder.watchMessageEncoder().encode($0) }
        UserDefaults.standard.set(data, forKey: pendingQueueDefaultsKey)
    }

    private func restorePendingSetLogs() {
        guard let blobs = UserDefaults.standard.array(forKey: pendingQueueDefaultsKey) as? [Data] else { return }
        pendingSetLogs = blobs.compactMap { try? JSONDecoder.watchMessageDecoder().decode(WatchMessage.self, from: $0) }
            .filter { if case .setLogged = $0 { return true }; return false }
    }

    private func persistSeenSetLogIds() {
        UserDefaults.standard.set(seenSetLogIds.map(\.uuidString), forKey: seenSetLogIdsDefaultsKey)
    }

    private func restoreSeenSetLogIds() {
        guard let strings = UserDefaults.standard.array(forKey: seenSetLogIdsDefaultsKey) as? [String] else { return }
        seenSetLogIds = Set(strings.compactMap(UUID.init(uuidString:)))
    }
}

// MARK: - WCSessionDelegate

extension WatchSessionManager: WCSessionDelegate {

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let error {
                setError("WatchConnectivity activation failed: \(error.localizedDescription)")
                return
            }
            self.isReachable = session.isReachable
            #if os(iOS)
            self.isCounterpartAppInstalled = session.isWatchAppInstalled
            #else
            self.isCounterpartAppInstalled = session.isCompanionAppInstalled
            #endif
            // A snapshot may have arrived as application context while we
            // were inactive; surface it, then flush queued sets.
            if let data = session.receivedApplicationContext[self.contextSnapshotKey] as? Data,
               let snapshot = try? JSONDecoder.watchMessageDecoder().decode(WatchMessage.SessionSnapshot.self, from: data) {
                self.deliver(.sessionSnapshot(snapshot))
            }
            self.flushPendingSetLogs()
        }
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isReachable = session.isReachable
            self.delegate?.watchSessionManagerReachabilityDidChange(self, isReachable: session.isReachable)
            if session.isReachable {
                self.flushPendingSetLogs()
            }
        }
    }

    func session(_ session: WCSession, didReceiveMessageData messageData: Data, replyHandler: @escaping (Data) -> Void) {
        // Interactive message. No reply payload is defined in this prototype;
        // the reply handler is still honoured with an empty acknowledgement
        // so the sender's reply handler runs.
        deliverData(messageData)
        replyHandler(Data())
    }

    func session(_ session: WCSession, didReceiveMessageData messageData: Data) {
        deliverData(messageData)
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let data = applicationContext[contextSnapshotKey] as? Data else { return }
        do {
            let snapshot = try JSONDecoder.watchMessageDecoder().decode(WatchMessage.SessionSnapshot.self, from: data)
            deliver(.sessionSnapshot(snapshot))
        } catch {
            setError("Ignored a session snapshot that could not be decoded: \(error.localizedDescription)")
        }
    }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        guard let data = userInfo[userInfoMessageKey] as? Data else { return }
        deliverData(data)
    }

    func session(_ session: WCSession, didFinish userInfoTransfer: WCSessionUserInfoTransfer, error: Error?) {
        if let error {
            // A failed transfer of a set log is re-queued on the next send;
            // surface it so the loss is visible, not silent.
            setError("Background transfer failed: \(error.localizedDescription)")
        }
    }

    #if os(iOS)
    func sessionDidBecomeInactive(_ session: WCSession) {
        // No action needed: the session re-activates on its own.
    }

    func sessionDidDeactivate(_ session: WCSession) {
        // Required on iOS: re-activate after deactivation (e.g. watch switch).
        session.activate()
    }
    #endif
}

// MARK: - Shared JSON configuration

private extension JSONEncoder {
    /// One encoder configuration for every WatchMessage payload, both targets.
    static func watchMessageEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}

private extension JSONDecoder {
    /// Matches `watchMessageEncoder()`.
    static func watchMessageDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
