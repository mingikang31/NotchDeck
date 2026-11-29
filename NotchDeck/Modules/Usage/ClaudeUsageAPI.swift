import Foundation
import Security

/// Live Claude plan usage (5-hour session, weekly) from Anthropic's usage endpoint: the same request
/// Claude Code's `/usage` makes, signed in with the token Claude Code keeps in the login keychain
/// (item "Claude Code-credentials").
///
/// Why: in Claude Code's VS Code extension nothing else reports live numbers. The status line only runs
/// in the terminal, and the copy Claude Code saves in `~/.claude.json` is refreshed only when `/usage`
/// is opened or a limit is hit.
///
/// Opt-in (Settings → AI & Agents → Usage), because macOS asks once (per build) whether NotchDeck may
/// read that keychain item. The token is used read-only and kept in memory only: never written
/// anywhere, never logged, never refreshed by NotchDeck (refreshing would rotate it and sign Claude
/// Code out). When it has expired, Claude Code renews it the next time it runs.
nonisolated enum ClaudeUsageAPI {
    static let keychainService = "Claude Code-credentials"
    static let endpoint = URL(string: "https://api.anthropic.com/api/oauth/usage")!
    static let betaHeader = "oauth-2025-04-20"

    struct Credentials: Equatable, Sendable {
        var accessToken: String
        var expiresAt: Date?

        func isExpired(at now: Date) -> Bool { expiresAt.map { $0 <= now.addingTimeInterval(30) } ?? false }
    }

    enum Failure: LocalizedError, Equatable, Sendable {
        case notSignedIn
        case keychainDenied
        case keychain(OSStatus)
        case unreadableCredentials
        case expired
        case unauthorized
        case http(Int)
        case unexpectedResponse
        case network(String)

        var errorDescription: String? {
            switch self {
            case .notSignedIn: "Claude Code isn't signed in on this Mac (no “Claude Code-credentials” in the login keychain)."
            case .keychainDenied: "Keychain access was denied. Turn this off and on again to be asked again."
            case .keychain(let status): "Couldn't read Claude Code's sign-in from the keychain (error \(status))."
            case .unreadableCredentials: "Claude Code's keychain item isn't in the expected format."
            case .expired: "Claude Code's sign-in has expired; it renews it the next time you use Claude Code."
            case .unauthorized: "Anthropic didn't accept Claude Code's sign-in (it may have just been renewed). Try again in a moment."
            case .http(let code): "The usage request failed (HTTP \(code))."
            case .unexpectedResponse: "The usage response wasn't in the expected format."
            case .network(let message): "Couldn't reach Anthropic: \(message)"
            }
        }
    }

    // MARK: Credentials

    /// `{"claudeAiOauth": {"accessToken": "…", "expiresAt": <ms>, …}}`
    static func parseCredentials(_ data: Data) -> Credentials? {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let oauth = json["claudeAiOauth"] as? [String: Any],
              let token = oauth["accessToken"] as? String, !token.isEmpty else { return nil }
        let expires = (oauth["expiresAt"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) }
        return Credentials(accessToken: token, expiresAt: expires)
    }

    /// Reads the keychain item. Blocks while macOS shows its "allow access" prompt: call off the main thread.
    static func readCredentials() throws -> Credentials {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data, let credentials = parseCredentials(data) else { throw Failure.unreadableCredentials }
            return credentials
        case errSecItemNotFound:
            throw Failure.notSignedIn
        case errSecUserCanceled, errSecAuthFailed, errSecInteractionNotAllowed:
            throw Failure.keychainDenied
        default:
            throw Failure.keychain(status)
        }
    }

    // MARK: Usage

    static func request(with credentials: Credentials) -> URLRequest {
        var request = URLRequest(url: endpoint, timeoutInterval: 10)
        request.httpMethod = "GET"
        request.setValue("Bearer \(credentials.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue(betaHeader, forHTTPHeaderField: "anthropic-beta")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("NotchDeck", forHTTPHeaderField: "User-Agent")
        return request
    }

    static func fetch(with credentials: Credentials, session: URLSession = .shared, now: Date = Date()) async throws -> ClaudePlanStatus {
        guard !credentials.isExpired(at: now) else { throw Failure.expired }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request(with: credentials))
        } catch {
            throw Failure.network(error.localizedDescription)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status != 401, status != 403 else { throw Failure.unauthorized }
        guard (200..<300).contains(status) else { throw Failure.http(status) }
        guard let plan = parseUsage(data, at: now) else { throw Failure.unexpectedResponse }
        return plan
    }

    /// `{"five_hour": {"utilization": 12.0, "resets_at": "2026-11-29T08:50:00+00:00"}, "seven_day": {…}, …}`
    static func parseUsage(_ data: Data, at date: Date) -> ClaudePlanStatus? {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        let windows = ClaudePlanStatus.windows(fromUtilization: json)
        guard !windows.isEmpty else { return nil }
        return ClaudePlanStatus(windows: windows, fetchedAt: date, isLive: true)
    }
}

/// How the store reads live usage (replaceable in tests: no keychain, no network).
struct ClaudeLiveUsageClient: Sendable {
    var readCredentials: @Sendable () throws -> ClaudeUsageAPI.Credentials
    var fetch: @Sendable (ClaudeUsageAPI.Credentials) async throws -> ClaudePlanStatus

    static let live = ClaudeLiveUsageClient(
        readCredentials: { try ClaudeUsageAPI.readCredentials() },
        fetch: { try await ClaudeUsageAPI.fetch(with: $0) }
    )
}
