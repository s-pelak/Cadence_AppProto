import Foundation
import Security

// MARK: - KeychainHelper
//
// Small Keychain wrapper for per-user API keys (intervals.icu, Dexcom
// Share). Keys are stored in the Keychain, never in code, never in
// UserDefaults, never in the SwiftData store. Disconnect clears/deletes
// the stored key. No key or athlete ID is ever hard-coded.

public enum KeychainHelper {

    public enum KeychainError: Error {
        case itemNotFound
        case unexpectedData
        case operationFailed(OSStatus)
    }

    @discardableResult
    public static func save(_ value: String, service: String, account: String) throws -> Bool {
        guard let data = value.data(using: .utf8) else { return false }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        // Remove any existing item first so the save is an upsert.
        SecItemDelete(query as CFDictionary)
        var attributes = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError.operationFailed(status) }
        return true
    }

    public static func read(service: String, account: String) throws -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else {
            if status == errSecItemNotFound { throw KeychainError.itemNotFound }
            throw KeychainError.operationFailed(status)
        }
        guard let data = result as? Data, let value = String(data: data, encoding: .utf8) else {
            throw KeychainError.unexpectedData
        }
        return value
    }

    public static func delete(service: String, account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

// MARK: - IntervalsClient
//
// intervals.icu is ONE optional import source, per-user only, never the
// source of truth. A user without an intervals.icu account still gets
// the full app from in-app logging, Apple Health sync and .fit uploads.
//
// Connection: the user pastes their own intervals.icu API key (from
// their intervals.icu Settings). The app detects their athlete ID from
// the key (athlete 0 = key owner) or uses a manually entered athlete
// ID, rejects a key/ID mismatch, and shows
// "Connected as <their name> · Athlete ID <their id> · Key ••••last4".
// Every sync/push refuses until the user connects, then uses only the
// entered account. Disconnect clears/deletes the stored key.
//
// Push is manual only: a .fit goes to intervals.icu only if the user
// taps "Sync to intervals" on that ride, after the check/fix step.
// Never auto-push anything.
//
// NOTE: no other training-platform integration is built here —
// intervals.icu and Apple Health are the only connected sources, and
// the third-party platform the spec excludes is intentionally left out.

public enum IntervalsClientError: Error, Sendable {
    case notConnected
    case keyIDMismatch
    case unauthorized
    case requestFailed(statusCode: Int)
    case decodingFailed
    case uploadFailed(statusCode: Int)
}

public struct IntervalsAthlete: Sendable, Codable {
    public let id: Int
    public let name: String?
}

public struct IntervalsActivitySummary: Sendable, Codable {
    public let id: String
    public let startDateLocal: String?
    public let type: String?
    public let name: String?

    enum CodingKeys: String, CodingKey {
        case id
        case startDateLocal = "start_date_local"
        case type
        case name
    }
}

public final class IntervalsClient: Sendable {
    public static let keychainService = "com.cadence.intervals"
    public static let keychainAccount = "apiKey"

    private let baseURL = URL(string: "https://intervals.icu/api/v1")!
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    // MARK: Connection

    /// Stores the user's own API key in the Keychain. Nothing is
    /// hard-coded; the key comes from the user.
    public func connect(apiKey: String) throws {
        try KeychainHelper.save(apiKey, service: Self.keychainService, account: Self.keychainAccount)
    }

    public func disconnect() {
        KeychainHelper.delete(service: Self.keychainService, account: Self.keychainAccount)
    }

    public var isConnected: Bool {
        (try? KeychainHelper.read(service: Self.keychainService, account: Self.keychainAccount)) != nil
    }

    /// Last 4 characters of the key, for the "Key ••••last4" display.
    public func keyLast4() -> String? {
        guard let key = try? KeychainHelper.read(service: Self.keychainService, account: Self.keychainAccount) else {
            return nil
        }
        return String(key.suffix(4))
    }

    private func apiKey() throws -> String {
        do {
            return try KeychainHelper.read(service: Self.keychainService, account: Self.keychainAccount)
        } catch {
            throw IntervalsClientError.notConnected
        }
    }

    private func authorizedRequest(path: String) throws -> URLRequest {
        let key = try apiKey()
        let url = baseURL.appendingPathComponent(path)
        var request = URLRequest(url: url)
        // intervals.icu uses HTTP Basic auth with "API_KEY:" as the
        // username and the API key as the password.
        let credentials = "API_KEY:\(key)"
        let encoded = Data(credentials.utf8).base64EncodedString()
        request.setValue("Basic \(encoded)", forHTTPHeaderField: "Authorization")
        return request
    }

    // MARK: Athlete detection

    /// Detects the athlete ID from the key: athlete 0 = key owner.
    /// Call after connect; a key/ID mismatch against a manually
    /// entered athlete ID is rejected by the caller.
    public func detectAthlete() async throws -> IntervalsAthlete {
        let request = try authorizedRequest(path: "athlete/0")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw IntervalsClientError.decodingFailed }
        switch http.statusCode {
        case 200: break
        case 401, 403: throw IntervalsClientError.unauthorized
        default: throw IntervalsClientError.requestFailed(statusCode: http.statusCode)
        }
        do {
            return try JSONDecoder().decode(IntervalsAthlete.self, from: data)
        } catch {
            throw IntervalsClientError.decodingFailed
        }
    }

    // MARK: Pull (intervals.icu → app)

    /// Fetches recent activities for the connected athlete. Used by the
    /// Connected Apps sync. Dedupe by activity ID on import; re-import
    /// imports 0 new rides.
    public func fetchActivities(athleteId: Int, oldest: Date, newest: Date) async throws -> [IntervalsActivitySummary] {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        let path = "athlete/\(athleteId)/activities?oldest=\(formatter.string(from: oldest))&newest=\(formatter.string(from: newest))"
        let request = try authorizedRequest(path: path)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw IntervalsClientError.decodingFailed }
        switch http.statusCode {
        case 200: break
        case 401, 403: throw IntervalsClientError.unauthorized
        default: throw IntervalsClientError.requestFailed(statusCode: http.statusCode)
        }
        do {
            return try JSONDecoder().decode([IntervalsActivitySummary].self, from: data)
        } catch {
            throw IntervalsClientError.decodingFailed
        }
    }

    // MARK: Push (manual only)

    /// Uploads one .fit file to intervals.icu. Call ONLY from the
    /// user-tapped "Sync to intervals" button on a manually-added .fit
    /// ride, AFTER the Zwift timestamp check/fix step. Returns the
    /// resulting activity ID so the app can confirm back to the user.
    /// Never called automatically.
    public func uploadFitFile(athleteId: Int, fitData: Data, fileName: String) async throws -> String {
        let key = try apiKey()
        var components = URLComponents(url: baseURL.appendingPathComponent("athlete/\(athleteId)/activities"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "name", value: fileName)]
        guard let url = components.url else { throw IntervalsClientError.requestFailed(statusCode: 0) }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        let credentials = "API_KEY:\(key)"
        request.setValue("Basic \(Data(credentials.utf8).base64EncodedString())", forHTTPHeaderField: "Authorization")
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        request.httpBody = fitData
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw IntervalsClientError.decodingFailed }
        guard (200...299).contains(http.statusCode) else {
            throw IntervalsClientError.uploadFailed(statusCode: http.statusCode)
        }
        // The upload response carries the created activity id.
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let id = json["id"] as? String {
            return id
        }
        if let id = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !id.isEmpty {
            return id
        }
        throw IntervalsClientError.decodingFailed
    }
}
