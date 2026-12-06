import AppKit
import OSLog

/// Multi-screen lifecycle: one `NotchPanelController` per targeted display, rebuilt on display
/// reconfiguration and on relevant settings changes, fed by global + local mouse monitors.
final class NotchWindowController {
    private let services: AppServices
    private var controllers: [CGDirectDisplayID: NotchPanelController] = [:]
    private var eventMonitors: [Any] = []
    private var screenObserver: NSObjectProtocol?
    private var menuObservers: [NSObjectProtocol] = []
    private let dragMonitor = DragSessionMonitor()
    private let workspaceMonitor = WorkspaceTransitionMonitor()
    /// Keeps the panels on screen through Space switches (nil when off or unavailable).
    private var windowSpace: NotchWindowSpace?
    private let logger = Logger(subsystem: "com.notchdeck.NotchDeck", category: "Windowing")

    private var settings: SettingsStore { services.settings }

    init(services: AppServices) {
        self.services = services
    }

    func start() {
        applyWindowSpaceSetting()
        rebuildPanels()
        installEventMonitors()
        dragMonitor.onDragMoved = { [weak self] point in
            guard let self, self.settings.enabledModules.contains(.fileTray), self.services.licenseManager.isUnlocked else { return }
            self.controllers.values.forEach { $0.handleDragHover(at: point) }
        }
        dragMonitor.onDragEnded = { [weak self] in
            self?.controllers.values.forEach { $0.endDragSession() }
        }
        dragMonitor.start()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuildPanels() }
        }
        // Space switches / Mission Control: an open notch gets out of the way (a waiting approval stays).
        workspaceMonitor.onSpaceChanged = { [weak self] in
            self?.logger.debug("Space changed")
            self?.controllers.values.forEach { $0.collapseForWorkspaceChange() }
        }
        workspaceMonitor.onMissionControlChanged = { [weak self] active in
            self?.logger.debug("Mission Control \(active ? "opened" : "closed", privacy: .public)")
            for controller in self?.controllers.values.map({ $0 }) ?? [] {
                controller.isMissionControlActive = active
                controller.collapseForWorkspaceChange()
            }
        }
        workspaceMonitor.start()
        // Dropdowns in the open notch (Menu → NSMenu) hang below it: don't treat their items as "outside".
        for (name, isOpen) in [(NSMenu.didBeginTrackingNotification, true), (NSMenu.didEndTrackingNotification, false)] {
            menuObservers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.controllers.values.forEach { $0.menuTrackingChanged(isOpen: isOpen) }
                }
            })
        }
        observeContinuously({ [weak self] in
            "\(self?.settings.displayPolicy.rawValue ?? "")|\(self?.settings.sizePreset.rawValue ?? "")|\(self?.settings.notchPosition ?? 0.5)"
        }) { [weak self] _ in
            self?.rebuildPanels()
        }
        observeContinuously({ [weak self] in self?.settings.keepsNotchDuringSpaceSwitch ?? false }) { [weak self] _ in
            self?.applyWindowSpaceSetting()
        }
    }

    func stop() {
        dragMonitor.stop()
        workspaceMonitor.stop()
        menuObservers.forEach(NotificationCenter.default.removeObserver)
        menuObservers.removeAll()
        eventMonitors.forEach(NSEvent.removeMonitor)
        eventMonitors.removeAll()
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        controllers.values.forEach { $0.close() }
        controllers.removeAll()
        windowSpace?.invalidate()
        windowSpace = nil
    }

    /// Creates or removes the always-shown window-server space and moves the panels in or out of it.
    private func applyWindowSpaceSetting() {
        if settings.keepsNotchDuringSpaceSwitch {
            if windowSpace == nil { windowSpace = NotchWindowSpace() }
            controllers.values.forEach { windowSpace?.add($0.panel) }
        } else if let space = windowSpace {
            space.invalidate()
            windowSpace = nil
        }
    }

    // MARK: Panels

    func rebuildPanels() {
        let targets = targetScreens()
        let targetIDs = Set(targets.compactMap(\.displayID))
        var closedApprovalCard = false

        for (id, controller) in controllers where !targetIDs.contains(id) {
            closedApprovalCard = closedApprovalCard || controller.holdsOpenForApproval
            windowSpace?.remove(controller.panel)
            controller.close()
            controllers[id] = nil
        }

        for screen in targets {
            guard let id = screen.displayID else { continue }
            if let existing = controllers[id] {
                existing.update(screen: screen)
            } else {
                let controller = NotchPanelController(screen: screen, displayID: id, services: services)
                controller.isMissionControlActive = workspaceMonitor.isMissionControlActive
                windowSpace?.add(controller.panel)
                controller.onReshown = { [weak self, weak controller] in
                    guard let controller else { return }
                    self?.windowSpace?.add(controller.panel, again: true)
                }
                controllers[id] = controller
                logGeometry(for: screen)
            }
        }
        // The display showing a waiting request went away: show it on one that's still here.
        if closedApprovalCard, !services.agentHooks.pending.isEmpty, !isAnyExpanded {
            showAgentApproval()
        }
    }

    private func targetScreens() -> [NSScreen] {
        let screens = NSScreen.screens
        switch settings.displayPolicy {
        case .allDisplays:
            return screens
        case .followActiveScreen:
            let mouse = NSEvent.mouseLocation
            if let active = screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main { return [active] }
            return screens.first.map { [$0] } ?? []
        case .notchDisplay:
            if let notched = screens.first(where: \.hasHardwareNotch) { return [notched] }
            return screens.first.map { [$0] } ?? []
        }
    }

    private func logGeometry(for screen: NSScreen) {
        let g = screen.notchGeometry(preset: settings.sizePreset, position: settings.notchPosition)
        let kind = g.kind == .hardwareNotch ? "hardware-notch" : "fallback-pill"
        logger.notice("""
            display=\(screen.localizedName, privacy: .public) kind=\(kind, privacy: .public) \
            cutout=\(NSStringFromRect(g.cutout), privacy: .public) \
            panel=\(NSStringFromRect(g.panelFrame), privacy: .public)
            """)
    }

    // MARK: Explicit control

    /// Toggles the panel on the screen under the pointer (or the first panel).
    func toggleExpanded() {
        activeController()?.toggle()
    }

    func expandPinned(showing module: NotchModule? = nil) {
        activeController()?.expandPinned(showing: module)
    }

    func focusChat() {
        activeController()?.focusChat()
    }

    /// Shortcut behavior: open the chat, or close it if it's already showing.
    func toggleChat() {
        if let open = controllers.values.first(where: \.isExpanded) {
            open.toggleChat()
        } else {
            activeController()?.toggleChat()
        }
    }

    /// Shortcut behavior for a module tab: open it, or close it if it's already showing.
    func toggleModule(_ module: NotchModule) {
        if let open = controllers.values.first(where: \.isExpanded) {
            open.toggleModule(module)
        } else {
            activeController()?.toggleModule(module)
        }
    }

    /// A Claude Code approval arrived: open the notch on the card (screen under the pointer).
    func showAgentApproval() {
        if let open = controllers.values.first(where: \.isExpanded) {
            open.presentApproval()
        } else {
            activeController()?.presentApproval()
        }
    }

    func collapse(ifShowing module: NotchModule) {
        controllers.values.forEach { $0.collapse(ifShowing: module) }
    }

    func collapseAfterApprovalAnswered() {
        controllers.values.forEach { $0.collapseAfterApprovalAnswered() }
    }

    func collapseAll() {
        controllers.values.forEach { $0.transition(to: .collapsed) }
    }

    var isAnyExpanded: Bool { controllers.values.contains(where: \.isExpanded) }

    /// An approval card is on screen (the global ⌘↩ / ⌘⇧↩ shortcuts are active only then).
    var isShowingApprovalCard: Bool { controllers.values.contains(where: \.isShowingApproval) }

    private func activeController() -> NotchPanelController? {
        if settings.displayPolicy == .followActiveScreen { rebuildPanels() }
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }),
           let id = screen.displayID, let controller = controllers[id] {
            return controller
        }
        return targetScreens().first.flatMap { $0.displayID }.flatMap { controllers[$0] }
            ?? controllers.values.first
    }

    // MARK: Mouse monitoring

    private func installEventMonitors() {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseDown, .rightMouseDown]

        // Global: events going to other apps (no Accessibility permission needed for mouse events).
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            let type = event.type
            MainActor.assumeIsolated { self?.route(type) }
        }) {
            eventMonitors.append(global)
        }

        // Approval card keys: Esc denies, ⌘↩ approves, ⌘⇧↩ always allows. Handled here rather than
        // through SwiftUI shortcuts / cancelOperation, which don't reliably reach a non-activating panel.
        if let keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            guard let self, let panel = event.window as? NotchPanel,
                  let controller = self.controllers.values.first(where: { $0.panel === panel }),
                  controller.isShowingApproval,
                  let action = AgentHookStore.keyAction(keyCode: event.keyCode, modifiers: event.modifierFlags) else {
                return event
            }
            self.services.agentHooks.perform(action)
            return nil
        }) {
            eventMonitors.append(keys)
        }

        // Local: events delivered to NotchDeck itself (e.g. over our panel or Settings).
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.route(event.type)
            return event
        }) {
            eventMonitors.append(local)
        }
    }

    private func route(_ type: NSEvent.EventType) {
        let point = NSEvent.mouseLocation
        followPointerIfNeeded(point)
        for controller in controllers.values {
            switch type {
            case .leftMouseDown, .rightMouseDown:
                controller.handleMouseDown(at: point)
            default:
                controller.handlePointerMoved(to: point)
            }
        }
    }

    /// In Follow Active Screen mode, move the notch when the pointer crosses onto another display
    /// (only while collapsed, so an open notch never jumps away mid-interaction).
    private func followPointerIfNeeded(_ point: CGPoint) {
        guard settings.displayPolicy == .followActiveScreen, !isAnyExpanded,
              let current = controllers.values.first,
              !current.model.geometry.screenFrame.contains(point),
              NSScreen.screens.contains(where: { $0.frame.contains(point) }) else { return }
        rebuildPanels()
    }
}
