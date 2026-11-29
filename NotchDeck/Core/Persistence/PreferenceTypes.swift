import SwiftUI

/// Which displays get a notch surface.
nonisolated enum DisplayPolicy: String, CaseIterable, Identifiable, Sendable {
    /// The built-in notched display, or the menu-bar display if no notch exists.
    case notchDisplay
    /// Moves to whichever display the pointer is on.
    case followActiveScreen
    case allDisplays

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .notchDisplay: "Built-in Notch Display Only"
        case .followActiveScreen: "Follow Active Screen"
        case .allDisplays: "All Displays"
        }
    }
}

nonisolated enum AutoCollapseBehavior: String, CaseIterable, Identifiable, Sendable {
    /// Collapse shortly after the pointer leaves the expanded notch.
    case pointerExit
    /// Stay open until a click outside, Escape, or the toggle shortcut.
    case clickOutside

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .pointerExit: "When the pointer leaves"
        case .clickOutside: "When clicking outside"
        }
    }
}

nonisolated enum VisualizerStyle: String, CaseIterable, Identifiable, Sendable {
    case bars, wave, off

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .bars: "Bars"
        case .wave: "Wave"
        case .off: "Off"
        }
    }
}

nonisolated enum AccentColorChoice: String, CaseIterable, Identifiable, Sendable {
    /// Take the colors from the playing track's album art.
    case artwork
    case rose, violet, blue, teal, amber, graphite

    var id: String { rawValue }

    var displayName: String { self == .artwork ? "Match Album Art" : rawValue.capitalized }

    /// The visualizer / glow colors: the artwork's palette for `.artwork` (when there is one),
    /// otherwise this accent's own gradient, whatever is playing.
    func colors(artworkPalette: [Color]) -> [Color] {
        if self == .artwork, !artworkPalette.isEmpty { return artworkPalette }
        return gradient
    }

    var color: Color { gradient[0] }

    /// Two-stop gradient used by the ambient glow and visualizer.
    var gradient: [Color] {
        switch self {
        case .artwork, .rose: [Color(red: 1.00, green: 0.36, blue: 0.52), Color(red: 1.00, green: 0.55, blue: 0.35)]
        case .violet: [Color(red: 0.62, green: 0.40, blue: 1.00), Color(red: 1.00, green: 0.36, blue: 0.72)]
        case .blue: [Color(red: 0.25, green: 0.56, blue: 1.00), Color(red: 0.40, green: 0.85, blue: 1.00)]
        case .teal: [Color(red: 0.16, green: 0.80, blue: 0.70), Color(red: 0.35, green: 0.62, blue: 1.00)]
        case .amber: [Color(red: 1.00, green: 0.70, blue: 0.20), Color(red: 1.00, green: 0.42, blue: 0.30)]
        case .graphite: [Color(white: 0.72), Color(white: 0.42)]
        }
    }
}

/// How the System tab draws its CPU / GPU / memory overview (the three top components).
nonisolated enum SystemOverviewStyle: String, CaseIterable, Identifiable, Sendable {
    case cards, meterRows, areaGraphs, minimal

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .cards: "Cards"
        case .meterRows: "Meter rows"
        case .areaGraphs: "Area graphs"
        case .minimal: "Minimal"
        }
    }

    var summary: String {
        switch self {
        case .cards: "Three tiles: value, details and a small 2-minute sparkline."
        case .meterRows: "One aligned row per metric: a horizontal meter, the value, details and a mini trend."
        case .areaGraphs: "Tiles with the last 2 minutes as a filled area graph under the value."
        case .minimal: "Big numbers in three columns with a slim meter under each, no graph."
        }
    }
}

/// How the Agent Hooks tab shows what Claude Code / Codex are doing.
nonisolated enum AgentDisplayStyle: String, CaseIterable, Identifiable, Sendable {
    /// The current task's steps (✓ done, running, "Thinking…") with the latest message or the
    /// waiting request beside them.
    case progress
    /// The conversation as a chat: your prompts, the agent's replies, its thinking and tool calls.
    case conversation
    /// Connection status and the recent approvals log (the original layout).
    case compact

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .progress: "Progress"
        case .conversation: "Conversation"
        case .compact: "Compact"
        }
    }

    var symbolName: String {
        switch self {
        case .progress: "checklist"
        case .conversation: "bubble.left.and.bubble.right"
        case .compact: "list.bullet.rectangle"
        }
    }

    var summary: String {
        switch self {
        case .progress: "The task's steps with a check as each finishes, \"Thinking…\" while it works, and its latest message (or the waiting request) on the side."
        case .conversation: "A scrolling chat: your prompts, replies, thinking and every tool call as it happens."
        case .compact: "Connection status and recent approvals, like before."
        }
    }
}

/// Calendar tab layout.
nonisolated enum CalendarLayout: String, CaseIterable, Identifiable, Sendable {
    /// Upcoming events grouped by day.
    case agenda
    /// The same list beside a month grid (dots mark days with events; click a day to see it).
    case agendaWithMonth

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .agenda: "Upcoming list"
        case .agendaWithMonth: "List + month calendar"
        }
    }
}

/// How far ahead the Calendar module looks.
nonisolated enum CalendarRange: String, CaseIterable, Identifiable, Sendable {
    case next24Hours, next3Days, next7Days

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .next24Hours: "Next 24 hours"
        case .next3Days: "Next 3 days"
        case .next7Days: "Next 7 days"
        }
    }

    var interval: TimeInterval {
        switch self {
        case .next24Hours: 24 * 3600
        case .next3Days: 3 * 24 * 3600
        case .next7Days: 7 * 24 * 3600
        }
    }
}

nonisolated enum ChatProvider: String, CaseIterable, Codable, Sendable {
    case anthropic, gemini, openAICompatible
}

/// Every notch module, in default tab order.
nonisolated enum NotchModule: String, CaseIterable, Codable, Identifiable, Sendable {
    case media, fileTray, aiChat, agentHooks, systemMonitor, calendar, liveActivities, pomodoro, todos, clipboard, mirror,
         worldClock, usage, commandRunner, stickies

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .media: "Media"
        case .fileTray: "File Tray"
        case .aiChat: "AI Chat"
        case .agentHooks: "Agent Hooks"
        case .systemMonitor: "System"
        case .calendar: "Calendar"
        case .liveActivities: "Live Activities"
        case .pomodoro: "Pomodoro"
        case .todos: "To-Dos"
        case .clipboard: "Clipboard"
        case .mirror: "Mirror"
        case .worldClock: "World Clock"
        case .usage: "Usage"
        case .commandRunner: "Terminal"
        case .stickies: "Stickies"
        }
    }

    var symbolName: String {
        switch self {
        case .media: "play.circle.fill"
        case .fileTray: "tray.fill"
        case .aiChat: "sparkles"
        case .agentHooks: "terminal.fill"
        case .systemMonitor: "cpu"
        case .calendar: "calendar"
        case .liveActivities: "bolt.fill"
        case .pomodoro: "timer"
        case .todos: "checklist"
        case .clipboard: "doc.on.clipboard"
        case .mirror: "camera.fill"
        case .worldClock: "globe"
        case .usage: "chart.bar.fill"
        case .commandRunner: "apple.terminal"
        case .stickies: "note.text"
        }
    }

    /// Latest roadmap phase that has shipped; modules at or below it are functional.
    static let shippedThroughPhase = 7

    /// Modules from a later phase that have already shipped.
    static let shippedEarly: Set<NotchModule> = []

    var isAvailable: Bool { phase <= Self.shippedThroughPhase || Self.shippedEarly.contains(self) }

    /// Roadmap phase in which the module ships.
    var phase: Int {
        switch self {
        case .media, .fileTray, .calendar: 3
        case .aiChat: 4
        case .agentHooks: 5
        case .systemMonitor, .liveActivities, .pomodoro, .todos, .clipboard, .mirror: 6
        case .worldClock, .usage, .commandRunner, .stickies: 7   // additions after the original spec
        }
    }
}

nonisolated struct ModuleConfiguration: Codable, Equatable, Identifiable, Sendable {
    var module: NotchModule
    var isEnabled: Bool

    var id: NotchModule { module }

    static let defaults: [ModuleConfiguration] = NotchModule.allCases.map { ModuleConfiguration(module: $0, isEnabled: true) }

    /// Keeps the stored order, drops unknown entries, and appends modules added in newer versions.
    static func reconciled(_ stored: [ModuleConfiguration]) -> [ModuleConfiguration] {
        var seen = Set<NotchModule>()
        var result = stored.filter { seen.insert($0.module).inserted }
        for module in NotchModule.allCases where !seen.contains(module) {
            result.append(ModuleConfiguration(module: module, isEnabled: true))
        }
        return result
    }
}

/// Parts of the Usage tab that can be shown or hidden (Settings → AI & Agents → Usage).
nonisolated enum UsageSection: String, Codable, CaseIterable, Identifiable, Sendable {
    case byModel, planLimits, mcpServers, costNote

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .byModel: "Breakdown by model"
        case .planLimits: "Plan limits"
        case .mcpServers: "MCP servers"
        case .costNote: "Note on estimates"
        }
    }
}

/// What the one-line usage strip under the Agent Hooks queue shows.
nonisolated enum AgentStripItem: String, Codable, CaseIterable, Identifiable, Sendable {
    case activeSession, mcpInUse, todayTotals, planLimits

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .activeSession: "Active session tokens and cost"
        case .mcpInUse: "MCP servers in use"
        case .todayTotals: "Today's totals"
        case .planLimits: "Plan limits"
        }
    }
}

/// Usage tab customization.
nonisolated struct UsagePreferences: Codable, Equatable, Sendable {
    var sources: Set<UsageSource> = Set(UsageSource.allCases)
    var sections: Set<UsageSection> = Set(UsageSection.allCases)
    var showsAgentStrip = true
    var stripItems: Set<AgentStripItem> = Set(AgentStripItem.allCases)
    /// "today", "week" or "month".
    var defaultRange = "today"

    func shows(_ source: UsageSource) -> Bool { sources.contains(source) }
    func shows(_ section: UsageSection) -> Bool { sections.contains(section) }
    func strip(_ item: AgentStripItem) -> Bool { showsAgentStrip && stripItems.contains(item) }

    /// Tolerates fields added in later versions (missing keys keep their defaults).
    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = UsagePreferences()
        sources = try c.decodeIfPresent(Set<UsageSource>.self, forKey: .sources) ?? defaults.sources
        sections = try c.decodeIfPresent(Set<UsageSection>.self, forKey: .sections) ?? defaults.sections
        showsAgentStrip = try c.decodeIfPresent(Bool.self, forKey: .showsAgentStrip) ?? defaults.showsAgentStrip
        stripItems = try c.decodeIfPresent(Set<AgentStripItem>.self, forKey: .stripItems) ?? defaults.stripItems
        defaultRange = try c.decodeIfPresent(String.self, forKey: .defaultRange) ?? defaults.defaultRange
    }
}
