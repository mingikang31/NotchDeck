import AppKit
import Foundation
import Testing
@testable import NotchDeck

// MARK: - Prompts without the IDE's context

struct AgentPromptTextTests {
    @Test func vsCodeContextIsRemoved() {
        // Exactly what the VS Code extension sent with a real prompt (shown as a lingering bubble before).
        let raw = """
        <ide_opened_file>The user opened the file /Users/me/NotchDeck/Scripts/license-keygen.swift in the IDE. \
        This may or may not be related to the current task.</ide_opened_file>
        Also for the stickies, the paste from clipboard short cut from keyboard is buggy, check it.
        """
        #expect(AgentPromptText.typed(raw) == "Also for the stickies, the paste from clipboard short cut from keyboard is buggy, check it.")
        let selection = "<ide_selection>let x = 1</ide_selection>Explain this\n<browser_instruction># Claude in Chrome\nlong text</browser_instruction>"
        #expect(AgentPromptText.typed(selection) == "Explain this")
        #expect(AgentPromptText.typed("<ide_opened_file>only context</ide_opened_file>") == nil)
        #expect(AgentPromptText.typed("<system-reminder>x</system-reminder>\n  ") == nil)
    }

    @Test func typedAndPastedTextStays() {
        #expect(AgentPromptText.typed("Fix the <div> in index.html") == "Fix the <div> in index.html")
        #expect(AgentPromptText.typed("<pasted_content id=\"a1\">Session 12%</pasted_content> is the current usage")
                == "Session 12% is the current usage")
        #expect(AgentPromptText.typed("<task-notification>done</task-notification>") == nil)
    }

    @Test func theHookPromptAndTheTranscriptAgree() {
        let store = AgentSessionStore()
        store.handle(["hook_event_name": "UserPromptSubmit", "session_id": "s",
                      "prompt": "<ide_opened_file>…</ide_opened_file>\nShip it"], agent: .claudeCode)
        #expect(store.sessions.first?.lastPrompt == "Ship it")
        #expect(store.sessions.first?.entries.last?.kind == .prompt("Ship it"))
        let parsed = AgentTranscript.parseClaude([try! JSONSerialization.data(withJSONObject: [
            "type": "user", "uuid": "u", "message": ["content": [["type": "text", "text": "<ide_opened_file>…</ide_opened_file>\nShip it"]]],
        ])])
        #expect(parsed.entries.map(\.kind) == [.prompt("Ship it")])
    }
}

// MARK: - Terminal: pasted text stays readable

struct TerminalInverseRewriterTests {
    private func run(_ chunks: [String]) -> String {
        var rewriter = TerminalInverseRewriter()
        var output: [UInt8] = []
        for chunk in chunks { output += rewriter.process(Array(chunk.utf8)[...]) }
        return String(decoding: output, as: UTF8.self)
    }

    @Test func reverseVideoBecomesAVisibleHighlight() {
        let pasted = "\u{1B}[7mecho hi\u{1B}[27m"
        #expect(run([pasted]) == "\u{1B}[48;5;240mecho hi\u{1B}[49m")
        // Everything else passes through untouched.
        let other = "\u{1B}[2J\u{1B}[1;32mok\u{1B}[0m \u{1B}[?2004h"
        #expect(run([other]) == other)
    }

    @Test func sequencesSplitAcrossReadsAreStillRewritten() {
        #expect(run(["abc\u{1B}[", "7mX\u{1B}[2", "7m"]) == "abc\u{1B}[48;5;240mX\u{1B}[49m")
        #expect(run(["\u{1B}[2", "J"]) == "\u{1B}[2J")           // a different sequence, carried then passed on
        #expect(run(["a\u{1B}"]) == "a\u{1B}")                     // a lone Esc is never held back
    }
}

// MARK: - Bluetooth: one row per device

struct BluetoothMergeTests {
    private func info(_ id: String, _ name: String, _ symbol: String, _ batteries: [BluetoothDeviceInfo.Battery] = []) -> BluetoothDeviceInfo {
        BluetoothDeviceInfo(id: id, name: name, symbol: symbol, batteries: batteries)
    }

    @Test func airPodsEntriesBecomeOneRowWithYourName() {
        let rows = BluetoothDeviceInfo.merged([
            info("a", "AirPods Pro", "airpodspro", [.init(label: "L", percent: 80), .init(label: "R", percent: 75)]),
            info("b", "Mingi’s AirPods Pro", "airpodspro"),
            info("c", "Magic Trackpad", "hand.point.up.left", [.init(label: "", percent: 60)]),
        ])
        #expect(rows.count == 2)
        let buds = rows.first { $0.symbol == "airpodspro" }
        #expect(buds?.name == "Mingi’s AirPods Pro")
        #expect(buds?.batteries.map(\.percent) == [80, 75])
        #expect(buds?.memberIDs == ["a", "b"])
        #expect(rows.contains { $0.name == "Magic Trackpad" && $0.memberIDs == ["c"] })
    }

    @Test func differentDevicesStaySeparate() {
        let rows = BluetoothDeviceInfo.merged([
            info("k", "Magic Keyboard", "keyboard"),
            info("m", "Magic Mouse", "magicmouse"),
            info("h", "Sony WH-1000XM5", "headphones"),
        ])
        #expect(rows.count == 3)
    }
}

// MARK: - Notch position

struct NotchPositionTests {
    private let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
    private let visible = CGRect(x: 0, y: 0, width: 1512, height: 944)

    private func geometry(_ position: Double) -> NotchGeometry {
        NotchGeometry.compute(screenFrame: screen, visibleFrame: visible, safeAreaTop: 38,
                              auxiliaryTopLeft: CGRect(x: 0, y: 944, width: 663, height: 38),
                              auxiliaryTopRight: CGRect(x: 849, y: 944, width: 663, height: 38),
                              preset: .medium, position: position)
    }

    @Test func centerStaysOnTheCameraNotch() {
        let g = geometry(NotchPlacement.center)
        #expect(g.kind == .hardwareNotch)
        #expect(g.collapsedOffsetX == 0)
        #expect(g.expandedCenterX == g.cutout.midX)
    }

    @Test func movedLeftIsAPillOverTheMenusAndOpensOnScreen() {
        let g = geometry(NotchPlacement.left)
        #expect(g.kind == .fallbackPill)
        #expect(g.cutout.minX == NotchPlacement.edgeMargin)
        #expect(g.cutout.height == 38)
        let expanded = g.shapeRect(for: .expanded)
        #expect(expanded.minX >= NotchGeometry.minimumScreenMargin - 0.5)   // whole on screen
        #expect(g.shapeRect(for: .collapsed).midX == g.cutout.midX)
        #expect(g.tallPanelFrame.contains(g.shapeRect(for: .collapsed)))
        #expect(g.tallPanelFrame.contains(expanded))
        #expect(g.collapsedOffsetX < 0)
    }

    @Test func movedRightMirrorsIt() {
        let g = geometry(NotchPlacement.right)
        #expect(g.cutout.maxX == screen.maxX - NotchPlacement.edgeMargin)
        #expect(g.shapeRect(for: .expanded).maxX <= screen.maxX - NotchGeometry.minimumScreenMargin + 0.5)
        #expect(g.tallPanelFrame.contains(g.shapeRect(for: .collapsed)))
    }

    @Test func settingIsClampedAndSaved() {
        let name = "NotchDeckPosition.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = SettingsStore(defaults: defaults)
        #expect(settings.notchPosition == NotchPlacement.center)
        settings.notchPosition = 1.4
        #expect(settings.notchPosition == 1)
        #expect(SettingsStore(defaults: defaults).notchPosition == 1)
    }
}

// MARK: - Edit shortcuts in the notch's text fields

struct NotchEditShortcutTests {
    private func key(_ characters: String, _ flags: NSEvent.ModifierFlags) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                         characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: 9)!
    }

    @Test func standardEditKeys() {
        #expect(NotchPanel.editAction(for: key("v", .command)) == #selector(NSText.paste(_:)))
        #expect(NotchPanel.editAction(for: key("c", .command)) == #selector(NSText.copy(_:)))
        #expect(NotchPanel.editAction(for: key("x", .command)) == #selector(NSText.cut(_:)))
        #expect(NotchPanel.editAction(for: key("a", .command)) == #selector(NSText.selectAll(_:)))
        #expect(NotchPanel.editAction(for: key("z", .command)) == Selector(("undo:")))
        #expect(NotchPanel.editAction(for: key("z", [.command, .shift])) == Selector(("redo:")))
        #expect(NotchPanel.editAction(for: key("v", [])) == nil)
        #expect(NotchPanel.editAction(for: key("v", [.command, .control])) == nil)
    }
}

// MARK: - Staying on screen through Space switches

struct NotchWindowSpaceTests {
    @Test func addsAndRemovesWindowsSafely() throws {
        #expect(NotchWindowSpace.isAvailable)
        let space = try #require(NotchWindowSpace())
        let panel = NotchPanel(contentRect: NSRect(x: -10_000, y: -10_000, width: 80, height: 30))
        panel.alphaValue = 0
        space.add(panel)
        space.add(panel)          // twice is harmless
        space.remove(panel)
        space.add(panel)
        space.invalidate()        // takes the window out and removes the space
        panel.close()
    }

    @Test func onByDefault() {
        let name = "NotchDeckSpace.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(SettingsStore(defaults: defaults).keepsNotchDuringSpaceSwitch)
    }
}
