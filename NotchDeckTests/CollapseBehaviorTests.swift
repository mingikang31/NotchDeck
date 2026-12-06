import AppKit
import Foundation
import Testing
@testable import NotchDeck

/// Drives the real panel controller's hover / collapse state machine with a simulated pointer.
///
/// Regression for "sometimes the notch doesn't collapse when the pointer leaves": once the panel had
/// keyboard focus (after using a text field, or opening the chat by shortcut), pointer-exit collapse
/// was skipped until a click outside, even after switching to a tab with no text field.
///
/// The panels are kept off screen (ordered out, never made key), so running the tests never shows a
/// notch, eats a click, or takes keyboard focus from the app you're using.
@Suite(.serialized)
struct CollapseBehaviorTests {
    private final class Harness {
        let defaultsName = "NotchDeckCollapse.\(UUID().uuidString)"
        let container: DependencyContainer
        let controller: NotchPanelController
        var pointer: CGPoint = .zero

        init() throws {
            let defaults = UserDefaults(suiteName: defaultsName)!
            container = DependencyContainer(defaults: defaults, secureStore: InMemorySecureStore())
            let screen = try #require(NSScreen.main)
            controller = NotchPanelController(screen: screen, displayID: try #require(screen.displayID), services: container.services)
            controller.panel.orderOut(nil)
            controller.panel.alphaValue = 0
            pointer = inside
            controller.pointerLocation = { [unowned self] in self.pointer }
        }

        var inside: CGPoint {
            let shape = controller.model.geometry.shapeRect(for: .expanded)
            return CGPoint(x: shape.midX, y: shape.midY)
        }

        /// On the collapsed notch (the hover zone).
        var notchCenter: CGPoint {
            let zone = controller.model.geometry.interactionZone(for: .collapsed)
            return CGPoint(x: zone.midX, y: zone.midY)
        }

        var outside: CGPoint {
            let screen = controller.model.geometry.screenFrame
            return CGPoint(x: screen.midX, y: screen.minY + 40)
        }

        func move(to point: CGPoint) {
            pointer = point
            controller.handlePointerMoved(to: point)
        }

        /// A text field in the notch with focus and this text in it.
        func focusTextField(containing text: String) throws -> NSTextView {
            let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 100, height: 20))
            controller.panel.contentView?.addSubview(field)
            controller.panel.makeFirstResponder(field)
            let editor = try #require(controller.panel.firstResponder as? NSTextView)
            editor.string = text
            return editor
        }

        /// Waits for the collapse (hover close delay, 200 ms by default; slower when the parallel test run keeps the main thread busy).
        func expectCollapses(sourceLocation: SourceLocation = #_sourceLocation) async throws {
            for _ in 0..<60 where controller.model.state != .collapsed {
                try await Task.sleep(for: .milliseconds(50))
            }
            #expect(controller.model.state == .collapsed, sourceLocation: sourceLocation)
        }

        /// Gives a (wrong) collapse ample time to happen, then checks the notch is still open.
        func expectStaysOpen(sourceLocation: SourceLocation = #_sourceLocation) async throws {
            try await Task.sleep(for: .milliseconds(1200))
            #expect(controller.model.state == .expanded, sourceLocation: sourceLocation)
        }

        func tearDown() {
            controller.close()
            UserDefaults().removePersistentDomain(forName: defaultsName)
        }
    }

    @Test func hoverOpenedNotchCollapsesWhenPointerLeaves() async throws {
        let h = try Harness()
        defer { h.tearDown() }
        h.controller.model.onTap()
        #expect(h.controller.model.state == .expanded)
        h.move(to: h.outside)
        try await h.expectCollapses()
    }

    @Test func hoverCloseDelayIsHonored() async throws {
        let h = try Harness()
        defer { h.tearDown() }
        h.container.settings.hoverCloseDelayMilliseconds = 500
        h.controller.model.onTap()
        h.move(to: h.outside)
        try await Task.sleep(for: .milliseconds(250))
        #expect(h.controller.model.state == .expanded)   // still within the delay
        try await h.expectCollapses()                     // closes once it has passed
    }

    @Test func comingBackWithinTheCloseDelayKeepsItOpen() async throws {
        let h = try Harness()
        defer { h.tearDown() }
        h.container.settings.hoverCloseDelayMilliseconds = 500
        h.controller.model.onTap()
        h.move(to: h.outside)
        try await Task.sleep(for: .milliseconds(150))
        h.move(to: h.inside)
        try await h.expectStaysOpen()
    }

    @Test func zeroCloseDelayClosesRightAway() async throws {
        let h = try Harness()
        defer { h.tearDown() }
        h.container.settings.hoverCloseDelayMilliseconds = 0
        h.controller.model.onTap()
        h.move(to: h.outside)
        try await h.expectCollapses()
    }

    @Test func returningInsideCancelsTheCollapse() async throws {
        let h = try Harness()
        defer { h.tearDown() }
        h.controller.model.onTap()
        h.move(to: h.outside)
        h.move(to: h.inside)
        try await h.expectStaysOpen()
    }

    /// The old bug: a text field that had been used (now empty) kept the notch open on pointer exit.
    @Test func usedButEmptyTextFieldDoesNotBlockCollapse() async throws {
        let h = try Harness()
        defer { h.tearDown() }
        h.controller.model.onTap()
        _ = try h.focusTextField(containing: "")
        h.move(to: h.outside)
        try await h.expectCollapses()
    }

    @Test func unsentDraftKeepsItOpenUntilEmptied() async throws {
        let h = try Harness()
        defer { h.tearDown() }
        h.controller.model.onTap()
        let editor = try h.focusTextField(containing: "half-written question")
        #expect(h.controller.isEditingDraft)

        h.move(to: h.outside)
        try await h.expectStaysOpen()

        editor.string = "   "       // sent / cleared (whitespace only counts as empty)
        h.move(to: h.outside.applying(.init(translationX: 5, y: 0)))
        try await h.expectCollapses()
    }

    @Test func focusedTerminalKeepsItOpen() async throws {
        let h = try Harness()
        defer { h.tearDown() }
        h.controller.model.onTap()
        let session = TerminalSession()
        let terminal = session.terminalView()
        h.controller.panel.contentView?.addSubview(terminal)
        h.controller.panel.makeFirstResponder(terminal)
        defer { terminal.send(txt: "exit\r") }
        #expect(h.controller.isEditingDraft)
        h.move(to: h.outside)
        try await h.expectStaysOpen()
        h.controller.handleMouseDown(at: h.outside)   // a click outside still closes it
        #expect(h.controller.model.state == .collapsed)
    }

    @Test func chatShortcutStaysOpenUntilAnotherTabIsClicked() async throws {
        let h = try Harness()
        defer { h.tearDown() }
        h.controller.expandPinned(showing: .aiChat)   // what the Open AI Chat shortcut does (minus focus)
        #expect(h.controller.isPinnedOpen)
        h.move(to: h.outside)
        try await h.expectStaysOpen()                 // shortcut-opened chat stays put

        h.move(to: h.inside)
        h.controller.model.selectedModule = .media
        h.controller.model.onUserSelectedModule(.media) // user clicks the Media tab
        #expect(!h.controller.isPinnedOpen)
        h.move(to: h.outside)
        try await h.expectCollapses()                 // now behaves like a hover-opened notch
    }

    @Test func tabClickWithPointerAlreadyOutsideStillCollapses() async throws {
        let h = try Harness()
        defer { h.tearDown() }
        h.controller.expandPinned(showing: .aiChat)
        h.pointer = h.outside                         // clicked, then left before any further move event
        h.controller.model.onUserSelectedModule(.calendar)
        try await h.expectCollapses()
    }

    @Test func clickingTheSameTabKeepsThePin() async throws {
        let h = try Harness()
        defer { h.tearDown() }
        h.controller.expandPinned(showing: .aiChat)
        h.controller.model.onUserSelectedModule(.aiChat)
        #expect(h.controller.isPinnedOpen)
    }

    @Test func notchToggleShortcutStaysPinnedAcrossTabs() async throws {
        let h = try Harness()
        defer { h.tearDown() }
        h.controller.toggle()      // ⌃⌥N
        h.controller.model.onUserSelectedModule(.calendar)
        #expect(h.controller.isPinnedOpen)
        h.move(to: h.outside)
        try await h.expectStaysOpen()
        h.controller.toggle()
        #expect(h.controller.model.state == .collapsed)
    }

    @Test func clickOutsideModeIgnoresPointerExit() async throws {
        let h = try Harness()
        defer { h.tearDown() }
        h.container.settings.autoCollapse = .clickOutside
        h.controller.model.onTap()
        h.move(to: h.outside)
        try await h.expectStaysOpen()
        h.controller.handleMouseDown(at: h.outside)
        #expect(h.controller.model.state == .collapsed)
    }

    // MARK: Spaces / Mission Control

    @Test func spaceSwitchKeepsANotchYoureUsingOpen() async throws {
        let h = try Harness()
        defer { h.tearDown() }
        h.controller.model.onTap()
        h.move(to: h.inside)                                  // working in the notch, then a three-finger swipe
        h.controller.collapseForWorkspaceChange()
        #expect(h.controller.model.state == .expanded)       // no close a second after the switch
        try await h.expectStaysOpen()
    }

    @Test func spaceSwitchClosesAPinnedNotchThePointerLeft() async throws {
        let h = try Harness()
        defer { h.tearDown() }
        h.container.settings.hoverDelayMilliseconds = 0
        h.controller.toggle()                                 // opened by shortcut: pointer-exit doesn't close it
        h.move(to: h.outside)
        h.controller.collapseForWorkspaceChange()
        #expect(h.controller.model.state == .collapsed)
        // The pointer lands on the notch after the switch: it doesn't spring open by itself…
        h.pointer = h.notchCenter
        h.controller.collapseForWorkspaceChange()             // (a second notification, e.g. Mission Control closing)
        h.move(to: h.notchCenter)
        #expect(h.controller.model.state == .collapsed)
        // …leaving and coming back opens it as usual.
        h.move(to: h.outside)
        h.move(to: h.notchCenter)
        #expect(h.controller.model.state == .expanded)
    }

    // MARK: Fixed-size window, clicks only on the drawn notch

    @Test func clicksReachOnlyTheDrawnNotch() async throws {
        let h = try Harness()
        defer { h.tearDown() }
        h.move(to: h.outside)
        #expect(!h.controller.acceptsMouse)                  // collapsed: everything passes through
        let frame = h.controller.panel.frame
        h.controller.model.selectedModule = .media             // standard height
        h.controller.model.onTap()
        h.move(to: h.inside)
        #expect(h.controller.acceptsMouse)
        // Below the standard-height notch but inside the (tall, fixed) window: passes through.
        let geometry = h.controller.model.geometry
        let belowNotch = CGPoint(x: geometry.shapeRect(for: .expanded).midX, y: geometry.shapeRect(for: .expanded).minY - 20)
        #expect(frame.contains(belowNotch))
        h.pointer = belowNotch
        h.controller.updateMouseAcceptance(at: belowNotch)
        #expect(!h.controller.acceptsMouse)
        // Switching to a tall tab never resizes the window.
        h.controller.model.selectedModule = .aiChat
        try await Task.sleep(for: .milliseconds(50))
        #expect(h.controller.panel.frame == frame)
        #expect(frame == geometry.tallPanelFrame)
    }

    @Test func hoverDoesNothingDuringMissionControl() async throws {
        let h = try Harness()
        defer { h.tearDown() }
        h.container.settings.hoverDelayMilliseconds = 0
        h.move(to: h.outside)
        h.controller.isMissionControlActive = true
        h.move(to: h.notchCenter)
        #expect(h.controller.model.state == .collapsed)
        h.controller.isMissionControlActive = false
        h.move(to: h.outside)
        h.move(to: h.notchCenter)
        #expect(h.controller.model.state == .expanded)
    }

    // MARK: Dropdown menus

    @Test func anOpenDropdownDoesntCountAsLeaving() async throws {
        let h = try Harness()
        defer { h.tearDown() }
        h.controller.model.onTap()
        h.controller.menuTrackingChanged(isOpen: true)      // e.g. the permission-mode or audio-output menu
        h.move(to: h.outside)                                // its lower items hang below the notch
        h.controller.handleMouseDown(at: h.outside)          // clicking one of them
        try await h.expectStaysOpen()
        h.controller.menuTrackingChanged(isOpen: false)      // picked: the pointer is still down there
        h.move(to: h.outside)
        try await h.expectStaysOpen()
        h.move(to: h.inside)                                 // back on the notch: normal again
        h.move(to: h.outside)
        try await h.expectCollapses()
    }

    @Test func aClickOutsideStillClosesAfterADropdown() async throws {
        let h = try Harness()
        defer { h.tearDown() }
        h.controller.model.onTap()
        h.controller.menuTrackingChanged(isOpen: true)
        h.controller.menuTrackingChanged(isOpen: false)
        h.controller.handleMouseDown(at: h.outside)
        #expect(h.controller.model.state == .collapsed)
    }

    @Test func answeringClosesWithoutSpringingBackOpen() async throws {
        let h = try Harness()
        defer { h.tearDown() }
        h.container.settings.hoverDelayMilliseconds = 0
        h.controller.expandPinned(showing: .agentHooks)       // what presentApproval does (no keyboard focus)
        #expect(!h.controller.panel.isKeyWindow)
        h.move(to: h.notchCenter)                             // the pointer happens to be on the notch
        h.controller.collapseAfterApprovalAnswered()          // the last request was answered
        #expect(h.controller.model.state == .collapsed)
        h.move(to: h.notchCenter)
        #expect(h.controller.model.state == .collapsed)       // no immediate re-open under the pointer
        h.move(to: h.outside)
        h.move(to: h.notchCenter)
        #expect(h.controller.model.state == .expanded)        // a fresh hover opens it as usual
        // Another tab showing: answering elsewhere doesn't close what you're looking at.
        h.controller.model.selectedModule = .calendar
        h.controller.collapseAfterApprovalAnswered()
        #expect(h.controller.model.state == .expanded)
    }

    // MARK: A waiting agent request keeps the notch open

    @Test func waitingRequestKeepsTheNotchOpenUntilAnswered() async throws {
        let h = try Harness()
        defer { h.tearDown() }
        let hooks = h.container.services.agentHooks
        let settings = h.container.settings
        settings.agentServerPort = Int.random(in: 51_000...59_000)
        settings.agentChimeEnabled = false
        hooks.setActive(true)
        defer { hooks.setActive(false) }
        for _ in 0..<600 {
            if case .running = hooks.serverState { break }
            if case .failed = hooks.serverState { settings.agentServerPort = Int.random(in: 51_000...59_000) }
            try await Task.sleep(for: .milliseconds(10))
        }
        let port = settings.agentServerPort
        let token = settings.agentHookToken
        let body = try JSONSerialization.data(withJSONObject: [
            "hook_event_name": "PermissionRequest", "session_id": "s", "cwd": "/tmp/p",
            "tool_name": "Bash", "tool_input": ["command": "npm run build"],
        ])
        let request = Task.detached {
            var request = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/notchdeck/permission-request")!)
            request.httpMethod = "POST"
            request.timeoutInterval = 30
            request.setValue(token, forHTTPHeaderField: "X-NotchDeck-Token")
            request.httpBody = body
            _ = try? await URLSession.shared.data(for: request)
        }
        for _ in 0..<300 where hooks.pending.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!hooks.pending.isEmpty)

        h.controller.transition(to: .expanded)
        #expect(h.controller.holdsOpenForApproval)
        h.controller.handleMouseDown(at: h.outside)          // a click elsewhere (an alert, another app)
        h.controller.collapseForWorkspaceChange()            // a Space switch / Mission Control
        h.move(to: h.outside)                                // the pointer leaving
        try await h.expectStaysOpen()

        hooks.deny()
        _ = await request.value
        #expect(!h.controller.holdsOpenForApproval)
        h.controller.handleMouseDown(at: h.outside)
        #expect(h.controller.model.state == .collapsed)
    }
}

struct ShortcutHintTests {
    @Test func describesTheRecordedShortcut() {
        let description = ShortcutAction.openAIChat.currentShortcutDescription
        #expect(description == nil || description?.isEmpty == false)
        #expect(ShortcutAction.didChangeNotification.rawValue == "KeyboardShortcuts_shortcutByNameDidChange")
    }
}
