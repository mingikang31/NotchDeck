import Foundation
import Testing
@testable import NotchDeck

// MARK: - Permission modes

struct PermissionModeConfigTests {
    @Test func claudeDefaultModeReadsAndWrites() {
        #expect(AgentModeConfig.claudeDefaultMode(in: [:]) == .manual)
        #expect(AgentModeConfig.claudeDefaultMode(in: ["permissions": ["defaultMode": "acceptEdits"]]) == .acceptEdits)
        #expect(AgentModeConfig.claudeDefaultMode(in: ["permissions": ["defaultMode": "manual"]]) == .manual)
        #expect(AgentModeConfig.claudeDefaultMode(in: ["permissions": ["defaultMode": "bypassPermissions"]]) == nil)

        let existing: [String: Any] = ["model": "opus", "permissions": ["allow": ["Bash(npm test)"]]]
        let auto = AgentModeConfig.settingClaudeDefaultMode(.auto, in: existing)
        let permissions = auto["permissions"] as? [String: Any]
        #expect(permissions?["defaultMode"] as? String == "auto")
        #expect(permissions?["allow"] as? [String] == ["Bash(npm test)"])
        #expect(auto["model"] as? String == "opus")

        // Manual removes the key (Claude Code's own default) and keeps the rest.
        let manual = AgentModeConfig.settingClaudeDefaultMode(.manual, in: auto)
        #expect((manual["permissions"] as? [String: Any])?["defaultMode"] == nil)
        #expect((manual["permissions"] as? [String: Any])?["allow"] as? [String] == ["Bash(npm test)"])
        // …and drops an emptied `permissions`.
        let bare = AgentModeConfig.settingClaudeDefaultMode(.manual, in: ["permissions": ["defaultMode": "plan"]])
        #expect(bare["permissions"] == nil)
    }

    @Test func modeNamesMatchTheAgents() {
        #expect(ClaudePermissionMode.allCases.map(\.displayName) == ["Manual", "Edit automatically", "Plan", "Auto"])
        #expect(ClaudePermissionMode.allCases.map(\.rawValue) == ["default", "acceptEdits", "plan", "auto"])
        #expect(CodexPermissionMode.allCases.map(\.displayName) == ["Ask for approval", "Approve for me", "Full access"])
        #expect(CodexPermissionMode.approveForMe.approvalsReviewer == "auto_review")
        #expect(CodexPermissionMode.fullAccess.approvalPolicy == "never")
        #expect(CodexPermissionMode.fullAccess.sandboxMode == "danger-full-access")
    }

    private let codexConfig = """
    # My Codex settings
    model = "gpt-5.6-terra"
    notify = [
      "/path/to/notifier",
      "turn-ended",
    ]

    [plugins."github@openai-curated"]
    enabled = true

    [mcp_servers.docs]
    command = "npx"
    """

    @Test func codexModeIsAddedBeforeTheFirstTable() {
        #expect(AgentModeConfig.codexMode(inTOML: codexConfig) == .askForApproval) // Codex's defaults

        let updated = AgentModeConfig.settingCodexMode(.approveForMe, inTOML: codexConfig)
        #expect(AgentModeConfig.codexMode(inTOML: updated) == .approveForMe)
        let lines = updated.components(separatedBy: "\n")
        let policy = lines.firstIndex(of: "approval_policy = \"on-request\"") ?? .max
        let firstTable = lines.firstIndex { $0.hasPrefix("[plugins") } ?? -1
        #expect(policy < firstTable)
        #expect(lines.contains("approvals_reviewer = \"auto_review\""))
        // Everything else is untouched.
        for keep in ["# My Codex settings", "model = \"gpt-5.6-terra\"", "  \"turn-ended\",", "[mcp_servers.docs]", "command = \"npx\""] {
            #expect(lines.contains(keep), "\(keep)")
        }
        // Table keys aren't mistaken for top-level ones.
        #expect(AgentModeConfig.codexTopLevelValues(inTOML: updated)["command"] == nil)
    }

    @Test func codexModeReplacesInPlace() {
        let once = AgentModeConfig.settingCodexMode(.approveForMe, inTOML: codexConfig)
        let full = AgentModeConfig.settingCodexMode(.fullAccess, inTOML: once)
        #expect(AgentModeConfig.codexMode(inTOML: full) == .fullAccess)
        #expect(full.components(separatedBy: "approval_policy").count == 2)   // still exactly one
        #expect(full.contains("sandbox_mode = \"danger-full-access\""))
        let back = AgentModeConfig.settingCodexMode(.askForApproval, inTOML: full)
        #expect(AgentModeConfig.codexMode(inTOML: back) == .askForApproval)
    }

    @Test func codexModeOnAnEmptyFileAndCustomMixes() {
        let fresh = AgentModeConfig.settingCodexMode(.fullAccess, inTOML: "")
        #expect(AgentModeConfig.codexMode(inTOML: fresh) == .fullAccess)
        #expect(fresh.hasSuffix("\n"))
        #expect(AgentModeConfig.codexMode(inTOML: "approval_policy = \"untrusted\"\n") == nil)
        #expect(AgentModeConfig.codexMode(inTOML: "approval_policy = 'never' # yolo\nsandbox_mode = \"danger-full-access\"\n") == .fullAccess)
    }

    @Test func approvingCanSwitchTheSessionMode() throws {
        let body = try #require(AgentHookStore.responseBody(for: .approvedSwitchingMode(.acceptEdits), allowSuggestions: []))
        let decision = try #require((body["hookSpecificOutput"] as? [String: Any])?["decision"] as? [String: Any])
        #expect(decision["behavior"] as? String == "allow")
        let update = try #require((decision["updatedPermissions"] as? [[String: Any]])?.first)
        #expect(update["type"] as? String == "setMode")
        #expect(update["mode"] as? String == "acceptEdits")
        #expect(update["destination"] as? String == "session")
    }
}

// MARK: - Hook upgrade

struct HookUpgradeTests {
    /// What NotchDeck installed before the live-activity hooks existed.
    private func olderInstall(port: Int, token: String) -> [String: Any] {
        var settings = AgentHookInstaller.installing(into: ["model": "opus"], agent: .claudeCode, port: port, token: token)
        var hooks = settings["hooks"] as? [String: Any] ?? [:]
        for event in AgentHookInstaller.activityEvents { hooks[event] = nil }
        settings["hooks"] = hooks
        return settings
    }

    @Test func olderInstallsAreUpgradedOnlyForTheSamePortAndToken() {
        let old = olderInstall(port: 47823, token: "tok")
        #expect(AgentHookInstaller.status(of: old, port: 47823, token: "tok") == .needsUpdate)
        #expect(AgentHookInstaller.needsEventUpgradeOnly(old, port: 47823, token: "tok"))
        #expect(!AgentHookInstaller.needsEventUpgradeOnly(old, port: 47823, token: "other"))
        #expect(!AgentHookInstaller.needsEventUpgradeOnly(old, port: 50000, token: "tok"))

        let upgraded = AgentHookInstaller.installing(into: old, agent: .claudeCode, port: 47823, token: "tok")
        #expect(AgentHookInstaller.status(of: upgraded, port: 47823, token: "tok") == .installed)
        #expect(!AgentHookInstaller.needsEventUpgradeOnly(upgraded, port: 47823, token: "tok"))
        #expect(upgraded["model"] as? String == "opus")
        // Re-installing never duplicates NotchDeck's entries.
        let again = AgentHookInstaller.installing(into: upgraded, agent: .claudeCode, port: 47823, token: "tok")
        #expect(((again["hooks"] as? [String: Any])?["PreToolUse"] as? [[String: Any]])?.count == 1)
    }

    @Test func startingTheModuleUpgradesTheHookFile() async throws {
        let settings = SettingsStore(defaults: UserDefaults(suiteName: "NotchDeckUpgrade.\(UUID().uuidString)")!)
        settings.agentServerPort = Int.random(in: 51_000...59_000)
        settings.agentHookToken = "tok"
        let dir = FileManager.default.temporaryDirectory.appending(path: "upgrade-\(UUID().uuidString)", directoryHint: .isDirectory)
        let claudeURL = dir.appending(path: "claude/settings.json")
        try FileManager.default.createDirectory(at: claudeURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: olderInstall(port: settings.agentServerPort, token: "tok")).write(to: claudeURL)

        let store = AgentHookStore(settings: settings, configURLs: [.claudeCode: claudeURL, .codex: dir.appending(path: "codex/hooks.json")],
                                   statusLineScriptURL: dir.appending(path: "statusline.sh"))
        #expect(store.status(for: .claudeCode) == .needsUpdate)   // not on its own (init / Settings)
        store.setActive(true)
        defer { store.setActive(false) }
        #expect(store.status(for: .claudeCode) == .installed)
        #expect(FileManager.default.fileExists(atPath: claudeURL.appendingPathExtension("notchdeck-backup").path))
    }
}

// MARK: - Tool summaries

struct AgentToolSummaryTests {
    @Test func summariesReadLikeSteps() {
        #expect(AgentToolSummary.describe(toolName: "Bash", input: ["command": "npm run build"]).summary == "Run npm run build")
        #expect(AgentToolSummary.describe(toolName: "Read", input: ["file_path": "/a/b/LiveActivityView.swift"]).summary == "Read LiveActivityView.swift")
        #expect(AgentToolSummary.describe(toolName: "Edit", input: ["file_path": "/x/Battery.swift"]).summary == "Edit Battery.swift")
        #expect(AgentToolSummary.describe(toolName: "TodoWrite", input: [:]).summary == "Update plan")
        #expect(AgentToolSummary.describe(toolName: "mcp__github__create_issue", input: [:]).summary == "Use github → create_issue")
        #expect(AgentToolSummary.describe(toolName: "exec", input: ["input": #"await tools.exec_command({"cmd":"git status","yield":1})"#]).summary == "Run git status")
        #expect(AgentToolSummary.describe(toolName: "apply_patch", input: ["input": "*** Begin Patch\n*** Update File: src/a.swift\n+x\n*** End Patch"]).summary == "Edit a.swift")
        #expect(AgentToolSummary.describe(toolName: "shell", input: ["command": ["bash", "-lc", "ls -la\necho hi"]]).summary == "Run ls -la")
    }
}

// MARK: - Transcripts

struct AgentTranscriptTests {
    private func lines(_ objects: [[String: Any]]) -> [Data] {
        objects.map { try! JSONSerialization.data(withJSONObject: $0) }
    }

    @Test func claudeTranscriptBecomesAConversation() {
        let parsed = AgentTranscript.parseClaude(lines([
            ["type": "user", "uuid": "u1", "message": ["role": "user", "content": "Add a charging ring to the battery wings"]],
            ["type": "assistant", "uuid": "a1", "message": ["content": [["type": "thinking", "thinking": "Look at the view first."]]]],
            ["type": "assistant", "uuid": "a2", "message": ["content": [["type": "text", "text": "The battery wings only show the percent."]]]],
            ["type": "assistant", "uuid": "a3", "message": ["content": [["type": "tool_use", "id": "t1", "name": "Read", "input": ["file_path": "/p/LiveActivityView.swift"]]]]],
            ["type": "user", "uuid": "u2", "message": ["content": [["type": "tool_result", "tool_use_id": "t1", "content": "…"]]]],
            ["type": "assistant", "uuid": "a4", "message": ["content": [["type": "tool_use", "id": "t2", "name": "Bash", "input": ["command": "npm run build"]]]]],
            ["type": "user", "uuid": "u3", "message": ["content": [["type": "tool_result", "tool_use_id": "t2", "is_error": true, "content": "fail"]]]],
            ["type": "assistant", "uuid": "s1", "isSidechain": true, "message": ["content": [["type": "text", "text": "subagent chatter"]]]],
            ["type": "user", "uuid": "m1", "isMeta": true, "message": ["content": "<system-reminder>…</system-reminder>"]],
            ["type": "ai-title", "aiTitle": "Battery live activity"],
        ]))
        #expect(parsed.title == "Battery live activity")
        #expect(parsed.entries.count == 5)
        #expect(parsed.entries[0].kind == .prompt("Add a charging ring to the battery wings"))
        #expect(parsed.entries[1].kind == .thinking("Look at the view first."))
        #expect(parsed.entries[2].kind == .reply("The battery wings only show the percent."))
        #expect(parsed.entries[3].tool?.summary == "Read LiveActivityView.swift")
        #expect(parsed.entries[3].tool?.status == .done)
        #expect(parsed.entries[4].tool?.status == .failed)
    }

    @Test func claudeCommandsInterruptionsAndCustomTitles() {
        let parsed = AgentTranscript.parseClaude(lines([
            ["type": "user", "uuid": "c", "message": ["content": "<command-name>/review</command-name><command-args>PR 12</command-args>"]],
            ["type": "user", "uuid": "o", "message": ["content": "<local-command-stdout>ok</local-command-stdout>"]],
            ["type": "user", "uuid": "i", "message": ["content": [["type": "text", "text": "[Request interrupted by user]"]]]],
            ["type": "ai-title", "aiTitle": "Generated"],
            ["type": "custom-title", "customTitle": "My name"],
        ]))
        #expect(parsed.entries.map(\.kind) == [.prompt("/review PR 12"), .interrupted])
        #expect(parsed.title == "My name")
    }

    @Test func codexRolloutBecomesAConversation() {
        let parsed = AgentTranscript.parseCodex(lines([
            ["type": "response_item", "payload": ["type": "message", "id": "m0", "role": "user",
                                                  "content": [["type": "input_text", "text": "<environment_context>cwd</environment_context>"]]]],
            ["type": "response_item", "payload": ["type": "message", "id": "m1", "role": "user",
                                                  "content": [["type": "input_text", "text": "Fix the build"]]]],
            ["type": "response_item", "payload": ["type": "reasoning", "id": "r1", "summary": [["type": "summary_text", "text": "Check the logs"]]]],
            ["type": "response_item", "payload": ["type": "function_call", "id": "f1", "call_id": "c1", "name": "shell",
                                                  "arguments": #"{"command":["bash","-lc","make test"]}"#]],
            ["type": "response_item", "payload": ["type": "function_call_output", "call_id": "c1", "output": "ok"]],
            ["type": "response_item", "payload": ["type": "message", "id": "m2", "role": "assistant",
                                                  "content": [["type": "output_text", "text": "All green."]]]],
            ["type": "event_msg", "payload": ["type": "token_count"]],
        ]))
        #expect(parsed.entries.count == 4)
        #expect(parsed.entries[0].kind == .prompt("Fix the build"))
        #expect(parsed.entries[1].kind == .thinking("Check the logs"))
        #expect(parsed.entries[2].tool?.summary == "Run make test")
        #expect(parsed.entries[2].tool?.status == .done)
        #expect(parsed.entries[3].kind == .reply("All green."))
    }

    @Test func readsOnlyTheTailOfBigFiles() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "transcript-\(UUID().uuidString).jsonl")
        var text = ""
        for index in 0..<2000 {
            text += #"{"type":"user","uuid":"u\#(index)","message":{"content":"prompt \#(index) "# + String(repeating: "x", count: 400) + "\"}}\n"
        }
        try Data(text.utf8).write(to: url)
        let lines = AgentTranscript.tailLines(path: url.path, maxBytes: 50_000)
        #expect(lines.count < 2000 && lines.count > 50)
        // Every line returned is complete JSON (the cut first line is dropped).
        #expect(lines.allSatisfy { (try? JSONSerialization.jsonObject(with: $0)) != nil })
        let parsed = AgentTranscript.read(path: url.path, agent: .claudeCode)
        #expect(parsed.entries.last?.kind == .prompt("prompt 1999 " + String(repeating: "x", count: 400)))
    }
}

// MARK: - Sessions

struct AgentSessionStoreTests {
    private func event(_ name: String, _ extra: [String: Any] = [:]) -> [String: Any] {
        ["hook_event_name": name, "session_id": "s1", "cwd": "/Users/me/notchnook", "permission_mode": "default"]
            .merging(extra) { _, new in new }
    }

    @Test func hooksDriveTheProgress() throws {
        let store = AgentSessionStore()
        let start = Date()
        store.handle(event("UserPromptSubmit", ["prompt": "Add the charging ring"]), agent: .claudeCode, now: start)
        var session = try #require(store.sessions.first)
        #expect(session.phase == .thinking)
        #expect(session.displayTitle == "Add the charging ring")
        #expect(session.projectName == "notchnook")
        #expect(session.steps.isEmpty)

        store.handle(event("PreToolUse", ["tool_name": "Bash", "tool_use_id": "t1", "tool_input": ["command": "npm run build"]]),
                     agent: .claudeCode, now: start.addingTimeInterval(1))
        session = store.sessions[0]
        #expect(session.phase == .runningTool)
        #expect(session.steps.map(\.summary) == ["Run npm run build"])
        #expect(session.steps.first?.status == .running)

        store.handle(event("PermissionRequest", ["tool_name": "Bash", "tool_input": ["command": "npm run build"]]),
                     agent: .claudeCode, now: start.addingTimeInterval(2))
        #expect(store.sessions[0].phase == .waitingForApproval)
        store.approvalAnswered(agent: .claudeCode, sessionID: "s1", allowed: true)
        #expect(store.sessions[0].phase == .runningTool)

        store.handle(event("PostToolUse", ["tool_name": "Bash", "tool_use_id": "t1"]), agent: .claudeCode, now: start.addingTimeInterval(3))
        session = store.sessions[0]
        #expect(session.phase == .thinking)
        #expect(session.steps.first?.status == .done)

        store.handle(event("Stop", ["last_assistant_message": "Added the ring."]), agent: .claudeCode, now: start.addingTimeInterval(4))
        session = store.sessions[0]
        #expect(session.phase == .finished)
        #expect(session.latestReply == "Added the ring.")
        #expect(session.steps.map(\.status) == [.done])
    }

    @Test func deniedRequestsFailTheStep() {
        let store = AgentSessionStore()
        store.handle(event("PreToolUse", ["tool_name": "Bash", "tool_use_id": "t9", "tool_input": ["command": "rm -rf build"]]), agent: .claudeCode)
        store.handle(event("PermissionRequest"), agent: .claudeCode)
        store.approvalAnswered(agent: .claudeCode, sessionID: "s1", allowed: false)
        #expect(store.sessions[0].phase == .thinking)
        #expect(store.sessions[0].steps.first?.status == .failed)
    }

    @Test func staleWorkLooksIdleAndOldSessionsAreForgotten() {
        let store = AgentSessionStore()
        let old = Date().addingTimeInterval(-AgentSession.staleAfter - 60)
        store.handle(event("UserPromptSubmit", ["prompt": "x"]), agent: .codex, now: old)
        #expect(store.sessions[0].effectivePhase(at: Date()) == .finished)

        store.handle(["hook_event_name": "UserPromptSubmit", "session_id": "new", "prompt": "y"], agent: .claudeCode)
        #expect(store.sessions.map(\.sessionID) == ["new", "s1"])     // newest first
        #expect(store.displayedSession()?.sessionID == "new")
        #expect(store.displayedSession(pendingSessionKey: AgentSession.key(.codex, "s1"))?.agent == .codex)

        store.handle(["hook_event_name": "UserPromptSubmit", "session_id": "ancient"], agent: .claudeCode,
                     now: Date().addingTimeInterval(-AgentSessionStore.forgetAfter - 10))
        store.handle(["hook_event_name": "SessionStart", "session_id": "new"], agent: .claudeCode)
        #expect(!store.sessions.contains { $0.sessionID == "ancient" })
    }

    @Test func eventsWithoutASessionAreIgnored() {
        let store = AgentSessionStore()
        store.handle(["hook_event_name": "PreToolUse", "tool_name": "Bash"], agent: .claudeCode)
        #expect(store.sessions.isEmpty)
    }
}

// MARK: - End to end: activity events through the real server

@Suite(.serialized)
struct AgentActivityServerTests {
    @Test func activityEventsAreAnsweredAtOnceAndTracked() async throws {
        let settings = SettingsStore(defaults: UserDefaults(suiteName: "NotchDeckActivity.\(UUID().uuidString)")!)
        settings.agentServerPort = Int.random(in: 51_000...59_000)
        settings.agentChimeEnabled = false
        let dir = FileManager.default.temporaryDirectory.appending(path: "activity-\(UUID().uuidString)", directoryHint: .isDirectory)
        let store = AgentHookStore(settings: settings,
                                   configURLs: [.claudeCode: dir.appending(path: "claude/settings.json"), .codex: dir.appending(path: "codex/hooks.json")],
                                   statusLineScriptURL: dir.appending(path: "statusline.sh"))
        store.setActive(true)
        defer { store.setActive(false) }
        for _ in 0..<600 {
            if case .running = store.serverState { break }
            if case .failed = store.serverState { settings.agentServerPort = Int.random(in: 51_000...59_000) }
            try await Task.sleep(for: .milliseconds(10))
        }

        let port = settings.agentServerPort
        let token = settings.agentHookToken
        let body = try JSONSerialization.data(withJSONObject: [
            "hook_event_name": "PreToolUse", "session_id": "live", "cwd": "/tmp/project",
            "tool_name": "Read", "tool_use_id": "r1", "tool_input": ["file_path": "/tmp/project/a.swift"],
        ])
        let (status, data) = try await Task.detached {
            var request = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/notchdeck/event")!)
            request.httpMethod = "POST"
            request.setValue(token, forHTTPHeaderField: "X-NotchDeck-Token")
            request.httpBody = body
            let (data, response) = try await URLSession.shared.data(for: request)
            return ((response as? HTTPURLResponse)?.statusCode ?? 0, data)
        }.value
        #expect(status == 200)
        #expect(data.isEmpty)   // no decision: the agent carries on
        for _ in 0..<200 where store.sessions.sessions.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        #expect(store.sessions.sessions.first?.steps.first?.summary == "Read a.swift")
        #expect(store.sessions.sessions.first?.phase == .runningTool)
    }
}

// MARK: - Requests answered somewhere else (VS Code's dialog, the terminal)

@Suite(.serialized)
struct AnsweredElsewhereTests {
    private final class Server {
        let settings: SettingsStore
        let store: AgentHookStore
        let dir: URL

        init() async {
            settings = SettingsStore(defaults: UserDefaults(suiteName: "NotchDeckElsewhere.\(UUID().uuidString)")!)
            settings.agentServerPort = Int.random(in: 51_000...59_000)
            settings.agentChimeEnabled = false
            dir = FileManager.default.temporaryDirectory.appending(path: "elsewhere-\(UUID().uuidString)", directoryHint: .isDirectory)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            store = AgentHookStore(settings: settings,
                                   configURLs: [.claudeCode: dir.appending(path: "claude/settings.json"), .codex: dir.appending(path: "codex/hooks.json")],
                                   statusLineScriptURL: dir.appending(path: "statusline.sh"))
            store.setActive(true)
            for _ in 0..<600 {
                if case .running = store.serverState { break }
                if case .failed = store.serverState { settings.agentServerPort = Int.random(in: 51_000...59_000) }
                try? await Task.sleep(for: .milliseconds(10))
            }
        }

        /// POSTs and returns the response body (a permission request waits for the decision).
        func post(_ path: String, _ body: [String: Any]) -> Task<Data, Never> {
            let port = settings.agentServerPort
            let token = settings.agentHookToken
            let payload = (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
            return Task.detached {
                var request = URLRequest(url: URL(string: "http://127.0.0.1:\(port)\(path)")!)
                request.httpMethod = "POST"
                request.timeoutInterval = 20
                request.setValue(token, forHTTPHeaderField: "X-NotchDeck-Token")
                request.httpBody = payload
                return (try? await URLSession.shared.data(for: request))?.0 ?? Data("failed".utf8)
            }
        }

        func waitUntil(_ condition: () -> Bool) async {
            for _ in 0..<300 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
        }

        func stop() { store.setActive(false) }
    }

    private let request: [String: Any] = [
        "hook_event_name": "PermissionRequest", "session_id": "vs", "cwd": "/tmp/p",
        "tool_name": "Bash", "tool_input": ["command": "npm run build", "description": "Build"],
    ]

    @Test func theToolRunningMeansItWasAllowedElsewhere() async {
        let server = await Server()
        defer { server.stop() }
        let waiting = server.post("/notchdeck/permission-request", request)
        await server.waitUntil { !server.store.pending.isEmpty }
        #expect(server.store.pending.count == 1)

        // A different command finishing doesn't count…
        _ = await server.post("/notchdeck/event", ["hook_event_name": "PostToolUse", "session_id": "vs", "tool_name": "Bash",
                                                  "tool_input": ["command": "ls", "description": "List"]]).value
        #expect(server.store.pending.count == 1)
        // …the same one does: allowed in VS Code. The hook gets an empty answer (no decision).
        _ = await server.post("/notchdeck/event", ["hook_event_name": "PostToolUse", "session_id": "vs", "tool_name": "Bash",
                                                  "tool_input": ["description": "Build", "command": "npm run build"]]).value
        await server.waitUntil { server.store.pending.isEmpty }
        #expect(server.store.pending.isEmpty)
        #expect(await waiting.value.isEmpty)
        #expect(server.store.activity.first?.text.hasPrefix("Allowed in Claude Code") == true)
    }

    @Test func aNewPromptOrTheTurnEndingClearsIt() async {
        let server = await Server()
        defer { server.stop() }
        let first = server.post("/notchdeck/permission-request", request)
        await server.waitUntil { !server.store.pending.isEmpty }
        _ = await server.post("/notchdeck/event", ["hook_event_name": "UserPromptSubmit", "session_id": "other", "prompt": "hi"]).value
        #expect(server.store.pending.count == 1)                // another session: not this request
        _ = await server.post("/notchdeck/event", ["hook_event_name": "UserPromptSubmit", "session_id": "vs", "prompt": "never mind"]).value
        await server.waitUntil { server.store.pending.isEmpty }
        #expect(server.store.pending.isEmpty)
        _ = await first.value

        let second = server.post("/notchdeck/permission-request", request)
        await server.waitUntil { !server.store.pending.isEmpty }
        _ = await server.post("/notchdeck/stop", ["hook_event_name": "Stop", "session_id": "vs"]).value
        await server.waitUntil { server.store.pending.isEmpty }
        #expect(server.store.pending.isEmpty)
        _ = await second.value
    }

    @Test func aDenialInClaudeCodesDialogIsReadFromTheTranscript() async throws {
        let server = await Server()
        defer { server.stop() }
        let transcript = server.dir.appending(path: "session.jsonl")
        func line(_ object: [String: Any]) -> String {
            String(decoding: try! JSONSerialization.data(withJSONObject: object), as: UTF8.self) + "\n"
        }
        let input: [String: Any] = ["command": "npm run build", "description": "Build"]
        // An earlier identical call that already ran, then the one being asked about.
        var text = line(["type": "assistant", "uuid": "a0", "message": ["content": [["type": "tool_use", "id": "old", "name": "Bash", "input": input]]]])
        text += line(["type": "user", "uuid": "u0", "message": ["content": [["type": "tool_result", "tool_use_id": "old", "content": "ok"]]]])
        text += line(["type": "assistant", "uuid": "a1", "message": ["content": [["type": "tool_use", "id": "new", "name": "Bash", "input": input]]]])
        try Data(text.utf8).write(to: transcript)

        var body = request
        body["transcript_path"] = transcript.path
        let waiting = server.post("/notchdeck/permission-request", body)
        await server.waitUntil { !server.store.pending.isEmpty }
        try await Task.sleep(for: .milliseconds(300))
        #expect(server.store.pending.count == 1)   // the earlier call's result isn't this answer

        // The user clicks "No" in VS Code: Claude Code writes the refusal.
        let handle = try FileHandle(forWritingTo: transcript)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(line(["type": "user", "uuid": "u1", "message": ["content": [[
            "type": "tool_result", "tool_use_id": "new", "is_error": true,
            "content": "The user doesn't want to proceed with this tool use.",
        ]]]]).utf8))
        try handle.close()
        await server.waitUntil { server.store.pending.isEmpty }
        #expect(server.store.pending.isEmpty)
        #expect(await waiting.value.isEmpty)
        #expect(server.store.activity.first?.text.hasPrefix("Denied in Claude Code") == true)
    }

    @Test func transcriptMatchingUsesNameAndExactInput() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "outcomes-\(UUID().uuidString).jsonl")
        let lines: [[String: Any]] = [
            ["type": "assistant", "message": ["content": [["type": "tool_use", "id": "1", "name": "Bash", "input": ["command": "ls"]]]]],
            ["type": "assistant", "message": ["content": [["type": "tool_use", "id": "2", "name": "Bash", "input": ["command": "ls -la"]]]]],
            ["type": "assistant", "isSidechain": true, "message": ["content": [["type": "tool_use", "id": "3", "name": "Bash", "input": ["command": "ls"]]]]],
            ["type": "user", "message": ["content": [["type": "tool_result", "tool_use_id": "1", "content": "x"]]]],
            ["type": "assistant", "message": ["content": [["type": "tool_use", "id": "4", "name": "Bash", "input": ["command": "ls"]]]]],
        ]
        let text = try lines.map { String(decoding: try JSONSerialization.data(withJSONObject: $0), as: UTF8.self) }.joined(separator: "\n") + "\n"
        try Data(text.utf8).write(to: url)
        let outcomes = AgentTranscript.toolUseOutcomes(path: url.path, toolName: "Bash",
                                                       inputJSON: try JSONSerialization.data(withJSONObject: ["command": "ls"]))
        #expect(outcomes == [.init(id: "1", succeeded: true), .init(id: "4", succeeded: nil)])
    }
}

struct UsageStalenessTests {
    @Test func numbersOverAnHourOldAreNotCurrent() {
        let now = Date()
        let window = ClaudePlanStatus.Window(key: "five_hour", usedPercent: 19, resetsAt: now.addingTimeInterval(3600))
        #expect(!ClaudePlanStatus(windows: [window], fetchedAt: now.addingTimeInterval(-600)).isStale(at: now))
        #expect(ClaudePlanStatus(windows: [window], fetchedAt: now.addingTimeInterval(-3700)).isStale(at: now))
        #expect(ClaudePlanStatus(windows: [window], fetchedAt: nil).isStale(at: now))
    }
}
