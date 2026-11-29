import Foundation

/// Claude Code's permission modes (the ones Shift-Tab cycles through), as `permissions.defaultMode` /
/// `setMode` values.
nonisolated enum ClaudePermissionMode: String, CaseIterable, Identifiable, Sendable {
    /// Claude Code calls this "manual" in newer versions; `default` is the value every version accepts.
    case manual = "default"
    case acceptEdits
    case plan
    case auto

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .manual: "Manual"
        case .acceptEdits: "Edit automatically"
        case .plan: "Plan"
        case .auto: "Auto"
        }
    }

    var summary: String {
        switch self {
        case .manual: "Asks before editing files or running commands."
        case .acceptEdits: "Edits files without asking; still asks before running commands."
        case .plan: "Reads and plans only; nothing is changed until you approve the plan."
        case .auto: "Decides on its own and only asks when something looks risky (needs a plan that supports it)."
        }
    }

    var symbolName: String {
        switch self {
        case .manual: "hand.raised"
        case .acceptEdits: "pencil.and.outline"
        case .plan: "list.bullet.clipboard"
        case .auto: "bolt.badge.automatic"
        }
    }

    /// From a settings value or a hook's `permission_mode` ("manual" is the newer name for "default").
    init?(claudeValue: String) {
        if claudeValue == "manual" || claudeValue == "default" {
            self = .manual
        } else if let mode = ClaudePermissionMode(rawValue: claudeValue) {
            self = mode
        } else {
            return nil
        }
    }
}

/// Codex's permission presets (Codex app / `/permissions`), written to `~/.codex/config.toml`.
nonisolated enum CodexPermissionMode: String, CaseIterable, Identifiable, Sendable {
    case askForApproval, approveForMe, fullAccess

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .askForApproval: "Ask for approval"
        case .approveForMe: "Approve for me"
        case .fullAccess: "Full access"
        }
    }

    var summary: String {
        switch self {
        case .askForApproval: "Works inside the project; asks you before anything that needs more access."
        case .approveForMe: "Works inside the project; an automatic reviewer answers approval requests for you."
        case .fullAccess: "No sandbox and never asks. Use with care."
        }
    }

    var symbolName: String {
        switch self {
        case .askForApproval: "hand.raised"
        case .approveForMe: "checkmark.shield"
        case .fullAccess: "exclamationmark.shield"
        }
    }

    var approvalPolicy: String { self == .fullAccess ? "never" : "on-request" }
    var sandboxMode: String { self == .fullAccess ? "danger-full-access" : "workspace-write" }
    var approvalsReviewer: String { self == .approveForMe ? "auto_review" : "user" }
}

/// Reads and writes the default permission mode in each agent's config, preserving everything else.
nonisolated enum AgentModeConfig {
    // MARK: Claude Code (~/.claude/settings.json → permissions.defaultMode)

    /// The mode new Claude Code sessions start in; nil when it's one NotchDeck doesn't offer
    /// (e.g. `bypassPermissions`).
    static func claudeDefaultMode(in settings: [String: Any]) -> ClaudePermissionMode? {
        guard let raw = (settings["permissions"] as? [String: Any])?["defaultMode"] as? String else { return .manual }
        return ClaudePermissionMode(claudeValue: raw)
    }

    static func claudeDefaultModeRaw(in settings: [String: Any]) -> String? {
        (settings["permissions"] as? [String: Any])?["defaultMode"] as? String
    }

    static func settingClaudeDefaultMode(_ mode: ClaudePermissionMode, in settings: [String: Any]) -> [String: Any] {
        var settings = settings
        var permissions = settings["permissions"] as? [String: Any] ?? [:]
        if mode == .manual {
            permissions.removeValue(forKey: "defaultMode")
        } else {
            permissions["defaultMode"] = mode.rawValue
        }
        settings["permissions"] = permissions.isEmpty ? nil : permissions
        return settings
    }

    // MARK: Codex (~/.codex/config.toml top-level keys)

    static let codexKeys = ["approval_policy", "sandbox_mode", "approvals_reviewer"]

    /// Top-level `key = "value"` string settings (before the first `[table]`).
    static func codexTopLevelValues(inTOML toml: String) -> [String: String] {
        let lines = toml.components(separatedBy: "\n")
        var values: [String: String] = [:]
        for index in topLevelLineIndices(lines) {
            guard let (key, value) = keyValue(lines[index]) else { continue }
            values[key] = value
        }
        return values
    }

    /// The preset matching the config (Codex's defaults when the keys are absent); nil for a custom mix.
    static func codexMode(inTOML toml: String) -> CodexPermissionMode? {
        let values = codexTopLevelValues(inTOML: toml)
        let policy = values["approval_policy"] ?? "on-request"
        let sandbox = values["sandbox_mode"] ?? "workspace-write"
        let reviewer = values["approvals_reviewer"] ?? "user"
        if policy == "never", sandbox == "danger-full-access" { return .fullAccess }
        guard policy == "on-request", sandbox == "workspace-write" else { return nil }
        return reviewer == "user" ? .askForApproval : .approveForMe
    }

    /// `toml` with the three keys set for `mode`. Existing top-level lines are replaced in place; missing
    /// ones are added at the end of the top-level section. Tables, comments and other keys are untouched.
    static func settingCodexMode(_ mode: CodexPermissionMode, inTOML toml: String) -> String {
        var lines = toml.isEmpty ? [] : toml.components(separatedBy: "\n")
        let desired: [(String, String)] = [
            ("approval_policy", mode.approvalPolicy),
            ("sandbox_mode", mode.sandboxMode),
            ("approvals_reviewer", mode.approvalsReviewer),
        ]
        var missing: [String] = []
        let topLevel = topLevelLineIndices(lines)
        for (key, value) in desired {
            let line = "\(key) = \"\(value)\""
            if let index = topLevel.first(where: { keyValue(lines[$0])?.0 == key }) {
                lines[index] = line
            } else {
                missing.append(line)
            }
        }
        if !missing.isEmpty {
            var insertAt = topLevelEnd(lines)
            while insertAt > 0, lines[insertAt - 1].trimmingCharacters(in: .whitespaces).isEmpty { insertAt -= 1 }
            lines.insert(contentsOf: missing, at: insertAt)
            // Keep a blank line between the top-level keys and the first table.
            let after = insertAt + missing.count
            if after < lines.count, lines[after].trimmingCharacters(in: .whitespaces).hasPrefix("[") {
                lines.insert("", at: after)
            }
        }
        var result = lines.joined(separator: "\n")
        if !result.hasSuffix("\n") { result += "\n" }
        return result
    }

    /// Index of the first `[table]` header line (or the line count).
    private static func topLevelEnd(_ lines: [String]) -> Int {
        var depth = 0
        for (index, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if depth == 0, trimmed.hasPrefix("[") { return index }
            depth = max(0, depth + bracketDelta(line))
        }
        return lines.count
    }

    /// Lines that start a top-level key (not continuation lines of a multi-line array).
    private static func topLevelLineIndices(_ lines: [String]) -> [Int] {
        var result: [Int] = []
        var depth = 0
        for (index, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if depth == 0 {
                if trimmed.hasPrefix("[") { break }
                if !trimmed.isEmpty, !trimmed.hasPrefix("#") { result.append(index) }
            }
            depth = max(0, depth + bracketDelta(line))
        }
        return result
    }

    /// `[` minus `]` outside strings and comments (for multi-line arrays).
    private static func bracketDelta(_ line: String) -> Int {
        var delta = 0
        var quote: Character?
        var escaped = false
        for character in line {
            if let open = quote {
                if escaped { escaped = false; continue }
                if character == "\\", open == "\"" { escaped = true; continue }
                if character == open { quote = nil }
                continue
            }
            switch character {
            case "\"", "'": quote = character
            case "#": return delta
            case "[": delta += 1
            case "]": delta -= 1
            default: break
            }
        }
        return delta
    }

    /// `key = "value"` / `key = 'value'` / `key = bare` → (key, value).
    private static func keyValue(_ line: String) -> (String, String)? {
        guard let equals = line.firstIndex(of: "=") else { return nil }
        let key = line[..<equals].trimmingCharacters(in: .whitespaces)
        guard !key.isEmpty, key.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }) else { return nil }
        var value = line[line.index(after: equals)...].trimmingCharacters(in: .whitespaces)
        if let hash = value.firstIndex(of: "#"), !value.hasPrefix("\""), !value.hasPrefix("'") {
            value = value[..<hash].trimmingCharacters(in: .whitespaces)
        }
        if let first = value.first, first == "\"" || first == "'",
           let close = value.dropFirst().firstIndex(of: first) {
            value = String(value[value.index(after: value.startIndex)..<close])
        }
        return (key, value)
    }

    // MARK: Files

    static func readCodexConfig(at url: URL) -> String {
        (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }

    /// Backs up the existing file (`config.toml.notchdeck-backup`), then writes atomically.
    static func writeCodexConfig(_ toml: String, to url: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: url.path) {
            let backup = url.appendingPathExtension("notchdeck-backup")
            try? fm.removeItem(at: backup)
            try fm.copyItem(at: url, to: backup)
        }
        try Data(toml.utf8).write(to: url, options: .atomic)
    }
}
