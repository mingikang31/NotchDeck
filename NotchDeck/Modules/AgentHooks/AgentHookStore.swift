import AppKit
import Observation
import OSLog

/// What an approval card shows for a tool call.
nonisolated struct ToolPreview: Equatable, Sendable {
    enum DiffKind: Equatable, Sendable { case context, removed, added }
    nonisolated struct DiffLine: Equatable, Sendable {
        var kind: DiffKind
        var text: String
    }

    var title: String
    var symbol: String
    /// Command, file path, URL or query.
    var primary: String?
    var detail: String?
    var diff: [DiffLine]?
    /// File content or the raw input as pretty JSON.
    var body: String?

    /// A diff or file content to show: the approval needs the tall notch. A command or URL fits the
    /// compact Progress bubble.
    var needsRoom: Bool { !(diff ?? []).isEmpty || body != nil }

    static func make(toolName: String, input: [String: Any]) -> ToolPreview {
        func string(_ key: String) -> String? { input[key] as? String }
        switch toolName {
        case "Bash", "shell", "local_shell", "exec_command", "container.exec":
            return ToolPreview(title: "Run a command", symbol: "terminal", primary: shellCommand(input["command"]), detail: string("description"))
        case "apply_patch":
            return patchPreview(string("command") ?? string("patch") ?? string("input") ?? "", description: string("description"))
        case "Edit":
            return ToolPreview(title: "Edit a file", symbol: "pencil", primary: string("file_path"),
                               diff: lineDiff(old: string("old_string") ?? "", new: string("new_string") ?? ""))
        case "MultiEdit":
            let edits = input["edits"] as? [[String: Any]] ?? []
            let diff = edits.flatMap { lineDiff(old: $0["old_string"] as? String ?? "", new: $0["new_string"] as? String ?? "") }
            return ToolPreview(title: "Edit a file (\(edits.count) changes)", symbol: "pencil", primary: string("file_path"), diff: diff)
        case "Write":
            return ToolPreview(title: "Write a file", symbol: "doc.badge.plus", primary: string("file_path"),
                               body: (string("content")).map { truncated($0, lines: 80) })
        case "Read":
            return ToolPreview(title: "Read a file", symbol: "doc.text", primary: string("file_path"))
        case "NotebookEdit":
            return ToolPreview(title: "Edit a notebook", symbol: "book", primary: string("notebook_path"),
                               body: string("new_source").map { truncated($0, lines: 60) })
        case "WebFetch":
            return ToolPreview(title: "Fetch a web page", symbol: "globe", primary: string("url"), detail: string("prompt"))
        case "WebSearch":
            return ToolPreview(title: "Search the web", symbol: "magnifyingglass", primary: string("query"))
        default:
            let name = toolName.hasPrefix("mcp__") ? toolName.split(separator: "__").dropFirst().joined(separator: " → ") : toolName
            return ToolPreview(title: "Use \(name)", symbol: "wrench.and.screwdriver", body: prettyJSON(input))
        }
    }

    /// Codex sends shell commands either as a string or as an argv array (often `["bash", "-lc", "…"]`).
    static func shellCommand(_ value: Any?) -> String? {
        if let string = value as? String { return string }
        guard let argv = value as? [String], !argv.isEmpty else { return nil }
        if argv.count >= 3, ["bash", "zsh", "sh", "/bin/bash", "/bin/zsh", "/bin/sh"].contains(argv[0]), ["-lc", "-c"].contains(argv[1]) {
            return argv[2...].joined(separator: " ")
        }
        return argv.map { $0.contains(" ") ? "'\($0)'" : $0 }.joined(separator: " ")
    }

    /// Codex `apply_patch` envelopes: `*** Update File: path` / `*** Add File:` / `*** Delete File:` headers
    /// followed by `+` / `-` / ` ` lines.
    static func patchPreview(_ patch: String, description: String?) -> ToolPreview {
        var files: [String] = []
        var lines: [DiffLine] = []
        for raw in patch.components(separatedBy: "\n") {
            if raw.hasPrefix("*** ") {
                for prefix in ["*** Update File: ", "*** Add File: ", "*** Delete File: ", "*** Move to: "] where raw.hasPrefix(prefix) {
                    let file = String(raw.dropFirst(prefix.count))
                    files.append(prefix == "*** Delete File: " ? "\(file) (delete)" : file)
                    if prefix != "*** Move to: " { lines.append(DiffLine(kind: .context, text: "── \(file)")) }
                }
                continue
            }
            if raw.hasPrefix("@@") { lines.append(DiffLine(kind: .context, text: raw)); continue }
            if raw.hasPrefix("+") { lines.append(DiffLine(kind: .added, text: String(raw.dropFirst()))) }
            else if raw.hasPrefix("-") { lines.append(DiffLine(kind: .removed, text: String(raw.dropFirst()))) }
            else if raw.hasPrefix(" ") { lines.append(DiffLine(kind: .context, text: String(raw.dropFirst()))) }
        }
        let title = files.count > 1 ? "Edit \(files.count) files" : "Edit a file"
        return ToolPreview(title: title, symbol: "pencil", primary: files.isEmpty ? nil : files.joined(separator: "\n"),
                           detail: description, diff: lines.isEmpty ? nil : Array(lines.prefix(400)),
                           body: lines.isEmpty && !patch.isEmpty ? truncated(patch, lines: 80) : nil)
    }

    /// Old/new text as removed/added lines around the common unchanged lines (up to 2 lines of context).
    static func lineDiff(old: String, new: String) -> [DiffLine] {
        let oldLines = old.components(separatedBy: "\n")
        let newLines = new.components(separatedBy: "\n")
        var prefix = 0
        while prefix < min(oldLines.count, newLines.count), oldLines[prefix] == newLines[prefix] { prefix += 1 }
        var suffix = 0
        while suffix < min(oldLines.count, newLines.count) - prefix,
              oldLines[oldLines.count - 1 - suffix] == newLines[newLines.count - 1 - suffix] { suffix += 1 }

        var lines: [DiffLine] = []
        lines += oldLines[max(0, prefix - 2)..<prefix].map { DiffLine(kind: .context, text: $0) }
        lines += oldLines[prefix..<(oldLines.count - suffix)].map { DiffLine(kind: .removed, text: $0) }
        lines += newLines[prefix..<(newLines.count - suffix)].map { DiffLine(kind: .added, text: $0) }
        lines += newLines[(newLines.count - suffix)..<min(newLines.count, newLines.count - suffix + 2)].map { DiffLine(kind: .context, text: $0) }
        return lines
    }

    private static func truncated(_ text: String, lines: Int) -> String {
        let all = text.components(separatedBy: "\n")
        guard all.count > lines else { return text }
        return all.prefix(lines).joined(separator: "\n") + "\n… \(all.count - lines) more lines"
    }

    private static func prettyJSON(_ object: [String: Any]) -> String? {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }
}

/// A Claude Code permission request waiting for the user.
final class PendingApproval: Identifiable {
    let id = UUID()
    let agent: HookAgent
    let toolName: String
    let preview: ToolPreview
    let cwd: String
    let receivedAt = Date()
    /// Claude Code's own "don't ask again" suggestions (`permission_suggestions`) with behavior allow.
    let allowSuggestions: [[String: Any]]
    /// The agent session asking (links the card to the Progress / Conversation view).
    let sessionID: String?
    /// The session's permission mode when it asked (`default`, `acceptEdits`, …).
    let permissionMode: String?
    /// What the tool would run with (to recognize it when it's answered somewhere else).
    let toolInput: [String: Any]
    let transcriptPath: String?
    fileprivate let exchange: HTTPExchange
    /// Watches the session's transcript for the answer given in Claude Code's own dialog.
    fileprivate var transcriptWatcher: FileChangeWatcher?
    fileprivate var transcriptCheck: Task<Void, Never>?
    /// Earlier identical tool calls that already had results when the request arrived.
    fileprivate var earlierResolvedToolUses: Set<String> = []

    var projectName: String { (cwd as NSString).lastPathComponent }
    var canAlwaysAllow: Bool { !allowSuggestions.isEmpty }
    var sessionKey: String? { sessionID.map { AgentSession.key(agent, $0) } }
    /// Claude Code can switch the session's mode as part of the answer; Codex can't.
    var canSwitchMode: Bool { agent == .claudeCode }
    var currentMode: ClaudePermissionMode? { permissionMode.flatMap(ClaudePermissionMode.init(claudeValue:)) }

    init(agent: HookAgent, toolName: String, preview: ToolPreview, cwd: String, allowSuggestions: [[String: Any]],
         sessionID: String? = nil, permissionMode: String? = nil, toolInput: [String: Any] = [:], transcriptPath: String? = nil,
         exchange: HTTPExchange) {
        self.agent = agent
        self.toolName = toolName
        self.preview = preview
        self.cwd = cwd
        self.allowSuggestions = allowSuggestions
        self.sessionID = sessionID
        self.permissionMode = permissionMode
        self.toolInput = toolInput
        self.transcriptPath = transcriptPath
        self.exchange = exchange
    }

    /// Same tool, same input (JSON equality), from the same session.
    func matches(_ json: [String: Any], agent: HookAgent) -> Bool {
        guard agent == self.agent, json["session_id"] as? String == sessionID, json["tool_name"] as? String == toolName,
              let input = json["tool_input"] as? [String: Any] else { return false }
        return NSDictionary(dictionary: input).isEqual(to: toolInput)
    }
}

/// Claude Code integration: local hook server, approval queue, completion pulses, hook installer.
@Observable
final class AgentHookStore {
    enum Decision: Equatable {
        case approved, alwaysApproved, denied
        /// Approve, and switch the Claude Code session to another permission mode.
        case approvedSwitchingMode(ClaudePermissionMode)
        /// No answer: Claude Code shows its normal terminal prompt instead.
        case handedBack
        /// Claude Code stopped waiting (answered in the terminal, or timed out).
        case withdrawn
        /// Answered in the agent's own prompt (e.g. VS Code's dialog), which doesn't close the hook
        /// request: seen from the session's next hooks or its transcript. nil = unknown which way.
        case answeredElsewhere(allowed: Bool?)
    }

    struct ActivityEntry: Identifiable, Equatable {
        let id = UUID()
        var date: Date
        var text: String
        var symbol: String
    }

    struct FinishedEvent: Equatable {
        var agent: HookAgent
        var project: String
        var message: String
        var date: Date
    }

    /// Unanswered requests are handed back to Claude Code's terminal prompt after this long.
    static let handBackAfter: Duration = .seconds(120)
    static let finishedPulseDuration: TimeInterval = 6

    private(set) var pending: [PendingApproval] = []
    private(set) var serverState: LocalHTTPServer.State = .stopped
    private(set) var hookStatus: [HookAgent: AgentHookInstaller.Status] = [:]
    private(set) var hookError: [HookAgent: String] = [:]
    private(set) var activity: [ActivityEntry] = []
    private(set) var lastFinished: FinishedEvent?
    /// Live Claude Code / Codex sessions (fed by the activity hooks).
    let sessions = AgentSessionStore()
    /// The mode new sessions start in, read from each agent's config (nil = something NotchDeck doesn't offer).
    private(set) var claudeDefaultMode: ClaudePermissionMode? = .manual
    private(set) var claudeDefaultModeRaw: String?
    private(set) var codexDefaultMode: CodexPermissionMode? = .askForApproval
    private(set) var modeError: String?

    var current: PendingApproval? { pending.first }

    /// Wired by the container: show the approval card / tuck the notch away again.
    @ObservationIgnored var onApprovalNeeded: () -> Void = {}
    @ObservationIgnored var onQueueEmptied: () -> Void = {}
    /// A Claude Code / Codex task finished (its usage log has new entries).
    @ObservationIgnored var onTaskFinished: () -> Void = {}
    /// Claude Code's status-line snapshot (with live plan usage), forwarded by the status line script.
    @ObservationIgnored var onStatusLine: ([String: Any]) -> Void = { _ in }

    @ObservationIgnored private let settings: SettingsStore
    /// Lets tests move the server to another port when the random one is taken.
    var settingsForTests: SettingsStore { settings }
    @ObservationIgnored private let configURLs: [HookAgent: URL]
    @ObservationIgnored private var server: LocalHTTPServer?
    @ObservationIgnored private(set) var isActive = false
    @ObservationIgnored private var observingPort = false
    @ObservationIgnored private let logger = Logger(subsystem: "com.notchdeck.NotchDeck", category: "AgentHooks")

    init(settings: SettingsStore, configURLs: [HookAgent: URL] = [:], statusLineScriptURL: URL? = nil) {
        self.settings = settings
        self.configURLs = configURLs
        if let statusLineScriptURL { self.statusLineScriptURL = statusLineScriptURL }
        if settings.agentHookToken.isEmpty {
            settings.agentHookToken = Self.makeToken()
        }
        refreshHookStatus()
    }

    static func makeToken() -> String {
        (0..<24).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
    }

    // MARK: Server lifecycle

    func setActive(_ active: Bool) {
        guard active != isActive else { return }
        isActive = active
        logger.notice("Agent hooks \(active ? "starting" : "stopping", privacy: .public) (port \(self.settings.agentServerPort))")
        if active {
            refreshHookStatus(upgrading: true)
            startServer()
            if !observingPort {
                observingPort = true
                observeContinuously({ [weak self] in self?.settings.agentServerPort ?? 0 }) { [weak self] _ in
                    guard let self, self.isActive else { return }
                    self.startServer()
                    self.refreshHookStatus()
                }
            }
        } else {
            pending.forEach { finish($0, .handedBack) }
            server?.stop()
            server = nil
            serverState = .stopped
        }
    }

    private func startServer() {
        server?.stop()
        let server = LocalHTTPServer(handler: { [weak self] exchange in
            Task { @MainActor in self?.handle(exchange) }
        }, stateChanged: { [weak self] state in
            Task { @MainActor in
                self?.serverState = state
                self?.logger.notice("Hook server: \(String(describing: state), privacy: .public)")
            }
        })
        server.start(port: UInt16(clamping: settings.agentServerPort))
        self.server = server
    }

    // MARK: Requests

    func handle(_ exchange: HTTPExchange) {
        let request = exchange.request
        guard request.method == "POST" else { return exchange.respond(.json(["error": "POST only"], status: 400)) }
        guard request.headers[AgentHookInstaller.tokenHeader.lowercased()] == settings.agentHookToken else {
            logger.notice("Rejected hook request with a missing or wrong token")
            return exchange.respond(.json(["error": "Forbidden"], status: 403))
        }
        let json = (try? JSONSerialization.jsonObject(with: request.body)) as? [String: Any] ?? [:]
        if request.path == ClaudeStatusLineInstaller.path {
            exchange.respond(.empty)
            onStatusLine(json)
            return
        }
        guard let route = HookAgent.route(request.path) else {
            return exchange.respond(.json(["error": "Not found"], status: 404))
        }
        switch route.endpoint {
        case .permission:
            enqueue(json, agent: route.agent, exchange: exchange)
            sessions.handle(json.merging(["hook_event_name": "PermissionRequest"]) { current, _ in current }, agent: route.agent)
        case .stop:
            exchange.respond(.empty)
            let stop = json.merging(["hook_event_name": "Stop"]) { current, _ in current }
            resolveAnsweredElsewhere(by: stop, agent: route.agent)
            finished(json, agent: route.agent)
            sessions.handle(stop, agent: route.agent)
        case .event:
            // Activity only: answer at once with no decision, then update the session.
            exchange.respond(.empty)
            resolveAnsweredElsewhere(by: json, agent: route.agent)
            sessions.handle(json, agent: route.agent)
        }
    }

    /// A request answered in the agent's own prompt (VS Code's dialog, the terminal) leaves the hook
    /// request open, so the card would wait for its 2-minute hand-back. The session's next hooks tell:
    /// the same tool finishing means it was allowed; the turn ending or a new prompt means it's moot.
    func resolveAnsweredElsewhere(by json: [String: Any], agent: HookAgent) {
        guard let sessionID = json["session_id"] as? String else { return }
        let event = json["hook_event_name"] as? String ?? ""
        for approval in pending where approval.agent == agent && approval.sessionID == sessionID {
            switch event {
            case "PostToolUse", "PostToolUseFailure":
                if approval.matches(json, agent: agent) { finish(approval, .answeredElsewhere(allowed: true)) }
            case "Stop", "StopFailure", "UserPromptSubmit", "SessionEnd":
                finish(approval, .answeredElsewhere(allowed: nil))
            default:
                break
            }
        }
    }

    // MARK: Answers given in Claude Code's own dialog (transcript)

    /// Claude Code records the tool call before asking, and its result (or "The user doesn't want to
    /// proceed…") as soon as it's answered, including a denial, which sends no hook at all.
    private func watchTranscript(for approval: PendingApproval) {
        guard approval.agent == .claudeCode, let path = approval.transcriptPath,
              let inputJSON = try? JSONSerialization.data(withJSONObject: approval.toolInput) else { return }
        let id = approval.id
        let toolName = approval.toolName
        Task { [weak self] in
            // Identical earlier calls that already have results aren't this request.
            let earlier = await Task.detached(priority: .utility) {
                AgentTranscript.toolUseOutcomes(path: path, toolName: toolName, inputJSON: inputJSON)
            }.value
            guard let self, let approval = self.pending.first(where: { $0.id == id }) else { return }
            approval.earlierResolvedToolUses = Set(earlier.filter { $0.succeeded != nil }.map(\.id))
            approval.transcriptWatcher = FileChangeWatcher(path: path) { [weak self] in
                Task { @MainActor in self?.scheduleTranscriptCheck(id, path: path, toolName: toolName, inputJSON: inputJSON) }
            }
        }
    }

    private func scheduleTranscriptCheck(_ id: PendingApproval.ID, path: String, toolName: String, inputJSON: Data) {
        guard let approval = pending.first(where: { $0.id == id }) else { return }
        approval.transcriptCheck?.cancel()
        approval.transcriptCheck = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(150))   // a burst of writes → one read
            guard !Task.isCancelled else { return }
            let outcomes = await Task.detached(priority: .utility) {
                AgentTranscript.toolUseOutcomes(path: path, toolName: toolName, inputJSON: inputJSON)
            }.value
            guard let self, let approval = self.pending.first(where: { $0.id == id }) else { return }
            let current = outcomes.filter { !approval.earlierResolvedToolUses.contains($0.id) }
            if let latest = current.last, let succeeded = latest.succeeded {
                self.finish(approval, .answeredElsewhere(allowed: succeeded))
            }
        }
    }

    private func enqueue(_ json: [String: Any], agent: HookAgent, exchange: HTTPExchange) {
        let toolName = json["tool_name"] as? String ?? "Tool"
        let input = json["tool_input"] as? [String: Any] ?? [:]
        let suggestions = (json["permission_suggestions"] as? [[String: Any]] ?? []).filter { $0["behavior"] as? String == "allow" }
        let approval = PendingApproval(
            agent: agent,
            toolName: toolName,
            preview: .make(toolName: toolName, input: input),
            cwd: json["cwd"] as? String ?? "",
            allowSuggestions: suggestions,
            sessionID: json["session_id"] as? String,
            permissionMode: json["permission_mode"] as? String,
            toolInput: input,
            transcriptPath: json["transcript_path"] as? String,
            exchange: exchange
        )
        pending.append(approval)
        watchTranscript(for: approval)
        let id = approval.id
        exchange.onCancel { [weak self] in
            Task { @MainActor in self?.withdraw(id) }
        }
        Task { [weak self] in
            try? await Task.sleep(for: Self.handBackAfter)
            guard let self, let approval = self.pending.first(where: { $0.id == id }) else { return }
            self.finish(approval, .handedBack)
        }
        onApprovalNeeded()
    }

    private func withdraw(_ id: PendingApproval.ID) {
        guard let approval = pending.first(where: { $0.id == id }) else { return }
        finish(approval, .withdrawn)
    }

    // MARK: Decisions

    /// What a key press does while an approval card is showing (nil = not ours).
    enum KeyAction: Equatable { case approve, alwaysApprove, deny }

    static func keyAction(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> KeyAction? {
        let mods = modifiers.intersection([.command, .shift, .option, .control])
        let isReturn = keyCode == 36 || keyCode == 76 // Return, keypad Enter
        switch (keyCode, mods) {
        case (53, []): return .deny                                    // Esc
        case _ where isReturn && mods == [.command]: return .approve   // ⌘↩
        case _ where isReturn && mods == [.command, .shift]: return .alwaysApprove // ⌘⇧↩
        default: return nil
        }
    }

    func perform(_ action: KeyAction) {
        switch action {
        case .approve: approve()
        case .alwaysApprove: alwaysApprove()
        case .deny: deny()
        }
    }

    func approve() { if let current { finish(current, .approved) } }
    /// Approve and switch the Claude Code session's permission mode (e.g. to Edit automatically).
    func approve(switchingTo mode: ClaudePermissionMode) {
        guard let current else { return }
        finish(current, current.canSwitchMode ? .approvedSwitchingMode(mode) : .approved)
    }
    func alwaysApprove() { if let current, current.canAlwaysAllow { finish(current, .alwaysApproved) } }
    func deny() { if let current { finish(current, .denied) } }
    func handBack() { if let current { finish(current, .handedBack) } }

    /// The JSON Claude Code expects from a PermissionRequest hook (nil = empty body, no decision).
    static func responseBody(for decision: Decision, allowSuggestions: [[String: Any]]) -> [String: Any]? {
        let behavior: [String: Any]
        switch decision {
        case .approved:
            behavior = ["behavior": "allow"]
        case .alwaysApproved:
            behavior = ["behavior": "allow", "updatedPermissions": allowSuggestions]
        case .approvedSwitchingMode(let mode):
            behavior = ["behavior": "allow", "updatedPermissions": [
                ["type": "setMode", "mode": mode.rawValue, "destination": "session"],
            ]]
        case .denied:
            behavior = ["behavior": "deny", "message": "The user denied this from NotchDeck."]
        case .handedBack, .withdrawn, .answeredElsewhere:
            return nil
        }
        return ["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": behavior]]
    }

    private func finish(_ approval: PendingApproval, _ decision: Decision) {
        guard let index = pending.firstIndex(where: { $0.id == approval.id }) else { return }
        // The last request: start closing the notch first, so the collapse animation begins before the
        // card's content changes underneath it.
        if pending.count == 1 { onQueueEmptied() }
        pending.remove(at: index)
        approval.transcriptWatcher?.cancel()
        approval.transcriptWatcher = nil
        approval.transcriptCheck?.cancel()
        if decision != .withdrawn {
            let body = Self.responseBody(for: decision, allowSuggestions: approval.allowSuggestions)
            approval.exchange.respond(body.map { HTTPResponse.json($0) } ?? .empty)
        }
        let allowed = switch decision {
        case .approved, .alwaysApproved, .approvedSwitchingMode: true
        default: false
        }
        switch decision {
        case .withdrawn, .handedBack, .answeredElsewhere(allowed: nil):
            break
        case .answeredElsewhere(allowed: let elsewhere?):
            sessions.approvalAnswered(agent: approval.agent, sessionID: approval.sessionID, allowed: elsewhere)
        default:
            sessions.approvalAnswered(agent: approval.agent, sessionID: approval.sessionID, allowed: allowed)
        }
        let verb = switch decision {
        case .approved: "Approved"
        case .approvedSwitchingMode(let mode): "Approved (now \(mode.displayName))"
        case .alwaysApproved: "Always allowed"
        case .denied: "Denied"
        case .handedBack: "Handed back to the terminal"
        case .withdrawn: "Answered in the terminal"
        case .answeredElsewhere(allowed: true): "Allowed in \(approval.agent.displayName)"
        case .answeredElsewhere(allowed: false): "Denied in \(approval.agent.displayName)"
        case .answeredElsewhere(allowed: nil): "Answered in \(approval.agent.displayName)"
        }
        let symbol = switch decision {
        case .approved, .alwaysApproved, .approvedSwitchingMode: "checkmark.circle"
        case .denied: "xmark.circle"
        case .handedBack, .withdrawn, .answeredElsewhere: "arrow.uturn.left.circle"
        }
        log("\(verb): \(approval.agent.displayName) · \(approval.preview.title.lowercased()) · \(approval.projectName)", symbol: symbol)
    }

    // MARK: Completion

    private func finished(_ json: [String: Any], agent: HookAgent) {
        let cwd = json["cwd"] as? String ?? ""
        let event = FinishedEvent(
            agent: agent,
            project: cwd.isEmpty ? agent.displayName : (cwd as NSString).lastPathComponent,
            message: (json["last_assistant_message"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            date: Date()
        )
        lastFinished = event
        onTaskFinished()
        log("\(agent.displayName) finished · \(event.project)", symbol: "sparkles")
        if settings.agentChimeEnabled { NSSound(named: "Glass")?.play() }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.finishedPulseDuration))
            if self?.lastFinished == event { self?.lastFinished = nil }
        }
    }

    /// Whether the collapsed "Claude finished" pulse should still show.
    var isShowingFinishedPulse: Bool {
        guard let lastFinished else { return false }
        return Date().timeIntervalSince(lastFinished.date) < Self.finishedPulseDuration
    }

    private func log(_ text: String, symbol: String) {
        activity.insert(ActivityEntry(date: Date(), text: text, symbol: symbol), at: 0)
        if activity.count > 20 { activity.removeLast(activity.count - 20) }
    }

    // MARK: Hook installation

    func configURL(for agent: HookAgent) -> URL { configURLs[agent] ?? agent.defaultConfigURL }

    /// - Parameter upgrading: bring hooks installed by an older NotchDeck up to date (only when the
    ///   module starts, never from tests or the Settings pane).
    func refreshHookStatus(upgrading: Bool = false) {
        for agent in HookAgent.allCases {
            let url = configURL(for: agent)
            var status = AgentHookInstaller.status(at: url, port: settings.agentServerPort, token: settings.agentHookToken)
            // Installed by an older NotchDeck without the live-activity hooks: add them (same port and
            // token, NotchDeck's own entries only; the file is backed up first).
            if upgrading, status == .needsUpdate, let current = try? AgentHookInstaller.readSettings(at: url),
               AgentHookInstaller.needsEventUpgradeOnly(current, port: settings.agentServerPort, token: settings.agentHookToken) {
                do {
                    try AgentHookInstaller.install(at: url, agent: agent, port: settings.agentServerPort, token: settings.agentHookToken)
                    status = AgentHookInstaller.status(at: url, port: settings.agentServerPort, token: settings.agentHookToken)
                    log("\(agent.displayName) hook updated for live progress", symbol: "arrow.triangle.2.circlepath")
                    logger.notice("Upgraded the \(agent.displayName, privacy: .public) hook with activity events")
                } catch {
                    logger.error("Couldn't upgrade the \(agent.displayName, privacy: .public) hook: \(error.localizedDescription, privacy: .public)")
                }
            }
            hookStatus[agent] = status
        }
        refreshDefaultModes()
        let claudeSettings = configURL(for: .claudeCode)
        ClaudeStatusLineInstaller.refreshScript(settingsURL: claudeSettings, scriptURL: statusLineScriptURL,
                                                port: settings.agentServerPort, token: settings.agentHookToken)
        statusLineStatus = ClaudeStatusLineInstaller.status(at: claudeSettings)
    }

    // MARK: Permission modes (the mode new sessions start in)

    /// `~/.codex/config.toml`, next to the hooks file.
    var codexConfigURL: URL { configURL(for: .codex).deletingLastPathComponent().appending(path: "config.toml") }

    func refreshDefaultModes() {
        let claude = (try? AgentHookInstaller.readSettings(at: configURL(for: .claudeCode))) ?? [:]
        claudeDefaultMode = AgentModeConfig.claudeDefaultMode(in: claude)
        claudeDefaultModeRaw = AgentModeConfig.claudeDefaultModeRaw(in: claude)
        codexDefaultMode = AgentModeConfig.codexMode(inTOML: AgentModeConfig.readCodexConfig(at: codexConfigURL))
    }

    func setClaudeDefaultMode(_ mode: ClaudePermissionMode) {
        do {
            let url = configURL(for: .claudeCode)
            let current = try AgentHookInstaller.readSettings(at: url)
            try AgentHookInstaller.writeSettings(AgentModeConfig.settingClaudeDefaultMode(mode, in: current), to: url)
            modeError = nil
            log("Claude Code starts in \(mode.displayName) mode", symbol: mode.symbolName)
        } catch {
            modeError = error.localizedDescription
        }
        refreshDefaultModes()
    }

    func setCodexDefaultMode(_ mode: CodexPermissionMode) {
        do {
            let url = codexConfigURL
            let updated = AgentModeConfig.settingCodexMode(mode, inTOML: AgentModeConfig.readCodexConfig(at: url))
            try AgentModeConfig.writeCodexConfig(updated, to: url)
            modeError = nil
            log("Codex starts in \(mode.displayName) mode", symbol: mode.symbolName)
        } catch {
            modeError = error.localizedDescription
        }
        refreshDefaultModes()
    }

    // MARK: Claude Code status line (live plan usage)

    private(set) var statusLineStatus: ClaudeStatusLineInstaller.Status = .notInstalled
    private(set) var statusLineError: String?
    @ObservationIgnored var statusLineScriptURL = ClaudeStatusLineInstaller.defaultScriptURL()

    func installStatusLine() {
        do {
            try ClaudeStatusLineInstaller.install(settingsURL: configURL(for: .claudeCode), scriptURL: statusLineScriptURL,
                                                  port: settings.agentServerPort, token: settings.agentHookToken)
            statusLineError = nil
        } catch {
            statusLineError = error.localizedDescription
        }
        refreshHookStatus()
    }

    func uninstallStatusLine() {
        do {
            try ClaudeStatusLineInstaller.uninstall(settingsURL: configURL(for: .claudeCode), scriptURL: statusLineScriptURL)
            statusLineError = nil
        } catch {
            statusLineError = error.localizedDescription
        }
        refreshHookStatus()
    }

    func status(for agent: HookAgent) -> AgentHookInstaller.Status { hookStatus[agent] ?? .notInstalled }

    /// At least one agent is wired to NotchDeck.
    var isAnyHookInstalled: Bool { HookAgent.allCases.contains { status(for: $0) == .installed } }

    func installHook(_ agent: HookAgent) {
        do {
            try AgentHookInstaller.install(at: configURL(for: agent), agent: agent, port: settings.agentServerPort, token: settings.agentHookToken)
            hookError[agent] = nil
        } catch {
            hookError[agent] = error.localizedDescription
        }
        refreshHookStatus()
    }

    func uninstallHook(_ agent: HookAgent) {
        do {
            try AgentHookInstaller.uninstall(at: configURL(for: agent))
            hookError[agent] = nil
        } catch {
            hookError[agent] = error.localizedDescription
        }
        refreshHookStatus()
    }

    /// Sends a sample request through the real server, exactly as Claude Code would.
    func sendTestRequest(as agent: HookAgent = .claudeCode) {
        let port = settings.agentServerPort
        let token = settings.agentHookToken
        Task.detached {
            guard let url = URL(string: agent.permissionURL(port: port)) else { return }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.timeoutInterval = 300
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue(token, forHTTPHeaderField: AgentHookInstaller.tokenHeader)
            let sample: [String: Any] = [
                "hook_event_name": "PermissionRequest",
                "cwd": FileManager.default.homeDirectoryForCurrentUser.appending(path: "NotchDeck-test").path,
                "tool_name": "Bash",
                "tool_input": ["command": "echo \"Hello from NotchDeck\"", "description": "Test request (nothing will run)"],
            ]
            request.httpBody = try? JSONSerialization.data(withJSONObject: sample)
            _ = try? await URLSession.shared.data(for: request)
        }
    }
}
