import Foundation

// MARK: - DexcomShareClient
//
// *** PROTOTYPE / STUB — NOT A VERIFIED PRODUCTION INTEGRATION ***
//
// Dexcom Share is the live 5-minute CGM source: last 24h only,
// poll + store locally. Per-user credentials live in Connected Apps
// (stored in the Keychain via KeychainHelper); nothing is hard-coded.
//
// This file implements the Dexcom Share endpoint SHAPE (login, then
// fetch latest glucose values) so the integration point exists and the
// data model is correct. It has NOT been verified against a live Dexcom
// Share account in this build, and must be tested end-to-end with the
// owner's own credentials before it is presented as working. Until
// then, the Glucose tab treats Dexcom Share as "not yet flowing" and
// the Apple Health / Clarity CSV paths remain the working imports.
//
// Endpoint shape (Dexcom Share Web Services, share2 host — the same host
// the verified web implementation uses):
//   POST https://share2.dexcom.com/ShareWebServices/Services/General/LoginPublisherAccountById
//        body: { "accountName": ..., "password": ..., "applicationId": ... }
//        → session id (string)
//   POST https://share2.dexcom.com/ShareWebServices/Services/Publisher/ReadPublisherLatestGlucoseValues
//        body: { "sessionId": ..., "minutes": 1440, "maxCount": 288 }
//        → [{ "WT": "/Date(…)/", "Value": 123, "Trend": "Flat", ... }]
//
// 5-minute readings only: Dexcom Share returns readings at 5-minute
// intervals for the last 24h. Anything coarser is tagged hourly and
// never presented as 5-minute readings.
//
// IN-APP LOGIN (verified web pattern): the login is entered ONCE in the
// app's Dexcom card (Settings → Connected Apps) and verified against
// Dexcom Share on save — one AuthenticatePublisherAccount attempt; a
// rejected sign-in saves nothing. The stored copy (Keychain, this file)
// is what the puller signs in with. NEVER read from the Secure Vault:
// the vault cannot hand a password to a background pull. Same pattern
// as the intervals.icu API key.

public enum DexcomShareError: Error, Sendable {
    case notConnected
    case loginFailed(statusCode: Int)
    case fetchFailed(statusCode: Int)
    case decodingFailed
    case prototypeNotEnabled
}

public struct DexcomGlucoseValue: Sendable {
    public let timestamp: Date
    /// mg/dL.
    public let valueMgDl: Double
    public let trend: String?
}

/// PROTOTYPE: set to true only when the owner enables the Dexcom Share
/// prototype for live testing with their own credentials.
public final class DexcomShareClient: Sendable {
    public static let isPrototype = true
    public static let keychainService = "com.cadence.dexcom-share"
    public static let keychainAccountUsername = "username"
    public static let keychainAccountPassword = "password"

    /// Dexcom Share application id for third-party clients. This is a
    /// public, well-known application id, not a user credential.
    private static let applicationId = "d89443d2-327c-4a6f-89e5-496bbb0317db"

    private let baseURL = URL(string: "https://share2.dexcom.com/ShareWebServices/Services")!
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    // MARK: Credentials (Connected Apps only)

    /// Verifies a login against Dexcom Share WITHOUT saving it: one
    /// login attempt; a rejected sign-in throws `loginFailed` and saves
    /// nothing. The Connected Apps card calls this on save, then calls
    /// `storeCredentials` only when it succeeds. Dexcom faults bad
    /// credentials with a 500, so any HTTP error here is a login failure.
    public func verifyCredentials(username: String, password: String) async throws {
        _ = try await login(username: username, password: password)
    }

    public func storeCredentials(username: String, password: String) throws {
        try KeychainHelper.save(username, service: Self.keychainService, account: Self.keychainAccountUsername)
        try KeychainHelper.save(password, service: Self.keychainService, account: Self.keychainAccountPassword)
    }

    public func disconnect() {
        KeychainHelper.delete(service: Self.keychainService, account: Self.keychainAccountUsername)
        KeychainHelper.delete(service: Self.keychainService, account: Self.keychainAccountPassword)
    }

    public var isConnected: Bool {
        (try? KeychainHelper.read(service: Self.keychainService, account: Self.keychainAccountUsername)) != nil
            && (try? KeychainHelper.read(service: Self.keychainService, account: Self.keychainAccountPassword)) != nil
    }

    // MARK: PROTOTYPE fetch — last 24h, 5-minute readings

    /// Logs in and fetches the latest glucose values (last 24h, up to
    /// 288 readings at 5-minute spacing). PROTOTYPE: untested against
    /// live Dexcom Share; do not present results as verified until the
    /// owner has run it with their own credentials.
    public func fetchLatestGlucoseValues() async throws -> [DexcomGlucoseValue] {
        guard Self.isPrototype else { throw DexcomShareError.prototypeNotEnabled }
        let username = try KeychainHelper.read(service: Self.keychainService, account: Self.keychainAccountUsername)
        let password = try KeychainHelper.read(service: Self.keychainService, account: Self.keychainAccountPassword)

        let sessionId = try await login(username: username, password: password)
        return try await readLatest(sessionId: sessionId, minutes: 1440, maxCount: 288)
    }

    private func login(username: String, password: String) async throws -> String {
        let url = baseURL
            .appendingPathComponent("General")
            .appendingPathComponent("LoginPublisherAccountById")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let body: [String: Any] = [
            "accountName": username,
            "password": password,
            "applicationId": Self.applicationId,
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw DexcomShareError.decodingFailed }
        guard (200...299).contains(http.statusCode) else {
            throw DexcomShareError.loginFailed(statusCode: http.statusCode)
        }
        guard let sessionId = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: CharacterSet(charactersIn: "\" \n")) , !sessionId.isEmpty else {
            throw DexcomShareError.decodingFailed
        }
        return sessionId
    }

    private func readLatest(sessionId: String, minutes: Int, maxCount: Int) async throws -> [DexcomGlucoseValue] {
        let url = baseURL
            .appendingPathComponent("Publisher")
            .appendingPathComponent("ReadPublisherLatestGlucoseValues")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let body: [String: Any] = [
            "sessionId": sessionId,
            "minutes": minutes,
            "maxCount": maxCount,
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw DexcomShareError.decodingFailed }
        guard (200...299).contains(http.statusCode) else {
            throw DexcomShareError.fetchFailed(statusCode: http.statusCode)
        }
        struct DexcomEntry: Decodable {
            let WT: String
            let Value: Double
            let Trend: String?
        }
        let entries: [DexcomEntry]
        do {
            entries = try JSONDecoder().decode([DexcomEntry].self, from: data)
        } catch {
            throw DexcomShareError.decodingFailed
        }
        return entries.compactMap { entry in
            // "/Date(1735689600000)/" → milliseconds since epoch.
            let digits = entry.WT.filter { $0.isNumber }
            guard let millis = Double(digits) else { return nil }
            return DexcomGlucoseValue(
                timestamp: Date(timeIntervalSince1970: millis / 1000),
                valueMgDl: entry.Value,
                trend: entry.Trend
            )
        }
        .sorted { $0.timestamp < $1.timestamp }
    }
}
