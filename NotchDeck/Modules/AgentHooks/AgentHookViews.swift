import SwiftUI

/// Expanded Agent Hooks: what Claude Code / Codex are doing (Progress / Conversation / Compact styles,
/// switchable from the tab's header) and any request waiting for approval.
struct AgentHooksModuleView: View {
    let tokens: ThemeTokens

    @Environment(AgentHookStore.self) private var hooks
    @Environment(SettingsStore.self) private var settings
    @Environment(\.settingsOpener) private var settingsOpener

    var body: some View {
        let style = settings.agentDisplayStyle
        let session = hooks.sessions.displayedSession(pendingSessionKey: hooks.current?.sessionKey)
        VStack(alignment: .leading, spacing: 8) {
            AgentHeader(style: style, tokens: tokens)
            switch style {
            case .progress:
                if session == nil, let approval = hooks.current {
                    approvalCard(approval)
                } else if let session {
                    AgentProgressView(session: session, tokens: tokens)
                } else {
                    AgentEmptyView(tokens: tokens) { settingsOpener.open(.aiAgents) }
                }
            case .conversation:
                if let session {
                    AgentConversationView(session: session, tokens: tokens)
                } else if let approval = hooks.current {
                    approvalCard(approval)
                } else {
                    AgentEmptyView(tokens: tokens) { settingsOpener.open(.aiAgents) }
                }
            case .compact:
                if let approval = hooks.current {
                    approvalCard(approval)
                } else {
                    IdleAgentView(tokens: tokens) { settingsOpener.open(.aiAgents) }
                }
            }
            // Live session tokens / estimated cost, MCP servers and plan limits, next to the queue.
            if settings.usagePreferences.showsAgentStrip {
                AgentUsageStrip(tokens: tokens)
            }
        }
        .onAppear { hooks.sessions.viewAppeared() }
        .onDisappear { hooks.sessions.viewDisappeared() }
    }

    private func approvalCard(_ approval: PendingApproval) -> some View {
        ApprovalCard(approval: approval, queued: hooks.pending.count - 1, tokens: tokens)
            .id(approval.id)
            .transition(.opacity.combined(with: .move(edge: .top)))
    }
}

// MARK: - Agent identity

extension HookAgent {
    /// Claude's coral / Codex's cool blue, for names, titles and step marks.
    var tint: Color {
        switch self {
        case .claudeCode: Color(red: 0.85, green: 0.47, blue: 0.34)
        case .codex: Color(red: 0.45, green: 0.66, blue: 1.0)
        }
    }

    var symbolName: String {
        switch self {
        case .claudeCode: "asterisk"
        case .codex: "chevron.left.forwardslash.chevron.right"
        }
    }

    var shortName: String {
        switch self {
        case .claudeCode: "Claude"
        case .codex: "Codex"
        }
    }
}

// MARK: - Header

/// "Progress" title, the session picker (several sessions), the style switcher and the
/// default-permission-mode menu.
private struct AgentHeader: View {
    let style: AgentDisplayStyle
    let tokens: ThemeTokens

    @Environment(AgentHookStore.self) private var hooks
    @Environment(SettingsStore.self) private var settings

    var body: some View {
        HStack(spacing: 6) {
            Label(style.displayName, systemImage: style.symbolName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tokens.secondaryText)
            Spacer(minLength: 6)
            if hooks.sessions.sessions.count > 1 {
                SessionPicker(tokens: tokens)
            }
            ModesMenu(tokens: tokens)
            HStack(spacing: 3) {
                ForEach(AgentDisplayStyle.allCases) { option in
                    let selected = option == style
                    Button {
                        withAnimation(.smooth(duration: 0.25)) { settings.agentDisplayStyle = option }
                    } label: {
                        Image(systemName: option.symbolName)
                            .font(.system(size: 10.5, weight: .semibold))
                            .frame(width: 26, height: 22)
                            .foregroundStyle(selected ? Color.green : tokens.secondaryText)
                            .background(selected ? Color.green.opacity(0.18) : tokens.controlFill, in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help(option.displayName + ": " + option.summary)
                    .accessibilityLabel(option.displayName)
                }
            }
        }
    }
}

private struct SessionPicker: View {
    let tokens: ThemeTokens

    @Environment(AgentHookStore.self) private var hooks

    var body: some View {
        let store = hooks.sessions
        let shown = store.displayedSession(pendingSessionKey: hooks.current?.sessionKey)
        Menu {
            Button {
                store.selectedID = nil
            } label: {
                Label("Follow the latest", systemImage: store.selectedID == nil ? "checkmark" : "clock")
            }
            Divider()
            ForEach(store.sessions) { session in
                Button {
                    store.selectedID = session.id
                } label: {
                    Label("\(session.agent.shortName) · \(session.displayTitle) — \(session.projectName)",
                          systemImage: store.selectedID == session.id ? "checkmark" : session.agent.symbolName)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text("\(store.sessions.count) sessions")
                if let shown { Text("· \(shown.projectName)").lineLimit(1) }
            }
            .font(.system(size: 10, weight: .medium))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.visible)
        .fixedSize()
        .foregroundStyle(tokens.secondaryText)
        .help("Choose which session to show")
    }
}

/// The permission mode new Claude Code / Codex sessions start in.
private struct ModesMenu: View {
    let tokens: ThemeTokens

    @Environment(AgentHookStore.self) private var hooks

    var body: some View {
        Menu {
            Section("Claude Code: new sessions start in") {
                ForEach(ClaudePermissionMode.allCases) { mode in
                    Button {
                        hooks.setClaudeDefaultMode(mode)
                    } label: {
                        Label(mode.displayName, systemImage: hooks.claudeDefaultMode == mode ? "checkmark" : mode.symbolName)
                    }
                }
            }
            Section("Codex: new sessions start in") {
                ForEach(CodexPermissionMode.allCases) { mode in
                    Button {
                        hooks.setCodexDefaultMode(mode)
                    } label: {
                        Label(mode.displayName, systemImage: hooks.codexDefaultMode == mode ? "checkmark" : mode.symbolName)
                    }
                }
            }
        } label: {
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 10.5, weight: .semibold))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .frame(width: 26, height: 22)
        .background(tokens.controlFill, in: Circle())
        .foregroundStyle(tokens.secondaryText)
        .help("Permission mode for new sessions: Claude Code \(hooks.claudeDefaultMode?.displayName ?? hooks.claudeDefaultModeRaw ?? "custom"), Codex \(hooks.codexDefaultMode?.displayName ?? "custom")")
    }
}

// MARK: - Progress style

/// The session's steps (✓ as each finishes, "Thinking…" while it works) with its latest message, or the
/// request waiting for approval, beside them.
private struct AgentProgressView: View {
    let session: AgentSession
    let tokens: ThemeTokens

    @Environment(AgentHookStore.self) private var hooks

    /// Rows the steps list shows when the notch hugs its content (no request waiting).
    static let visibleRows = 5
    static let rowHeight: CGFloat = 20

    var body: some View {
        let approval = hooks.pending.first { $0.sessionKey == session.id } ?? hooks.current
        // Same rule as the notch height: a diff / file preview gets the tall layout.
        let isTall = hooks.current?.preview.needsRoom ?? false
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                SessionTitleRow(session: session, tokens: tokens)
                StepsList(session: session, waiting: approval?.sessionKey == session.id, tokens: tokens)
                    .frame(height: isTall ? nil : CGFloat(Self.visibleRows) * Self.rowHeight + 4, alignment: .top)
                    .frame(maxHeight: isTall ? .infinity : nil, alignment: .top)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Group {
                if let approval {
                    ApprovalBubble(approval: approval, queued: hooks.pending.count - 1, expanded: approval.preview.needsRoom && isTall, tokens: tokens)
                        .id(approval.id)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                } else {
                    MessageBubble(session: session, tokens: tokens)
                }
            }
            .frame(width: 250)
            .frame(maxHeight: isTall ? .infinity : nil, alignment: .top)
        }
        .animation(.smooth(duration: 0.25), value: approval?.id)
    }
}

private struct SessionTitleRow: View {
    let session: AgentSession
    let tokens: ThemeTokens

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: session.agent.symbolName)
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(session.agent.tint)
            Text(session.agent.shortName)
                .font(.system(size: 14, weight: .bold))
            Circle().fill(session.agent.tint).frame(width: 5, height: 5)
            Text(session.displayTitle)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(session.agent.tint)
                .lineLimit(1)
                .help("\(session.displayTitle) — \(session.cwd)")
        }
    }
}

private struct StepsList: View {
    let session: AgentSession
    let waiting: Bool
    let tokens: ThemeTokens

    var body: some View {
        let steps = session.steps
        let phase = session.effectivePhase(at: Date())
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    if steps.isEmpty, phase != .thinking {
                        StepRow(symbol: "circle.dotted", color: tokens.secondaryText,
                                text: emptyText(phase), dim: true, tokens: tokens)
                    }
                    ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                        let isWaiting = waiting && index == steps.count - 1 && step.status == .running
                        StepRow(
                            symbol: isWaiting ? "hand.raised.fill" : symbol(step.status),
                            color: step.status == .failed ? .red : session.agent.tint,
                            text: step.summary,
                            dim: isWaiting,
                            pulses: step.status == .running && !isWaiting,
                            tokens: tokens
                        )
                    }
                    if phase == .thinking {
                        StepRow(symbol: "play.fill", color: session.agent.tint, text: "Thinking…", pulses: true, tokens: tokens)
                    } else if phase == .finished || phase == .interrupted, !steps.isEmpty {
                        StepRow(symbol: phase == .interrupted ? "stop.circle" : "flag.checkered", color: tokens.secondaryText,
                                text: phase == .interrupted ? "Stopped" : "Finished", dim: true, tokens: tokens)
                    }
                    Color.clear.frame(height: 1).id("end")
                }
            }
            .onAppear { Task { @MainActor in proxy.scrollTo("end", anchor: .bottom) } }
            .onChange(of: steps.count) { proxy.scrollTo("end", anchor: .bottom) }
            .onChange(of: phase) { proxy.scrollTo("end", anchor: .bottom) }
        }
    }

    private func symbol(_ status: AgentToolCall.Status) -> String {
        switch status {
        case .done: "checkmark"
        case .running: "play.fill"
        case .failed: "xmark"
        }
    }

    private func emptyText(_ phase: AgentSession.Phase) -> String {
        switch phase {
        case .ready: "Ready for your prompt"
        case .finished: "Answered without using tools"
        case .interrupted: "Stopped"
        case .ended: "Session ended"
        default: "Working…"
        }
    }
}

private struct StepRow: View {
    let symbol: String
    let color: Color
    let text: String
    var dim = false
    var pulses = false
    let tokens: ThemeTokens

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(color.opacity(dim ? 0.6 : 1))
                .frame(width: 14)
                .symbolEffect(.pulse, options: .repeating, isActive: pulses)
            Text(text)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(dim ? tokens.secondaryText : tokens.primaryText)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .frame(height: AgentProgressView.rowHeight)
        .help(text)
    }
}

/// The agent's latest message (or what it's doing) in a soft bubble.
private struct MessageBubble: View {
    let session: AgentSession
    let tokens: ThemeTokens

    var body: some View {
        let phase = session.effectivePhase(at: Date())
        let text = session.latestReply ?? placeholder(phase)
        Text(text)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(tokens.primaryText.opacity(session.latestReply == nil ? 0.55 : 0.85))
            .multilineTextAlignment(.center)
            .lineLimit(5)
            .frame(maxWidth: .infinity, minHeight: 64)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(tokens.controlFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.06)))
            .help(text)
    }

    private func placeholder(_ phase: AgentSession.Phase) -> String {
        switch phase {
        case .ready: "Waiting for your prompt."
        case .thinking, .runningTool: "Working on it…"
        case .waitingForApproval: "Waiting for your approval."
        case .finished: "Done."
        case .interrupted: "Stopped."
        case .ended: "Session ended."
        }
    }
}

/// The waiting request, compact: "✋ Run command?", what it runs, and Deny / Always / Allow.
private struct ApprovalBubble: View {
    let approval: PendingApproval
    let queued: Int
    /// The notch is in its tall layout: there's room for the diff / file preview.
    let expanded: Bool
    let tokens: ThemeTokens

    var body: some View {
        let preview = approval.preview
        let tint = approval.agent.tint
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("✋").font(.system(size: 13))
                Text(Self.question(for: preview))
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if queued > 0 {
                    Text("+\(queued)")
                        .font(.system(size: 9.5, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(tokens.controlFill, in: Capsule())
                        .help("\(queued) more waiting")
                }
            }
            if expanded {
                ScrollView {
                    previewContent(preview, tint: tint)
                }
                .frame(maxHeight: .infinity)
            } else {
                previewContent(preview, tint: tint)
            }
            ApprovalButtons(approval: approval, compact: true, tokens: tokens)
        }
        .padding(12)
        .background(tokens.controlFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(tint.opacity(0.55), lineWidth: 1))
    }

    @ViewBuilder
    private func previewContent(_ preview: ToolPreview, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let primary = preview.primary {
                Text(primary)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(tint)
                    .lineLimit(expanded ? nil : 3)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if expanded {
                if let detail = preview.detail, !detail.isEmpty {
                    Text(detail).font(.system(size: 10.5)).foregroundStyle(tokens.secondaryText)
                }
                if let diff = preview.diff, !diff.isEmpty { DiffView(lines: diff) }
                if let body = preview.body {
                    Text(body)
                        .font(.system(size: 10, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(6)
                        .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
            }
        }
    }

    /// "Run command?", "Edit LiveActivityView.swift?", "Fetch a web page?"
    static func question(for preview: ToolPreview) -> String {
        switch preview.title {
        case "Run a command": return "Run command?"
        case "Edit a file", "Write a file", "Read a file":
            let verb = preview.title.split(separator: " ").first.map(String.init) ?? "Edit"
            let file = preview.primary.map { ($0 as NSString).lastPathComponent } ?? "file"
            return "\(verb) \(file)?"
        default:
            return preview.title + "?"
        }
    }
}

/// Deny / Always / Allow, plus "Allow & switch mode" and "Answer in terminal" in a menu.
private struct ApprovalButtons: View {
    let approval: PendingApproval
    let compact: Bool
    let tokens: ThemeTokens

    @Environment(AgentHookStore.self) private var hooks

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            pill("Deny", keys: "esc", fill: tokens.controlSelectedFill, foreground: tokens.primaryText) { hooks.deny() }
                .help("Deny (Esc)")
            if approval.canAlwaysAllow {
                pill("Always", keys: "⌘⇧↩", fill: tokens.controlSelectedFill, foreground: tokens.primaryText) { hooks.alwaysApprove() }
                    .help("Allow and stop asking for this (⌘⇧↩)")
            }
            pill("Allow", keys: "⌘↩", fill: approval.agent.tint, foreground: .black.opacity(0.85)) { hooks.approve() }
                .help("Allow (⌘↩)")
            Menu {
                if approval.canSwitchMode {
                    Section("Allow, then switch this session to") {
                        ForEach(ClaudePermissionMode.allCases.filter { $0 != approval.currentMode }) { mode in
                            Button {
                                hooks.approve(switchingTo: mode)
                            } label: {
                                Label(mode.displayName, systemImage: mode.symbolName)
                            }
                        }
                    }
                }
                Button {
                    hooks.handBack()
                } label: {
                    Label("Answer in the terminal instead", systemImage: "arrow.uturn.left")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 11, weight: .bold))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .frame(width: 24, height: 26)
            .background(tokens.controlSelectedFill, in: Capsule())
            .help(approval.currentMode.map { "Mode: \($0.displayName). More options" } ?? "More options")
        }
    }

    /// A button with its keyboard shortcut in small type underneath (the keys work from any app while
    /// the card is on screen; Esc while the notch has focus).
    private func pill(_ title: String, keys: String, fill: Color, foreground: Color, action: @escaping () -> Void) -> some View {
        VStack(spacing: 3) {
            Button(action: action) {
                Text(title)
                    .font(.system(size: compact ? 12 : 12.5, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 26)
                    .foregroundStyle(foreground)
                    .background(fill, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            Text(keys)
                .font(.system(size: 9, weight: .medium, design: .rounded))
                .foregroundStyle(tokens.secondaryText)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Conversation style

/// The session as a chat: prompts on the right, replies on the left, thinking and tool calls inline.
private struct AgentConversationView: View {
    let session: AgentSession
    let tokens: ThemeTokens

    @Environment(AgentHookStore.self) private var hooks

    var body: some View {
        let phase = session.effectivePhase(at: Date())
        let approval = hooks.pending.first { $0.sessionKey == session.id }
        VStack(alignment: .leading, spacing: 8) {
            SessionTitleRow(session: session, tokens: tokens)
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: 7) {
                        ForEach(session.entries.suffix(80)) { entry in
                            ConversationRow(entry: entry, agent: session.agent, tokens: tokens)
                        }
                        // The final message from the Stop hook, when the transcript doesn't have it (yet).
                        if phase == .finished, let reply = session.lastReply,
                           !session.currentTurn.contains(where: { $0.kind == .reply(reply) }) {
                            ConversationRow(entry: AgentEntry(id: "stop-reply", kind: .reply(reply)), agent: session.agent, tokens: tokens)
                        }
                        if phase == .thinking {
                            liveRow(symbol: "brain", text: "Thinking…")
                        } else if phase == .runningTool, let tool = session.activeTool,
                                  !session.entries.contains(where: { $0.tool?.id == tool.id }) {
                            liveRow(symbol: tool.symbol, text: tool.summary)
                        }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .padding(.trailing, 6)
                }
                .onAppear { Task { @MainActor in proxy.scrollTo("end", anchor: .bottom) } }
                .onChange(of: session.entries.last?.id) { proxy.scrollTo("end", anchor: .bottom) }
                .onChange(of: phase) { proxy.scrollTo("end", anchor: .bottom) }
            }
            // This session's request (or one from another session), with its diff when it has one.
            if let shown = approval ?? hooks.current {
                ApprovalBubble(approval: shown, queued: hooks.pending.count - 1, expanded: shown.preview.needsRoom, tokens: tokens)
                    .frame(maxHeight: shown.preview.needsRoom ? 210 : nil)
                    .id(shown.id)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
    }

    private func liveRow(symbol: String, text: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(session.agent.tint)
                .symbolEffect(.pulse, options: .repeating)
            Text(text)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(tokens.secondaryText)
                .lineLimit(1)
        }
    }
}

private struct ConversationRow: View {
    let entry: AgentEntry
    let agent: HookAgent
    let tokens: ThemeTokens

    var body: some View {
        switch entry.kind {
        case .prompt(let text):
            HStack {
                Spacer(minLength: 60)
                Text(text)
                    .font(.system(size: 12))
                    .lineLimit(8)
                    .textSelection(.enabled)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(agent.tint.opacity(0.28), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        case .reply(let text):
            Text(Self.markdown(text))
                .font(.system(size: 12))
                .foregroundStyle(tokens.primaryText.opacity(0.92))
                .lineLimit(14)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .thinking(let text):
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Image(systemName: "brain").font(.system(size: 9.5))
                Text(text.map { "Thought: " + $0 } ?? "Thought")
                    .font(.system(size: 11).italic())
                    .lineLimit(3)
            }
            .foregroundStyle(tokens.secondaryText)
            .help(text ?? "")
        case .tool(let call):
            HStack(spacing: 7) {
                Image(systemName: call.status == .failed ? "xmark" : (call.status == .done ? "checkmark" : "play.fill"))
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(call.status == .failed ? Color.red : agent.tint)
                    .frame(width: 12)
                Image(systemName: call.symbol).font(.system(size: 9.5)).foregroundStyle(tokens.secondaryText)
                Text(call.summary)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(tokens.primaryText.opacity(0.8))
                    .lineLimit(1)
            }
            .help(call.summary)
        case .interrupted:
            Label("Stopped by you", systemImage: "stop.circle")
                .font(.system(size: 11))
                .foregroundStyle(tokens.secondaryText)
        }
    }

    static func markdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}

// MARK: - Empty state

private struct AgentEmptyView: View {
    let tokens: ThemeTokens
    let openSettings: () -> Void

    @Environment(AgentHookStore.self) private var hooks

    var body: some View {
        let connected = HookAgent.allCases.filter { hooks.status(for: $0) == .installed }
        let stale = HookAgent.allCases.contains { hooks.status(for: $0) == .needsUpdate }
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "sparkles")
                .font(.system(size: 20, weight: .semibold))
                .frame(width: 46, height: 46)
                .background(tokens.controlFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(connected.isEmpty ? "No coding agent connected" : "No agent activity yet")
                    .font(.system(size: 13, weight: .semibold))
                Text(connected.isEmpty || stale
                     ? "Install (or update) the Claude Code / Codex hook in Settings → AI & Agents to see their steps here."
                     : "Start a task in \(connected.map(\.displayName).joined(separator: " or ")): its steps, thinking and messages appear here, and permission requests pop up for Allow / Deny.")
                    .font(.system(size: 11))
                    .foregroundStyle(tokens.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                if connected.isEmpty || stale {
                    Button("Set Up in Settings…", action: openSettings).controlSize(.small)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 110, alignment: .top)
    }
}

private struct ApprovalCard: View {
    let approval: PendingApproval
    let queued: Int
    let tokens: ThemeTokens

    @Environment(AgentHookStore.self) private var hooks

    var body: some View {
        let preview = approval.preview
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "hand.raised.fill")
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(approval.agent.displayName) wants to \(preview.title.prefix(1).lowercased() + preview.title.dropFirst())")
                        .font(.system(size: 13, weight: .semibold))
                    Text(approval.projectName.isEmpty ? approval.cwd : "\(approval.projectName) · \(approval.cwd)")
                        .font(.system(size: 10))
                        .foregroundStyle(tokens.secondaryText)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                Spacer()
                if queued > 0 {
                    Text("+\(queued) waiting")
                        .font(.system(size: 9.5, weight: .semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(tokens.controlFill, in: Capsule())
                }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if let primary = preview.primary {
                        Label {
                            Text(primary)
                                .font(.system(size: 11.5, design: .monospaced))
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        } icon: {
                            Image(systemName: preview.symbol).foregroundStyle(tokens.secondaryText)
                        }
                    }
                    if let detail = preview.detail, !detail.isEmpty {
                        Text(detail).font(.system(size: 11)).foregroundStyle(tokens.secondaryText)
                    }
                    if let diff = preview.diff, !diff.isEmpty {
                        DiffView(lines: diff)
                    }
                    if let body = preview.body {
                        Text(body)
                            .font(.system(size: 10.5, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                            .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(10)
            .background(tokens.controlFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            HStack(spacing: 8) {
                Text("No answer in 2 min → back to the terminal")
                    .font(.system(size: 9.5))
                    .foregroundStyle(tokens.secondaryText)
                    .lineLimit(1)
                Spacer()
                ApprovalButtons(approval: approval, compact: false, tokens: tokens)
                    .frame(width: approval.canAlwaysAllow ? 250 : 180)
            }
        }
    }
}

private struct DiffView: View {
    let lines: [ToolPreview.DiffLine]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                HStack(spacing: 6) {
                    Text(marker(line.kind)).frame(width: 10)
                    Text(line.text.isEmpty ? " " : line.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .font(.system(size: 10.5, design: .monospaced))
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background(background(line.kind))
                .foregroundStyle(line.kind == .context ? Color.white.opacity(0.6) : Color.white)
            }
        }
        .textSelection(.enabled)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    private func marker(_ kind: ToolPreview.DiffKind) -> String {
        switch kind {
        case .context: " "
        case .removed: "−"
        case .added: "+"
        }
    }

    private func background(_ kind: ToolPreview.DiffKind) -> Color {
        switch kind {
        case .context: Color.black.opacity(0.25)
        case .removed: Color.red.opacity(0.28)
        case .added: Color.green.opacity(0.25)
        }
    }
}

private struct IdleAgentView: View {
    let tokens: ThemeTokens
    let openSettings: () -> Void

    @Environment(AgentHookStore.self) private var hooks

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Label(statusTitle, systemImage: "circle.fill")
                    .labelStyle(StatusDotLabelStyle(color: statusColor))
                    .font(.system(size: 13, weight: .semibold))
                Text(statusDetail)
                    .font(.system(size: 11))
                    .foregroundStyle(tokens.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                if connected.isEmpty || HookAgent.allCases.contains(where: { hooks.status(for: $0) == .needsUpdate }) {
                    Button("Set Up in Settings…", action: openSettings).controlSize(.small)
                }
            }
            .frame(maxWidth: 260, alignment: .leading)

            VStack(alignment: .leading, spacing: 3) {
                Text("RECENT").font(.system(size: 9, weight: .bold)).foregroundStyle(tokens.secondaryText)
                if hooks.activity.isEmpty {
                    Text("Approvals and finished tasks will appear here.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(tokens.secondaryText)
                }
                ForEach(hooks.activity.prefix(3)) { entry in
                    HStack(spacing: 5) {
                        Image(systemName: entry.symbol).font(.system(size: 10))
                        Text(entry.text).font(.system(size: 10.5)).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(entry.date.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 9.5).monospacedDigit())
                            .foregroundStyle(tokens.secondaryText)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var connected: [HookAgent] { HookAgent.allCases.filter { hooks.status(for: $0) == .installed } }

    private var statusTitle: String {
        if case .failed = hooks.serverState { return "Hook server stopped" }
        guard !connected.isEmpty else { return "No coding agent connected" }
        guard case .running = hooks.serverState else { return "Starting…" }
        return "Watching " + connected.map(\.displayName).joined(separator: " and ")
    }

    private var statusDetail: String {
        if case .failed(let reason) = hooks.serverState { return reason }
        if let stale = HookAgent.allCases.first(where: { hooks.status(for: $0) == .needsUpdate }) {
            return "The \(stale.displayName) hook points at an old port. Update it in Settings → AI & Agents."
        }
        if let broken = HookAgent.allCases.compactMap({ agent -> String? in
            if case .unreadable(let reason) = hooks.status(for: agent) { return reason }
            return nil
        }).first { return broken }
        return connected.isEmpty
            ? "Install the Claude Code or Codex hook to approve tool use from the notch."
            : "Permission requests pop up here for Approve / Deny. When a task finishes, the notch chimes."
    }

    private var statusColor: Color {
        if case .failed = hooks.serverState { return .red }
        guard !connected.isEmpty, case .running = hooks.serverState else { return .orange }
        return .green
    }
}
