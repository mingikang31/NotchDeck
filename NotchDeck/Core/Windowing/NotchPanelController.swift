import AppKit
import OSLog
import SwiftUI

/// Owns one `NotchPanel` for one display and runs its hover / click state machine.
///
///     collapsed ──hover──▶ peek ──dwell (150ms)──▶ expanded
///         ▲                 │                        │
///         └────leave────────┘◀──leave / click-out / Esc──┘
///     click on collapsed or peek ──────────────────▶ expanded
final class NotchPanelController {
    let displayID: CGDirectDisplayID
    let model: NotchViewModel
    let panel: NotchPanel

    private let settings: SettingsStore
    private let liveActivity: LiveActivityCoordinator
    private let fileTray: FileTrayStore
    private let license: LicenseManager
    private let chat: ChatStore
    private let agentHooks: AgentHookStore
    private let mirror: CameraMirrorStore
    private let terminal: TerminalSession
    private let usage: UsageStore
    private var dwellTask: Task<Void, Never>?
    private var collapseTask: Task<Void, Never>?
    /// Set when opened explicitly (menu / shortcut): pointer exit then won't auto-collapse.
    private(set) var isPinnedOpen = false
    /// The tab a module shortcut opened (AI Chat, File Tray, Mirror, an approval card). Clicking a
    /// different tab ends the pin, so the notch behaves as if it had been opened by hover.
    /// nil for the whole-notch toggle (⌃⌥N / menu), which stays pinned across tabs.
    private var pinnedModule: NotchModule?
    /// The window was ordered out and back in (handing keyboard focus back): the window controller puts it
    /// back into the always-shown space.
    var onReshown: () -> Void = {}
    /// Where the pointer is now (global coordinates). Replaceable so tests can drive the state machine.
    var pointerLocation: () -> CGPoint = { NSEvent.mouseLocation }
    /// Set after the notch closed for a Space switch / Mission Control: the pointer may still be over
    /// the notch, but it only opens again once the pointer has left and come back (a fresh hover).
    private(set) var requiresFreshHover = false
    /// Mission Control is on screen: hovering the top edge there must not open the notch.
    var isMissionControlActive = false
    /// A dropdown menu from the open notch is showing (permission modes, audio output, session picker…).
    /// Its items hang below the notch, so moving onto them must not count as leaving.
    private(set) var isMenuOpen = false
    /// A file drag is over the screen: the whole window takes it (the File Tray drop target).
    private var isFileDragActive = false
    /// After a dropdown closes the pointer is usually still where its items were (outside the notch):
    /// pointer-exit collapse waits until the pointer has come back inside once. A click outside still closes.
    private(set) var holdsUntilPointerReturns = false


    init(screen: NSScreen, displayID: CGDirectDisplayID, services: AppServices) {
        self.displayID = displayID
        self.settings = services.settings
        self.liveActivity = services.liveActivity
        self.fileTray = services.fileTray
        self.license = services.licenseManager
        self.chat = services.chat
        self.agentHooks = services.agentHooks
        self.mirror = services.mirror
        self.terminal = services.terminal
        self.usage = services.usage

        let geometry = screen.notchGeometry(preset: settings.sizePreset, position: settings.notchPosition)
        model = NotchViewModel(
            geometry: geometry,
            displayName: screen.localizedName,
            refreshRate: screen.maximumFramesPerSecond
        )
        // The window keeps one size, big enough for the tallest layout: resizing it when switching tabs made
        // the notch twitch up and down (the old frame's content showed for a frame at the new size).
        // Clicks only land on the drawn notch; the rest of the window lets them through (see
        // `updateMouseAcceptance`).
        panel = NotchPanel(contentRect: geometry.tallPanelFrame)
        // The notch is always dark (both themes), whatever the system appearance. Menus, pickers and text
        // fields are drawn by AppKit with the window's appearance and ignore SwiftUI's colors: in Light
        // mode the audio-output icon, the chat's model name and typed text came out black on black.
        panel.appearance = NSAppearance(named: .darkAqua)

        let hostingView = NotchHostingView(
            rootView: NotchPanelContent(model: model, services: services)
        )
        // Never let SwiftUI resize the window to its ideal size; the frame is ours.
        hostingView.sizingOptions = []
        hostingView.frame = NSRect(origin: .zero, size: geometry.tallPanelFrame.size)
        hostingView.autoresizingMask = [.width, .height]
        let container = NotchContainerView(frame: NSRect(origin: .zero, size: geometry.tallPanelFrame.size))
        container.addSubview(hostingView)
        panel.contentView = container

        model.onTap = { [weak self] in self?.expandFromPill() }
        model.onRequestCollapse = { [weak self] in self?.transition(to: .collapsed) }
        model.onUserSelectedModule = { [weak self] module in self?.userSelected(module) }
        panel.onEscape = { [weak self] in self?.handleEscape() }
        hostingView.onPointerActivity = { [weak self] in
            guard let self else { return }
            self.handlePointerMoved(to: self.pointerLocation())
        }

        container.dropDelegate = self
        panel.setFrame(geometry.tallPanelFrame, display: false)
        panel.orderFrontRegardless()

        // Switching tabs changes the drawn notch's height: the click area follows it.
        observeContinuously({ [weak self] in
            guard let self else { return "" }
            return "\(String(describing: self.model.selectedModule))|\(self.settings.enabledModules.map(\.rawValue))|\(self.license.isUnlocked)|\(self.agentHooks.pending.isEmpty)|\(self.model.fittedBodyHeights)|\(self.layoutOptions)"
        }) { [weak self] _ in
            guard let self else { return }
            self.updateMouseAcceptance(at: self.pointerLocation())
        }

        // The camera runs only while the Mirror tab is actually on screen: switching tabs or closing
        // the notch turns it off immediately (not after the view's fade-out).
        observeContinuously({ [weak self] in
            guard let self else { return false }
            return self.model.state == .expanded && self.activeModule == .mirror
        }) { [weak self] showingMirror in
            if !showingMirror { self?.mirror.deactivate() }
        }
    }

    var isExpanded: Bool { model.state == .expanded }

    /// Width of the live-activity wings currently beside the cutout (0 when idle).
    private var wing: CGFloat { liveActivity.wingWidth }

    /// The module the expanded notch is showing (same resolution the view uses).
    private var activeModule: NotchModule? {
        ExpandedShellView.resolvedSelection(model.selectedModule, enabled: license.isUnlocked ? settings.enabledModules : [])
    }

    /// AI Chat (and a showing approval card) get the tall layout; everything else the standard one.
    private var layout: ExpandedLayout {
        .forModule(
            activeModule,
            hasPendingApproval: !agentHooks.pending.isEmpty,
            fittedHeight: activeModule.flatMap { model.fittedBodyHeights[$0] },
            options: layoutOptions
        )
    }

    private var layoutOptions: ExpandedLayout.Options {
        ExpandedLayout.Options(
            agentStyle: settings.agentDisplayStyle,
            calendarShowsMonth: settings.calendarLayout == .agendaWithMonth,
            approvalNeedsRoom: agentHooks.current?.preview.needsRoom ?? false
        )
    }

    /// A coding agent is waiting for an answer: the open notch stays open (clicks elsewhere, the pointer
    /// leaving, Space switches, Mission Control and screen changes don't close it) until the request is
    /// answered, handed back or withdrawn. Esc (deny) and the toggle shortcut still close it.
    var holdsOpenForApproval: Bool {
        model.state == .expanded && !agentHooks.pending.isEmpty && license.isUnlocked
            && settings.enabledModules.contains(.agentHooks)
    }

    private var expandedZone: CGRect { model.geometry.interactionZone(for: .expanded, layout: layout) }

    // MARK: Screen updates

    func update(screen: NSScreen) {
        let geometry = screen.notchGeometry(preset: settings.sizePreset, position: settings.notchPosition)
        model.displayName = screen.localizedName
        model.refreshRate = screen.maximumFramesPerSecond
        guard geometry != model.geometry else { return }
        model.geometry = geometry
        panel.setFrame(geometry.tallPanelFrame, display: true)
    }

    /// The window is larger than the notch (fixed size, see init), so it takes clicks only where the notch
    /// is drawn; everywhere else they go to the app underneath, as if the window weren't there.
    /// Updated on every pointer move, state change and tab switch.
    func updateMouseAcceptance(at point: CGPoint) {
        guard !isFileDragActive else { return }
        let geometry = model.geometry
        let accepts = switch model.state {
        case .collapsed: false
        case .peek: geometry.shapeRect(for: .peek, wing: wing).insetBy(dx: -2, dy: -2).contains(point)
        case .expanded: isMenuOpen || geometry.shapeRect(for: .expanded, layout: layout).contains(point)
        }
        if panel.ignoresMouseEvents == accepts { panel.ignoresMouseEvents = !accepts }
    }

    /// Whether a click at `point` would reach the notch (tests).
    var acceptsMouse: Bool { !panel.ignoresMouseEvents }

    func close() {
        dwellTask?.cancel()
        collapseTask?.cancel()
        panel.orderOut(nil)
        panel.close()
    }

    // MARK: Pointer input (global coordinates)

    func handlePointerMoved(to point: CGPoint) {
        let geometry = model.geometry
        switch model.state {
        case .collapsed:
            let inside = geometry.interactionZone(for: .collapsed, wing: wing).contains(point)
            if requiresFreshHover {
                // Opens again only after the pointer has left the notch once.
                if !inside { requiresFreshHover = false }
                return
            }
            if inside, !isMissionControlActive {
                beginHoverIntent()
            }
        case .peek:
            if !geometry.interactionZone(for: .peek, wing: wing).contains(point) {
                transition(to: .collapsed)
            }
        case .expanded:
            if expandedZone.contains(point) {
                holdsUntilPointerReturns = false
                cancelPendingCollapse()
            } else {
                schedulePendingCollapse()
            }
        }
        updateMouseAcceptance(at: point)
    }

    func handleMouseDown(at point: CGPoint) {
        guard model.state == .expanded, !expandedZone.contains(point), !holdsOpenForApproval, !isMenuOpen else { return }
        transition(to: .collapsed)
    }

    /// A menu opened or closed in NotchDeck (NSMenu tracking). Only matters while this notch is open.
    func menuTrackingChanged(isOpen: Bool) {
        guard model.state == .expanded else {
            isMenuOpen = false
            return
        }
        isMenuOpen = isOpen
        if isOpen {
            cancelPendingCollapse()
        } else if !expandedZone.contains(pointerLocation()) {
            holdsUntilPointerReturns = true
        }
        updateMouseAcceptance(at: pointerLocation())
    }

    /// The user switched Spaces / full-screen apps (three-finger swipe) or opened Mission Control.
    /// If the pointer is on the open notch you're using it: it stays open (the notch is on every Space).
    /// Otherwise it closes (a pinned / shortcut-opened notch included) and waits for a fresh hover, so it
    /// doesn't pop open under a pointer that ends up on it. A waiting request always stays.
    func collapseForWorkspaceChange() {
        dwellTask?.cancel()
        dwellTask = nil
        guard !holdsOpenForApproval else { return }
        let pointer = pointerLocation()
        switch model.state {
        case .expanded:
            guard !expandedZone.contains(pointer) else { return }
            transition(to: .collapsed)
            requiresFreshHover = true
        case .peek:
            transition(to: .collapsed)
            requiresFreshHover = true
        case .collapsed:
            if model.geometry.interactionZone(for: .collapsed, wing: wing).contains(pointer) { requiresFreshHover = true }
        }
    }

    // MARK: Explicit control

    func toggle() {
        if model.state == .expanded {
            transition(to: .collapsed)
        } else {
            transition(to: .expanded)
            isPinnedOpen = true
            pinnedModule = nil
        }
    }

    /// A tab click: leaving the tab a shortcut pinned open makes the notch collapse on pointer exit again.
    private func userSelected(_ module: NotchModule) {
        if module == .commandRunner { focusTerminalSoon() }
        // Usage is re-read only when its tab is clicked (not on every open), to keep CPU use down.
        if module == .usage { Task { await usage.refresh() } }
        if isPinnedOpen, let pinnedModule, pinnedModule != module {
            isPinnedOpen = false
            self.pinnedModule = nil
            // The pointer may already be outside (tab clicked, then left quickly).
            if !expandedZone.contains(self.pointerLocation()) { schedulePendingCollapse() }
        }
    }

    func expandPinned(showing module: NotchModule? = nil) {
        if let module { model.selectedModule = module }
        transition(to: .expanded)
        isPinnedOpen = true
        pinnedModule = module
    }

    /// Hover or click on the collapsed notch: a waiting Claude Code request takes the stage, and a
    /// showing toast (new download, AirPods, Pomodoro) opens its tab.
    private func expandFromPill() {
        if !agentHooks.pending.isEmpty, settings.enabledModules.contains(.agentHooks) {
            model.selectedModule = .agentHooks
        } else if case .toast(let toast) = liveActivity.current {
            model.selectedModule = toast.module
        }
        transition(to: .expanded)
    }

    /// Clicking the Terminal tab puts the cursor in the terminal (like opening the AI Chat), once the
    /// tab's view is attached.
    private func focusTerminalSoon() {
        Task { [weak self] in
            for _ in 0..<10 {
                try? await Task.sleep(for: .milliseconds(40))
                guard let self, self.model.state == .expanded, self.activeModule == .commandRunner else { return }
                if self.terminal.terminalView().window === self.panel {
                    self.panel.allowsKeyFocus = true
                    self.terminal.focus()
                    return
                }
            }
        }
    }

    /// A module shortcut (Camera Mirror): open on that tab, or close if it's already showing.
    func toggleModule(_ module: NotchModule) {
        if model.state == .expanded, activeModule == module {
            transition(to: .collapsed)
        } else {
            expandPinned(showing: module)
        }
    }

    /// Escape: deny a showing Claude Code request; otherwise close the notch.
    private func handleEscape() {
        if model.state == .expanded, activeModule == .agentHooks, agentHooks.current != nil {
            agentHooks.deny()
        } else {
            transition(to: .collapsed)
        }
    }

    /// Shows the approval card. It doesn't take keyboard focus: while a card is on screen, Esc / ⌘↩ / ⌘⇧↩
    /// are system-wide shortcuts (ShortcutManager), so you keep typing in your app and the notch never
    /// has to hand focus back (that hand-back hid and re-showed the window, which made the collapse
    /// after answering stutter).
    func presentApproval() {
        requiresFreshHover = false
        expandPinned(showing: .agentHooks)
        Logger(subsystem: "com.notchdeck.NotchDeck", category: "AgentHooks").notice("Approval card shown")
    }

    /// True when this panel is showing an approval card (key routing checks this).
    var isShowingApproval: Bool {
        model.state == .expanded && activeModule == .agentHooks && agentHooks.current != nil
    }

    func collapse(ifShowing module: NotchModule) {
        guard model.state == .expanded, activeModule == module else { return }
        transition(to: .collapsed)
    }

    /// The last waiting request was answered (here, by shortcut, or in the agent itself): close, and
    /// don't spring back open under a pointer that's still on the notch.
    func collapseAfterApprovalAnswered() {
        guard model.state == .expanded, activeModule == .agentHooks else { return }
        transition(to: .collapsed)
        requiresFreshHover = true
    }

    /// The AI Chat shortcut: opens the chat, or, if the chat is already open, tucks it back
    /// into the notch.
    func toggleChat() {
        if model.state == .expanded, activeModule == .aiChat {
            transition(to: .collapsed)
        } else {
            focusChat()
        }
    }

    /// Open on AI Chat with the text field focused, without activating NotchDeck
    /// (the non-activating panel takes keyboard focus; the frontmost app stays frontmost).
    func focusChat() {
        expandPinned(showing: .aiChat)
        panel.allowsKeyFocus = true
        panel.makeKey()
        chat.requestFocus()
    }

    /// A file drag is in progress: open straight into the File Tray when it reaches the notch,
    /// so the file can be dropped in one gesture.
    func handleDragHover(at point: CGPoint) {
        // While a file drag is in flight the panel must be able to receive it even when collapsed
        // (normally collapsed = click-through). Restored on mouse-up / collapse.
        isFileDragActive = true
        if panel.ignoresMouseEvents { panel.ignoresMouseEvents = false }
        guard model.state != .expanded,
              model.geometry.interactionZone(for: .peek, wing: wing).contains(point) else { return }
        openForDrop()
    }

    /// The drag session ended (mouse-up anywhere).
    func endDragSession() {
        fileTray.isDropTargeted = false
        chat.isDropTargeted = false
        isFileDragActive = false
        updateMouseAcceptance(at: pointerLocation())
    }

    private var acceptsDrops: Bool {
        license.isUnlocked && settings.enabledModules.contains(.fileTray)
    }

    private func openForDrop() {
        model.selectedModule = .fileTray
        if model.state != .expanded { transition(to: .expanded) }
    }

    // MARK: State machine

    func transition(to newState: NotchState) {
        dwellTask?.cancel()
        dwellTask = nil
        cancelPendingCollapse()
        if newState != .expanded {
            isPinnedOpen = false
            pinnedModule = nil
            isMenuOpen = false
            holdsUntilPointerReturns = false
        } else {
            requiresFreshHover = false
        }
        guard newState != model.state else { return }

        withAnimation(NotchMotion.animation(to: newState)) {
            model.state = newState
        }
        applyWindowBehavior(for: newState)
    }

    private func applyWindowBehavior(for state: NotchState) {
        // Collapsed: fully click-through so menu bar items beside the notch keep working. Otherwise only
        // the drawn notch takes clicks.
        updateMouseAcceptance(at: pointerLocation())
        panel.level = state == .expanded ? NotchPanel.activeLevel : NotchPanel.idleLevel
        switch state {
        case .expanded:
            // May take keyboard focus, but only when a text field is clicked (becomesKeyOnlyIfNeeded).
            panel.allowsKeyFocus = true
        case .collapsed:
            if panel.isKeyWindow {
                // Hand keyboard focus back to the app the user was in.
                panel.orderOut(nil)
                panel.orderFrontRegardless()
                onReshown()
            }
            panel.allowsKeyFocus = false
        case .peek:
            break
        }
    }

    private func beginHoverIntent() {
        let delay = settings.hoverDelayMilliseconds
        guard delay > 0 else {
            transition(to: .expanded)
            return
        }
        transition(to: .peek)
        dwellTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(delay))
            guard !Task.isCancelled, let self, self.model.state == .peek else { return }
            if self.model.geometry.interactionZone(for: .peek, wing: self.wing).contains(self.pointerLocation()) {
                self.expandFromPill()
            } else {
                self.transition(to: .collapsed)
            }
        }
    }

    /// True while a text field in the notch has focus *and* holds unsent text (a chat draft, a to-do
    /// being typed). Keyboard focus alone isn't enough: the panel stays key after a text field was
    /// used, which used to block pointer-exit collapse until the user clicked outside.
    /// The Terminal tab with keyboard focus counts too (you're typing in it; a running program may
    /// still be printing): it closes on a click outside or the toggle shortcut instead.
    var isEditingDraft: Bool {
        if panel.firstResponder is NotchTerminalView { return true }
        // Stickies save as you type, so a note being edited doesn't hold the notch open.
        if activeModule == .stickies { return false }
        guard let editor = panel.firstResponder as? NSTextView else { return false }
        return !editor.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func schedulePendingCollapse() {
        guard collapseTask == nil, !isPinnedOpen, !isEditingDraft, !holdsOpenForApproval, !isMenuOpen,
              !holdsUntilPointerReturns, settings.autoCollapse == .pointerExit else { return }
        collapseTask = Task { [weak self] in
            // The user's hover close delay (Settings → General); returning inside cancels it.
            try? await Task.sleep(for: .milliseconds(self?.settings.hoverCloseDelayMilliseconds ?? SettingsStore.defaultHoverCloseDelay))
            guard !Task.isCancelled, let self else { return }
            self.collapseTask = nil
            if !self.expandedZone.contains(self.pointerLocation()), !self.isPinnedOpen, !self.isEditingDraft,
               !self.holdsOpenForApproval, !self.isMenuOpen, !self.holdsUntilPointerReturns {
                self.transition(to: .collapsed)
            }
        }
    }

    private func cancelPendingCollapse() {
        collapseTask?.cancel()
        collapseTask = nil
    }
}

// MARK: - Drop destination

extension NotchPanelController: NotchDropDelegate {
    func notchDragUpdated(_ info: NSDraggingInfo) -> NSDragOperation {
        // With the chat open, drops become message attachments instead of tray items.
        if model.state == .expanded, activeModule == .aiChat {
            let inside = expandedZone.contains(panel.convertPoint(toScreen: info.draggingLocation))
            chat.isDropTargeted = inside
            return inside ? .copy : []
        }
        guard acceptsDrops, FileTrayStore.canAccept(info.draggingPasteboard) else {
            fileTray.isDropTargeted = false
            return []
        }
        let point = panel.convertPoint(toScreen: info.draggingLocation)
        let zone = model.state == .expanded
            ? model.geometry.interactionZone(for: .expanded)
            : model.geometry.interactionZone(for: .peek, wing: wing)
        guard zone.contains(point) else {
            fileTray.isDropTargeted = false
            return []
        }
        openForDrop()
        fileTray.isDropTargeted = true
        return .copy
    }

    func notchDragExited() {
        fileTray.isDropTargeted = false
        chat.isDropTargeted = false
    }

    func notchPerformDrop(_ info: NSDraggingInfo) -> Bool {
        fileTray.isDropTargeted = false
        if model.state == .expanded, activeModule == .aiChat {
            chat.isDropTargeted = false
            return chat.attach(from: info.draggingPasteboard)
        }
        guard acceptsDrops else { return false }
        model.selectedModule = .fileTray
        return fileTray.handleDrop(pasteboard: info.draggingPasteboard)
    }
}

/// Root content for a panel's hosting view, with shared stores injected.
struct NotchPanelContent: View {
    let model: NotchViewModel
    let services: AppServices

    var body: some View {
        NotchRootView(model: model)
            .environment(\.colorScheme, .dark)
            .appServices(services)
    }
}
