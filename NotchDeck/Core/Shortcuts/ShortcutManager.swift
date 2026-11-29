import KeyboardShortcuts
import OSLog

extension KeyboardShortcuts.Name {
    static let toggleNotch = Self("toggleNotch", initial: .init(.n, modifiers: [.control, .option]))
    static let openAIChat = Self("openAIChat", initial: .init(.space, modifiers: [.option]))
    static let togglePlayPause = Self("togglePlayPause")
    static let openFileTray = Self("openFileTray")
    static let togglePomodoro = Self("togglePomodoro")
    static let toggleCameraMirror = Self("toggleCameraMirror")
    static let approveAgentRequest = Self("approveAgentRequest")
    // Not user-configurable: active only while an approval card is on screen (see ShortcutManager).
    static let approvalCardApprove = Self("approvalCardApprove", initial: .init(.return, modifiers: [.command]))
    static let approvalCardAlwaysAllow = Self("approvalCardAlwaysAllow", initial: .init(.return, modifiers: [.command, .shift]))
    static let approvalCardDeny = Self("approvalCardDeny", initial: .init(.escape))
}

/// Every user-configurable global shortcut.
enum ShortcutAction: CaseIterable, Identifiable {
    case toggleNotch, openAIChat, togglePlayPause, openFileTray, togglePomodoro, toggleCameraMirror, approveAgentRequest

    var id: Self { self }

    var name: KeyboardShortcuts.Name {
        switch self {
        case .toggleNotch: .toggleNotch
        case .openAIChat: .openAIChat
        case .togglePlayPause: .togglePlayPause
        case .openFileTray: .openFileTray
        case .togglePomodoro: .togglePomodoro
        case .toggleCameraMirror: .toggleCameraMirror
        case .approveAgentRequest: .approveAgentRequest
        }
    }

    var title: String {
        switch self {
        case .toggleNotch: "Toggle Notch Expand / Collapse"
        case .openAIChat: "Open / Close AI Chat"
        case .togglePlayPause: "Play / Pause Media"
        case .openFileTray: "Open File Tray"
        case .togglePomodoro: "Start / Pause Pomodoro"
        case .toggleCameraMirror: "Toggle Camera Mirror"
        case .approveAgentRequest: "Approve Pending Agent Request"
        }
    }

    /// The module this shortcut drives, if it isn't built yet.
    var pendingModule: NotchModule? {
        guard let module, !module.isAvailable else { return nil }
        return module
    }

    var module: NotchModule? {
        switch self {
        case .toggleNotch: nil
        case .openAIChat: .aiChat
        case .togglePlayPause: .media
        case .openFileTray: .fileTray
        case .togglePomodoro: .pomodoro
        case .toggleCameraMirror: .mirror
        case .approveAgentRequest: .agentHooks
        }
    }
}

/// Registers global hotkeys (Carbon hot keys via KeyboardShortcuts; no Accessibility permission).
final class ShortcutManager {
    private let perform: (ShortcutAction) -> Void
    private let approvalKey: (AgentHookStore.KeyAction) -> Void
    private let logger = Logger(subsystem: "com.notchdeck.NotchDeck", category: "Shortcuts")
    private var approvalKeysActive = false

    static let approvalCardNames: [KeyboardShortcuts.Name] = [.approvalCardApprove, .approvalCardAlwaysAllow, .approvalCardDeny]

    init(perform: @escaping (ShortcutAction) -> Void, approvalKey: @escaping (AgentHookStore.KeyAction) -> Void = { _ in }) {
        self.perform = perform
        self.approvalKey = approvalKey
    }

    func register() {
        for action in ShortcutAction.allCases {
            KeyboardShortcuts.onKeyDown(for: action.name) { [weak self] in
                self?.logger.debug("Shortcut fired: \(action.title, privacy: .public)")
                self?.perform(action)
            }
        }
        // Esc / ⌘↩ / ⌘⇧↩ answer an approval card from any app, but only while the card is on screen:
        // disabled before their handlers exist, so they're never taken from other apps otherwise.
        KeyboardShortcuts.disable(Self.approvalCardNames)
        KeyboardShortcuts.onKeyDown(for: .approvalCardApprove) { [weak self] in self?.approvalKey(.approve) }
        KeyboardShortcuts.onKeyDown(for: .approvalCardAlwaysAllow) { [weak self] in self?.approvalKey(.alwaysApprove) }
        KeyboardShortcuts.onKeyDown(for: .approvalCardDeny) { [weak self] in self?.approvalKey(.deny) }
    }

    /// Turns the approval card's ⌘↩ / ⌘⇧↩ into system-wide shortcuts (true) or releases them.
    func setApprovalKeysActive(_ active: Bool) {
        guard active != approvalKeysActive else { return }
        approvalKeysActive = active
        if active {
            KeyboardShortcuts.enable(Self.approvalCardNames)
        } else {
            KeyboardShortcuts.disable(Self.approvalCardNames)
        }
        logger.debug("Approval card keys \(active ? "on" : "off", privacy: .public)")
    }

    static func restoreDefaults() {
        KeyboardShortcuts.reset(ShortcutAction.allCases.map(\.name))
    }
}

extension ShortcutAction {
    /// Posted by KeyboardShortcuts whenever a recorder changes a shortcut. (The library's constant is
    /// internal; the name is part of its stable behavior and is what its own views observe.)
    static let didChangeNotification = Notification.Name("KeyboardShortcuts_shortcutByNameDidChange")

    /// The key combination as macOS menus show it ("⌥Space"), or nil when none is recorded.
    var currentShortcutDescription: String? {
        KeyboardShortcuts.getShortcut(for: name)?.description
    }
}
