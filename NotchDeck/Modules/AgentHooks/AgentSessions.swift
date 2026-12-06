import Foundation
import Observation
import OSLog

// MARK: - Model

/// A tool call as the notch shows it ("Read LiveActivityView.swift").
nonisolated struct AgentToolCall: Equatable, Sendable {
    enum Status: Equatable, Sendable { case running, done, failed }

    /// `tool_use_id` (Claude Code) / `call_id` (Codex).
    var id: String
    var name: String
    var summary: String
    var symbol: String
    var status: Status

    init(id: String, name: String, input: [String: Any], status: Status = .running) {
        self.id = id
        self.name = name
        let described = AgentToolSummary.describe(toolName: name, input: input)
        summary = described.summary
        symbol = described.symbol
        self.status = status
    }

    init(id: String, name: String, summary: String, symbol: String, status: Status) {
        self.id = id
        self.name = name
        self.summary = summary
        self.symbol = symbol
        self.status = status
    }
}

/// One item of an agent's conversation.
nonisolated struct AgentEntry: Identifiable, Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        /// Something you typed.
        case prompt(String)
        /// The agent's reply text.
        case reply(String)
        /// The agent's reasoning (its text when the transcript has it; often it doesn't).
        case thinking(String?)
        case tool(AgentToolCall)
        /// You stopped the agent (Esc).
        case interrupted
    }

    var id: String
    var kind: Kind

    var tool: AgentToolCall? {
        if case .tool(let call) = kind { return call }
        return nil
    }

    var isPrompt: Bool {
        if case .prompt = kind { return true }
        return false
    }
}

/// A Claude Code / Codex session NotchDeck has heard from through its hooks.
nonisolated struct AgentSession: Identifiable, Equatable, Sendable {
    enum Phase: Equatable, Sendable {
        /// Started, waiting for your first prompt.
        case ready
        case thinking
        case runningTool
        case waitingForApproval
        case finished
        case interrupted
        case ended
    }

    var agent: HookAgent
    var sessionID: String
    var cwd: String
    var transcriptPath: String?
    var title: String?
    var lastPrompt: String?
    /// The session's permission mode as the last hook reported it (`default`, `acceptEdits`, …).
    var permissionMode: String?
    var phase: Phase = .ready
    /// The tool between its PreToolUse and PostToolUse hooks.
    var activeTool: AgentToolCall?
    /// The conversation's tail from the transcript (plus a prompt / tool reported by hooks before the
    /// transcript has them).
    var entries: [AgentEntry] = []
    /// The final message of the last finished turn (from the Stop hook).
    var lastReply: String?
    var updatedAt: Date

    var id: String { Self.key(agent, sessionID) }

    static func key(_ agent: HookAgent, _ sessionID: String) -> String { "\(agent.rawValue):\(sessionID)" }

    var projectName: String {
        cwd.isEmpty ? agent.displayName : (cwd as NSString).lastPathComponent
    }

    /// The session name: the agent's own title, else your last prompt, else the project.
    var displayTitle: String {
        if let title, !title.isEmpty { return title }
        if let lastPrompt, !lastPrompt.isEmpty { return String(lastPrompt.prefix(60)) }
        return projectName
    }

    /// Working phases with no hook for this long are shown as idle (e.g. stopped with Esc, which sends
    /// no hook; or Claude Code quit mid-turn).
    static let staleAfter: TimeInterval = 15 * 60

    func effectivePhase(at now: Date) -> Phase {
        switch phase {
        case .thinking, .runningTool, .waitingForApproval:
            return now.timeIntervalSince(updatedAt) > Self.staleAfter ? .finished : phase
        default:
            return phase
        }
    }

    var isWorking: Bool { phase == .thinking || phase == .runningTool || phase == .waitingForApproval }

    /// Entries of the current (last) turn: everything after the last prompt.
    var currentTurn: ArraySlice<AgentEntry> {
        guard let lastPrompt = entries.lastIndex(where: \.isPrompt) else { return entries[...] }
        return entries[(lastPrompt + 1)...]
    }

    /// The current turn's tool calls, oldest first, with the in-flight one included.
    var steps: [AgentToolCall] {
        var calls = currentTurn.compactMap(\.tool)
        if let activeTool {
            if let index = calls.firstIndex(where: { $0.id == activeTool.id }) {
                calls[index] = activeTool
            } else {
                calls.append(activeTool)
            }
        }
        // Earlier steps without a recorded result are finished: the agent has moved on.
        for index in calls.indices where calls[index].status == .running && calls[index].id != activeTool?.id {
            calls[index].status = .done
        }
        return calls
    }

    /// The newest reply text in the current turn, else the last finished turn's message.
    var latestReply: String? {
        for entry in currentTurn.reversed() {
            if case .reply(let text) = entry.kind { return text }
        }
        return lastReply
    }
}

// MARK: - Tool summaries

nonisolated enum AgentToolSummary {
    /// "Run npm run build", "Read LiveActivityView.swift", "Update plan", …
    static func describe(toolName: String, input: [String: Any]) -> (summary: String, symbol: String) {
        func string(_ key: String) -> String? {
            (input[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        }
        func file(_ key: String) -> String {
            string(key).map { ($0 as NSString).lastPathComponent } ?? "a file"
        }
        switch toolName {
        case "Bash", "shell", "local_shell", "exec_command", "container.exec", "unified_exec":
            let command = ToolPreview.shellCommand(input["command"] ?? input["cmd"])
            return ("Run " + firstLine(command ?? string("description") ?? "a command"), "terminal")
        case "exec":
            // Codex's code mode: a script that calls tools; show the command it runs when there is one.
            let source = string("input") ?? string("code") ?? string("source") ?? ""
            if let command = embeddedCommand(in: source) { return ("Run " + firstLine(command), "terminal") }
            return ("Run a script", "terminal")
        case "Read": return ("Read " + file("file_path"), "doc.text")
        case "Edit", "MultiEdit": return ("Edit " + file("file_path"), "pencil")
        case "Write": return ("Write " + file("file_path"), "doc.badge.plus")
        case "NotebookEdit": return ("Edit " + file("notebook_path"), "book")
        case "Grep": return ("Search for “\(string("pattern") ?? "…")”", "magnifyingglass")
        case "Glob": return ("Find \(string("pattern") ?? "files")", "folder")
        case "LS": return ("List " + file("path"), "folder")
        case "WebFetch":
            let host = string("url").flatMap { URL(string: $0)?.host() } ?? "a page"
            return ("Fetch \(host)", "globe")
        case "WebSearch", "web_search": return ("Search the web: \(string("query") ?? "…")", "magnifyingglass")
        case "TodoWrite", "update_plan": return ("Update plan", "checklist")
        case "Task", "Agent": return ("Agent: \(string("description") ?? string("subagent_type") ?? "subtask")", "person.2")
        case "Skill": return ("Use skill \(string("skill") ?? string("command") ?? "")", "wand.and.stars")
        case "ExitPlanMode": return ("Present the plan", "list.bullet.clipboard")
        case "AskUserQuestion": return ("Ask you a question", "questionmark.bubble")
        case "apply_patch":
            let patch = string("input") ?? string("patch") ?? string("command") ?? ""
            let files = patch.components(separatedBy: "\n").compactMap { line -> String? in
                for prefix in ["*** Update File: ", "*** Add File: ", "*** Delete File: "] where line.hasPrefix(prefix) {
                    return (String(line.dropFirst(prefix.count)) as NSString).lastPathComponent
                }
                return nil
            }
            return (files.isEmpty ? "Edit files" : "Edit " + files.joined(separator: ", "), "pencil")
        default:
            if toolName.hasPrefix("mcp__") {
                let parts = toolName.split(separator: "__").dropFirst()
                return ("Use " + parts.joined(separator: " → "), "wrench.and.screwdriver")
            }
            return (toolName, "wrench.and.screwdriver")
        }
    }

    private static func firstLine(_ text: String) -> String {
        let line = text.split(separator: "\n", omittingEmptySubsequences: true).first.map(String.init) ?? text
        return line.count > 160 ? String(line.prefix(160)) + "…" : line
    }

    /// `tools.exec_command({"cmd":"npm test", …})` → `npm test`.
    private static func embeddedCommand(in source: String) -> String? {
        for key in ["\"cmd\":", "\"command\":"] {
            guard let range = source.range(of: key) else { continue }
            let rest = source[range.upperBound...].drop(while: { $0 == " " })
            guard rest.first == "\"" else { continue }
            var result = ""
            var escaped = false
            for character in rest.dropFirst() {
                if escaped { result.append(character == "n" ? " " : character); escaped = false; continue }
                if character == "\\" { escaped = true; continue }
                if character == "\"" { return result.nilIfEmpty }
                result.append(character)
            }
        }
        return nil
    }
}

private extension String {
    nonisolated var nilIfEmpty: String? { isEmpty ? nil : self }
}

// MARK: - Prompt text

/// What you actually typed, without the context Claude Code and its IDE extensions add to a prompt:
/// `<ide_opened_file>…</ide_opened_file>`, `<ide_selection>`, `<browser_instruction>`, `<system-reminder>`,
/// command output and similar blocks. Pasted content keeps its text (only its wrapper tag goes).
nonisolated enum AgentPromptText {
    /// Tags whose whole block is context, not something you typed.
    static let contextTags: Set<String> = [
        "ide_opened_file", "ide_selection", "ide_diagnostics", "browser_instruction", "system-reminder",
        "local-command-stdout", "local-command-stderr", "local-command-caveat", "command-message",
        "user-prompt-submit-hook", "environment_context", "user_instructions", "session-start-hook",
    ]
    /// Tags that wrap something you did type or paste: the tags go, the text stays.
    static let unwrapTags: Set<String> = ["pasted_content", "pasted-content"]

    /// nil when nothing typed is left.
    static func typed(_ raw: String) -> String? {
        var text = raw
        for tag in unwrapTags { text = unwrapping(tag, in: text) }
        for tag in contextTags { text = removingBlocks(tag, from: text) }
        // Any other IDE / editor context block (ide_*, *_instruction(s)).
        for tag in tagNames(in: text) where tag.hasPrefix("ide_") || tag.hasSuffix("_instruction") || tag.hasSuffix("_instructions") {
            text = removingBlocks(tag, from: text)
        }
        // Blocks still leading the text (task notifications, shell output…) are context too.
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasPrefix("<"), let tag = tagNames(in: String(text.prefix(64))).first(where: { text.hasPrefix("<\($0)") }),
              text.contains("</\(tag)>") {
            let shorter = removingBlocks(tag, from: text).trimmingCharacters(in: .whitespacesAndNewlines)
            guard shorter != text else { break }
            text = shorter
        }
        return text.isEmpty ? nil : text
    }

    /// Removes every `<tag …>…</tag>` (attributes allowed; an unclosed one runs to the end).
    private static func removingBlocks(_ tag: String, from text: String) -> String {
        var result = text
        while let open = result.range(of: "<\(tag)", options: []),
              let openEnd = result[open.upperBound...].firstIndex(of: ">"),
              result[open.upperBound..<openEnd].allSatisfy({ $0 == " " || $0 == "=" || $0 == "\"" || $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }) {
            let end = result.range(of: "</\(tag)>", range: openEnd..<result.endIndex)?.upperBound ?? result.endIndex
            result.removeSubrange(open.lowerBound..<end)
        }
        return result
    }

    private static func unwrapping(_ tag: String, in text: String) -> String {
        var result = text
        while let open = result.range(of: "<\(tag)"), let openEnd = result[open.upperBound...].firstIndex(of: ">") {
            result.removeSubrange(open.lowerBound...openEnd)
        }
        return result.replacingOccurrences(of: "</\(tag)>", with: "")
    }

    /// Opening tag names like `ide_opened_file` found in the text.
    private static func tagNames(in text: String) -> Set<String> {
        var names = Set<String>()
        var index = text.startIndex
        while let open = text[index...].firstIndex(of: "<") {
            let nameStart = text.index(after: open)
            let name = text[nameStart...].prefix { $0.isLowercase || $0.isNumber || $0 == "_" || $0 == "-" }
            if !name.isEmpty { names.insert(String(name)) }
            index = nameStart
        }
        return names
    }
}

// MARK: - Transcripts

/// What a transcript tail yields.
nonisolated struct ParsedTranscript: Equatable, Sendable {
    var entries: [AgentEntry] = []
    var title: String?
}

/// Reads the end of a Claude Code transcript (`~/.claude/projects/…/<session>.jsonl`) or a Codex
/// rollout (`~/.codex/sessions/…/rollout-….jsonl`) into conversation entries.
nonisolated enum AgentTranscript {
    /// Only the last part of the file is read (large tool outputs make transcripts big).
    static let tailBytes = 768 * 1024
    static let maxEntries = 120

    static func read(path: String, agent: HookAgent) -> ParsedTranscript {
        let lines = tailLines(path: path, maxBytes: tailBytes)
        return agent == .codex ? parseCodex(lines) : parseClaude(lines)
    }

    static func tailLines(path: String, maxBytes: Int) -> [Data] {
        guard let handle = FileHandle(forReadingAtPath: path) else { return [] }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return [] }
        let start = size > UInt64(maxBytes) ? size - UInt64(maxBytes) : 0
        try? handle.seek(toOffset: start)
        guard let data = try? handle.readToEnd(), !data.isEmpty else { return [] }
        var lines = data.split(separator: 0x0A, omittingEmptySubsequences: true).map { Data($0) }
        if start > 0, !lines.isEmpty { lines.removeFirst() } // partial first line
        return lines
    }

    // MARK: Claude Code

    static func parseClaude(_ lines: [Data]) -> ParsedTranscript {
        var result = ParsedTranscript()
        var customTitle: String?
        var toolIndex: [String: Int] = [:]
        for line in lines {
            guard let json = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
                  let type = json["type"] as? String else { continue }
            switch type {
            case "ai-title":
                if let title = json["aiTitle"] as? String, !title.isEmpty { result.title = title }
            case "custom-title":
                if let title = json["customTitle"] as? String, !title.isEmpty { customTitle = title }
            case "summary":
                if result.title == nil, let summary = json["summary"] as? String { result.title = summary }
            case "user", "assistant":
                if json["isSidechain"] as? Bool == true || json["isMeta"] as? Bool == true
                    || json["isCompactSummary"] as? Bool == true { continue }
                let uuid = json["uuid"] as? String ?? UUID().uuidString
                guard let message = json["message"] as? [String: Any] else { continue }
                if let text = message["content"] as? String {
                    if type == "user" { appendPrompt(text, id: uuid, to: &result.entries) }
                    else if let reply = cleanedReply(text) { result.entries.append(AgentEntry(id: uuid, kind: .reply(reply))) }
                    continue
                }
                let blocks = message["content"] as? [[String: Any]] ?? []
                for (index, block) in blocks.enumerated() {
                    let id = "\(uuid)#\(index)"
                    switch block["type"] as? String {
                    case "text":
                        let text = block["text"] as? String ?? ""
                        if type == "user" {
                            appendPrompt(text, id: id, to: &result.entries)
                        } else if let reply = cleanedReply(text) {
                            result.entries.append(AgentEntry(id: id, kind: .reply(reply)))
                        }
                    case "thinking", "redacted_thinking":
                        let text = (block["thinking"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                        appendThinking(text?.isEmpty == false ? text : nil, id: id, to: &result.entries)
                    case "tool_use":
                        guard let toolID = block["id"] as? String else { continue }
                        let call = AgentToolCall(id: toolID, name: block["name"] as? String ?? "Tool",
                                                 input: block["input"] as? [String: Any] ?? [:])
                        toolIndex[toolID] = result.entries.count
                        result.entries.append(AgentEntry(id: id, kind: .tool(call)))
                    case "tool_result":
                        guard let toolID = block["tool_use_id"] as? String, let at = toolIndex[toolID],
                              case .tool(var call) = result.entries[at].kind else { continue }
                        call.status = block["is_error"] as? Bool == true ? .failed : .done
                        result.entries[at].kind = .tool(call)
                    default:
                        break
                    }
                }
            default:
                break
            }
        }
        if let customTitle { result.title = customTitle }
        result.entries = Array(result.entries.suffix(maxEntries))
        return result
    }

    private static func appendPrompt(_ raw: String, id: String, to entries: inout [AgentEntry]) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if text.hasPrefix("[Request interrupted by user") {
            entries.append(AgentEntry(id: id, kind: .interrupted))
            return
        }
        // Slash commands are recorded as <command-name>/clear</command-name>…; show just the command.
        if let name = tagContent("command-name", in: text) {
            let args = tagContent("command-args", in: text) ?? ""
            entries.append(AgentEntry(id: id, kind: .prompt(args.isEmpty ? name : "\(name) \(args)")))
            return
        }
        // Hook / IDE / system context, command output and caveats aren't something you typed.
        guard !text.hasPrefix("Caveat:"), let typed = AgentPromptText.typed(text) else { return }
        entries.append(AgentEntry(id: id, kind: .prompt(typed)))
    }

    private static func appendThinking(_ text: String?, id: String, to entries: inout [AgentEntry]) {
        // Consecutive thinking blocks read as one "Thought" step.
        if let last = entries.last, case .thinking(let previous) = last.kind {
            let merged = [previous, text].compactMap { $0 }.joined(separator: "\n\n")
            entries[entries.count - 1].kind = .thinking(merged.isEmpty ? nil : merged)
            return
        }
        entries.append(AgentEntry(id: id, kind: .thinking(text)))
    }

    private static func cleanedReply(_ raw: String) -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty || text == "(no content)" ? nil : text
    }

    private static func tagContent(_ tag: String, in text: String) -> String? {
        guard let open = text.range(of: "<\(tag)>"), let close = text.range(of: "</\(tag)>", range: open.upperBound..<text.endIndex) else { return nil }
        let value = text[open.upperBound..<close.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    // MARK: Codex

    static func parseCodex(_ lines: [Data]) -> ParsedTranscript {
        var result = ParsedTranscript()
        var toolIndex: [String: Int] = [:]
        for (lineNumber, line) in lines.enumerated() {
            guard let json = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
                  let payload = json["payload"] as? [String: Any] else { continue }
            let id = payload["id"] as? String ?? "line\(lineNumber)"
            switch (json["type"] as? String, payload["type"] as? String) {
            case ("response_item", "message"):
                let role = payload["role"] as? String
                let content = payload["content"] as? [[String: Any]] ?? []
                let text = content.compactMap { $0["text"] as? String }.joined(separator: "\n")
                if role == "user" {
                    appendPrompt(text, id: id, to: &result.entries)
                } else if role == "assistant", let reply = cleanedReply(text) {
                    result.entries.append(AgentEntry(id: id, kind: .reply(reply)))
                }
            case ("response_item", "reasoning"):
                let summary = (payload["summary"] as? [[String: Any]] ?? []).compactMap { $0["text"] as? String }
                    .joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
                appendThinking(summary.isEmpty ? nil : summary, id: id, to: &result.entries)
            case ("response_item", "function_call"), ("response_item", "custom_tool_call"), ("response_item", "local_shell_call"):
                let callID = payload["call_id"] as? String ?? id
                let name = payload["name"] as? String ?? (payload["type"] as? String == "local_shell_call" ? "local_shell" : "tool")
                var input: [String: Any] = [:]
                if let arguments = payload["arguments"] as? String,
                   let parsed = (try? JSONSerialization.jsonObject(with: Data(arguments.utf8))) as? [String: Any] {
                    input = parsed
                } else if let raw = payload["input"] as? String {
                    input = ["input": raw]
                } else if let action = payload["action"] as? [String: Any] {
                    input = action
                }
                toolIndex[callID] = result.entries.count
                result.entries.append(AgentEntry(id: id, kind: .tool(AgentToolCall(id: callID, name: name, input: input))))
            case ("response_item", "function_call_output"), ("response_item", "custom_tool_call_output"),
                 ("response_item", "local_shell_call_output"):
                guard let callID = payload["call_id"] as? String, let at = toolIndex[callID],
                      case .tool(var call) = result.entries[at].kind else { continue }
                call.status = .done
                result.entries[at].kind = .tool(call)
            case ("response_item", "web_search_call"):
                let query = (payload["action"] as? [String: Any])?["query"] as? String
                result.entries.append(AgentEntry(id: id, kind: .tool(AgentToolCall(
                    id: id, name: "web_search", input: ["query": query ?? ""], status: .done))))
            case ("event_msg", "turn_aborted"):
                result.entries.append(AgentEntry(id: id, kind: .interrupted))
            default:
                break
            }
        }
        result.entries = Array(result.entries.suffix(maxEntries))
        return result
    }

    /// A Claude Code tool call matching a permission request, and whether it has a result yet.
    nonisolated struct ToolUseOutcome: Equatable, Sendable {
        var id: String
        /// nil = no result yet (still waiting); true = it ran; false = refused / failed.
        var succeeded: Bool?
    }

    /// The tool calls in a Claude Code transcript with this name and exactly this input (oldest first).
    /// A permission request doesn't carry the tool call's ID, so it's matched by name + input; the
    /// result (or "The user doesn't want to proceed…" refusal) shows when it was answered elsewhere,
    /// e.g. in VS Code's own permission dialog.
    static func toolUseOutcomes(path: String, toolName: String, inputJSON: Data, maxBytes: Int = 512 * 1024) -> [ToolUseOutcome] {
        guard let wanted = (try? JSONSerialization.jsonObject(with: inputJSON)) as? NSDictionary else { return [] }
        var outcomes: [ToolUseOutcome] = []
        var index: [String: Int] = [:]
        for line in tailLines(path: path, maxBytes: maxBytes) {
            // Cheap pre-filter: only lines with a tool call or a tool result.
            guard line.range(of: Data(#""tool_use"#.utf8)) != nil || line.range(of: Data(#""tool_result""#.utf8)) != nil,
                  let json = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
                  json["isSidechain"] as? Bool != true,
                  let blocks = (json["message"] as? [String: Any])?["content"] as? [[String: Any]] else { continue }
            for block in blocks {
                switch block["type"] as? String {
                case "tool_use":
                    guard block["name"] as? String == toolName, let id = block["id"] as? String,
                          (block["input"] as? NSDictionary)?.isEqual(wanted) == true else { continue }
                    index[id] = outcomes.count
                    outcomes.append(ToolUseOutcome(id: id))
                case "tool_result":
                    guard let id = block["tool_use_id"] as? String, let at = index[id] else { continue }
                    outcomes[at].succeeded = block["is_error"] as? Bool != true
                default:
                    break
                }
            }
        }
        return outcomes
    }

    /// Codex keeps thread names in `~/.codex/session_index.jsonl` (`{"id", "thread_name"}` per line).
    static func codexThreadName(sessionID: String, indexURL: URL) -> String? {
        let lines = tailLines(path: indexURL.path, maxBytes: 256 * 1024)
        for line in lines.reversed() {
            guard let json = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
                  json["id"] as? String == sessionID else { continue }
            return (json["thread_name"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        }
        return nil
    }
}

// MARK: - Store

/// Live state of the Claude Code / Codex sessions NotchDeck has heard from, fed by the activity hooks
/// (UserPromptSubmit, PreToolUse, PostToolUse, Stop, …). Hooks update the phase immediately; the
/// conversation itself is read from the session's transcript, only while the Agents tab is on screen
/// (otherwise the session is just marked to be re-read when the tab opens).
@Observable
final class AgentSessionStore {
    private(set) var sessions: [AgentSession] = []
    /// The session the user picked in the tab (nil = follow the most recent / the one waiting).
    var selectedID: String?

    static let maxSessions = 8
    static let forgetAfter: TimeInterval = 6 * 3600
    static let forgetEndedAfter: TimeInterval = 30 * 60
    private static let readDelay: Duration = .milliseconds(200)

    @ObservationIgnored private var visibleViews = 0
    @ObservationIgnored private var dirty: Set<String> = []
    @ObservationIgnored private var readTasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored var codexIndexURL = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".codex/session_index.jsonl")
    @ObservationIgnored private let logger = Logger(subsystem: "com.notchdeck.NotchDeck", category: "AgentHooks")

    // MARK: Hook events

    /// Applies one hook payload (`hook_event_name` decides what it means).
    func handle(_ json: [String: Any], agent: HookAgent, now: Date = Date()) {
        guard let sessionID = json["session_id"] as? String, !sessionID.isEmpty else { return }
        let event = json["hook_event_name"] as? String ?? ""
        var session = sessions.first(where: { $0.id == AgentSession.key(agent, sessionID) })
            ?? AgentSession(agent: agent, sessionID: sessionID, cwd: "", updatedAt: now)
        if let cwd = json["cwd"] as? String, !cwd.isEmpty { session.cwd = cwd }
        if let path = json["transcript_path"] as? String, !path.isEmpty { session.transcriptPath = path }
        if let mode = json["permission_mode"] as? String, !mode.isEmpty { session.permissionMode = mode }
        session.updatedAt = now

        switch event {
        case "SessionStart":
            if !session.isWorking { session.phase = .ready }
        case "UserPromptSubmit":
            // VS Code's extension sends its context (open file, selection, browser instructions) inside
            // the prompt; only what you typed is shown.
            let prompt = AgentPromptText.typed(json["prompt"] as? String ?? "") ?? ""
            session.phase = .thinking
            session.activeTool = nil
            if !prompt.isEmpty {
                session.lastPrompt = prompt
                // Shown right away; replaced by the transcript's copy on the next read.
                session.entries.append(AgentEntry(id: "hook-prompt-\(UUID().uuidString)", kind: .prompt(prompt)))
            }
        case "PreToolUse":
            let name = json["tool_name"] as? String ?? "Tool"
            let toolID = json["tool_use_id"] as? String ?? "hook-tool-\(UUID().uuidString)"
            session.activeTool = AgentToolCall(id: toolID, name: name, input: json["tool_input"] as? [String: Any] ?? [:])
            session.phase = .runningTool
        case "PermissionRequest":
            session.phase = .waitingForApproval
            if session.activeTool == nil, let name = json["tool_name"] as? String {
                session.activeTool = AgentToolCall(id: "hook-tool-\(UUID().uuidString)", name: name,
                                                   input: json["tool_input"] as? [String: Any] ?? [:])
            }
        case "PostToolUse", "PostToolUseFailure":
            if var tool = session.activeTool {
                tool.status = event == "PostToolUse" ? .done : .failed
                markTool(tool, in: &session)
            }
            session.activeTool = nil
            session.phase = .thinking
        case "Stop", "StopFailure":
            if var tool = session.activeTool {
                tool.status = .done
                markTool(tool, in: &session)
            }
            session.activeTool = nil
            session.phase = .finished
            let message = (json["last_assistant_message"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !message.isEmpty { session.lastReply = message }
        case "SessionEnd":
            session.activeTool = nil
            session.phase = .ended
        default:
            break
        }
        upsert(session, now: now)
        scheduleRead(session.id)
    }

    /// An approval was answered in the notch: the session continues (or the tool was refused).
    func approvalAnswered(agent: HookAgent, sessionID: String?, allowed: Bool) {
        guard let sessionID, let index = sessions.firstIndex(where: { $0.id == AgentSession.key(agent, sessionID) }) else { return }
        guard sessions[index].phase == .waitingForApproval else { return }
        sessions[index].phase = allowed ? .runningTool : .thinking
        if !allowed, var tool = sessions[index].activeTool {
            tool.status = .failed
            markTool(tool, in: &sessions[index])
            sessions[index].activeTool = nil
        }
        sessions[index].updatedAt = Date()
    }

    private func markTool(_ tool: AgentToolCall, in session: inout AgentSession) {
        guard let index = session.entries.lastIndex(where: { $0.tool?.id == tool.id }) else {
            // Not in the transcript yet: keep it as a step of this turn.
            session.entries.append(AgentEntry(id: "hook-step-\(tool.id)", kind: .tool(tool)))
            return
        }
        session.entries[index].kind = .tool(tool)
    }

    private func upsert(_ session: AgentSession, now: Date) {
        if let index = sessions.firstIndex(where: { $0.id == session.id }) {
            sessions[index] = session
        } else {
            sessions.append(session)
        }
        prune(now: now)
        sessions.sort { $0.updatedAt > $1.updatedAt }
    }

    private func prune(now: Date) {
        sessions.removeAll { session in
            let age = now.timeIntervalSince(session.updatedAt)
            return age > Self.forgetAfter || (session.phase == .ended && age > Self.forgetEndedAfter)
        }
        if sessions.count > Self.maxSessions {
            sessions = Array(sessions.sorted { $0.updatedAt > $1.updatedAt }.prefix(Self.maxSessions))
        }
        if let selectedID, !sessions.contains(where: { $0.id == selectedID }) { self.selectedID = nil }
    }

    // MARK: Selection

    /// The session the tab shows: the user's pick, else one waiting for approval, else the most recent.
    func displayedSession(pendingSessionKey: String? = nil) -> AgentSession? {
        if let selectedID, let picked = sessions.first(where: { $0.id == selectedID }) { return picked }
        if let pendingSessionKey, let waiting = sessions.first(where: { $0.id == pendingSessionKey }) { return waiting }
        return sessions.first
    }

    // MARK: Transcript reading (only while visible)

    func viewAppeared() {
        visibleViews += 1
        let pending = dirty
        dirty.removeAll()
        pending.forEach(scheduleRead)
    }

    func viewDisappeared() {
        visibleViews = max(0, visibleViews - 1)
    }

    private func scheduleRead(_ id: String) {
        guard visibleViews > 0 else {
            dirty.insert(id)
            return
        }
        readTasks[id]?.cancel()
        readTasks[id] = Task { [weak self] in
            try? await Task.sleep(for: Self.readDelay)
            guard !Task.isCancelled else { return }
            await self?.read(id)
        }
    }

    private func read(_ id: String) async {
        guard let session = sessions.first(where: { $0.id == id }), let path = session.transcriptPath else { return }
        let agent = session.agent
        let sessionID = session.sessionID
        let indexURL = codexIndexURL
        let parsed = await Task.detached(priority: .utility) { () -> ParsedTranscript in
            var parsed = AgentTranscript.read(path: path, agent: agent)
            if agent == .codex, parsed.title == nil {
                parsed.title = AgentTranscript.codexThreadName(sessionID: sessionID, indexURL: indexURL)
            }
            return parsed
        }.value
        readTasks[id] = nil
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        var updated = sessions[index]
        if let title = parsed.title { updated.title = title }
        if !parsed.entries.isEmpty {
            // Hook-reported items the transcript doesn't have yet stay at the end: the prompt just
            // submitted, and steps reported by PreToolUse / PostToolUse.
            let known = Set(parsed.entries.compactMap { $0.tool?.id })
            let parsedLastPrompt = parsed.entries.last(where: \.isPrompt).flatMap(Self.promptText)
            let newestPromptID = updated.entries.last(where: \.isPrompt)?.id
            let carried = updated.entries.filter { entry in
                if entry.id.hasPrefix("hook-prompt-") {
                    return entry.id == newestPromptID && Self.promptText(entry) != parsedLastPrompt
                }
                if entry.id.hasPrefix("hook-step-"), let tool = entry.tool { return !known.contains(tool.id) }
                return false
            }
            var merged = parsed.entries
            // A tool the hooks finished but the transcript still shows as running.
            for (offset, entry) in merged.enumerated() {
                guard var call = entry.tool, call.status == .running,
                      let reported = updated.entries.first(where: { $0.tool?.id == call.id })?.tool, reported.status != .running else { continue }
                call.status = reported.status
                merged[offset].kind = .tool(call)
            }
            updated.entries = merged + carried
        }
        if updated != sessions[index] { sessions[index] = updated }
    }

    private static func promptText(_ entry: AgentEntry) -> String? {
        if case .prompt(let text) = entry.kind { return text }
        return nil
    }
}
