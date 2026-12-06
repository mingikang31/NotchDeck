import SwiftUI

struct GeneralSettingsPane: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(LaunchAtLoginService.self) private var launchAtLogin
    @Environment(LicenseManager.self) private var license
    @Environment(UpdateManager.self) private var updates
    @Environment(\.settingsOpener) private var settingsOpener

    var body: some View {
        @Bindable var settings = settings

        Form {
            if let badge = license.trialBadgeText {
                Section {
                    HStack {
                        TrialBadge(text: badge, isExpired: !license.isUnlocked)
                        Spacer()
                        Button(license.isUnlocked ? "Buy or Activate…" : "Activate…") {
                            settingsOpener.open(.license)
                        }
                    }
                }
            }

            Section("Startup") {
                Toggle("Launch at login", isOn: Binding(
                    get: { launchAtLogin.isEnabled || launchAtLogin.requiresApproval },
                    set: { launchAtLogin.setEnabled($0) }
                ))
                if launchAtLogin.requiresApproval {
                    HStack {
                        Text("Approve NotchDeck in Login Items to finish enabling this.")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Open Login Items…") { launchAtLogin.openLoginItemsSettings() }
                    }
                    .font(.callout)
                }
                if let error = launchAtLogin.lastError {
                    Text(error).font(.callout).foregroundStyle(.red)
                }

                Toggle("Show menu bar icon", isOn: $settings.showsMenuBarIcon)
                if !settings.showsMenuBarIcon {
                    Text("To get back here, open NotchDeck again from Finder or Spotlight, or use the gear in the expanded notch.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Toggle("Ask for permissions every time NotchDeck opens", isOn: $settings.permissionsPerSession)
            } header: {
                Text("Privacy")
            } footer: {
                Text(settings.permissionsPerSession
                     ? "Access to Music, Spotify and your calendars stays on only while NotchDeck is running. macOS asks again the next time it opens."
                     : "macOS remembers the permissions you grant until you change them in System Settings → Privacy & Security.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section("Displays") {
                Picker("Show the notch on", selection: $settings.displayPolicy) {
                    ForEach(DisplayPolicy.allCases) { Text($0.displayName).tag($0) }
                }
                NotchPositionRow()
                Toggle(isOn: $settings.keepsNotchDuringSpaceSwitch) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Keep the notch on screen while switching Spaces")
                        Text(NotchWindowSpace.isAvailable
                             ? "Without this, macOS hides the notch for about a second during a three-finger swipe, Control-arrow or Mission Control. Uses an undocumented macOS window API (as other notch apps do); turn it off if anything looks wrong."
                             : "Not available on this version of macOS.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                .disabled(!NotchWindowSpace.isAvailable)
            }

            Section("Behavior") {
                LabeledContent("Hover open delay") {
                    HStack {
                        Slider(
                            value: Binding(
                                get: { Double(settings.hoverDelayMilliseconds) },
                                set: { settings.hoverDelayMilliseconds = Int($0) }
                            ),
                            in: Double(SettingsStore.hoverDelayRange.lowerBound)...Double(SettingsStore.hoverDelayRange.upperBound),
                            step: 10
                        )
                        Text("\(settings.hoverDelayMilliseconds) ms")
                            .monospacedDigit()
                            .frame(width: 56, alignment: .trailing)
                    }
                }
                Picker("Collapse automatically", selection: $settings.autoCollapse) {
                    ForEach(AutoCollapseBehavior.allCases) { Text($0.displayName).tag($0) }
                }
                LabeledContent("Hover close delay") {
                    HStack {
                        Slider(
                            value: Binding(
                                get: { Double(settings.hoverCloseDelayMilliseconds) },
                                set: { settings.hoverCloseDelayMilliseconds = Int($0) }
                            ),
                            in: Double(SettingsStore.hoverCloseDelayRange.lowerBound)...Double(SettingsStore.hoverCloseDelayRange.upperBound),
                            step: 10
                        )
                        Text("\(settings.hoverCloseDelayMilliseconds) ms")
                            .monospacedDigit()
                            .frame(width: 56, alignment: .trailing)
                    }
                }
                .disabled(settings.autoCollapse != .pointerExit)
                .help(settings.autoCollapse == .pointerExit
                      ? "How long the pointer can be outside the open notch before it closes. Coming back within this time keeps it open."
                      : "Only used when Collapse automatically is set to “When the pointer leaves”.")
                MissionControlRow()
            }

            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("NotchDeck \(updates.versionDescription)")
                        Text("You can also right-click the notch to quit, or press ⌘Q in this window.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Quit NotchDeck", role: .destructive) {
                        NSApp.terminate(nil)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { launchAtLogin.refresh() }
    }
}

struct TrialBadge: View {
    let text: String
    let isExpired: Bool

    var body: some View {
        Label(text, systemImage: isExpired ? "exclamationmark.circle.fill" : "clock")
            .font(.callout.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .foregroundStyle(isExpired ? Color.orange : Color.secondary)
            .background((isExpired ? Color.orange : Color.secondary).opacity(0.12), in: Capsule())
    }
}

/// Switching Spaces always closes the open notch; noticing Mission Control needs Accessibility permission.
private struct MissionControlRow: View {
    @State private var canDetect = WorkspaceTransitionMonitor.canDetectMissionControl

    var body: some View {
        LabeledContent("Mission Control") {
            if canDetect {
                Label("Closes the notch", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.secondary)
            } else {
                Button("Allow Accessibility…") {
                    WorkspaceTransitionMonitor.requestAccessibilityPermission()
                }
            }
        }
        .help("""
        The open notch closes when you switch Spaces or full-screen apps, and stays closed until you hover it again. \
        To also close it for Mission Control, NotchDeck needs Accessibility permission (it only listens for Mission Control opening). \
        A waiting agent request stays open either way.
        """)
        .onAppear { canDetect = WorkspaceTransitionMonitor.canDetectMissionControl }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            canDetect = WorkspaceTransitionMonitor.canDetectMissionControl
        }
    }
}

/// Where along the top of the screen the notch sits (it may cover menu bar items there; they stay clickable
/// while it's closed, because the closed notch lets clicks through).
private struct NotchPositionRow: View {
    @Environment(SettingsStore.self) private var settings

    private enum Preset: String, CaseIterable, Identifiable {
        case left, notch, right, custom
        var id: String { rawValue }
        var title: String {
            switch self {
            case .left: "Left"
            case .notch: "Camera notch"
            case .right: "Right"
            case .custom: "Custom"
            }
        }
    }

    var body: some View {
        let preset = Self.preset(for: settings.notchPosition)
        VStack(alignment: .leading, spacing: 8) {
            Picker("Notch position", selection: Binding(
                get: { preset },
                set: { choice in
                    switch choice {
                    case .left: settings.notchPosition = NotchPlacement.left
                    case .notch: settings.notchPosition = NotchPlacement.center
                    case .right: settings.notchPosition = NotchPlacement.right
                    case .custom: settings.notchPosition = preset == .left ? 0.25 : (preset == .right ? 0.75 : 0.3)
                    }
                }
            )) {
                ForEach(Preset.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            HStack(spacing: 8) {
                Image(systemName: "arrow.left.to.line").foregroundStyle(.secondary)
                Slider(value: Binding(
                    get: { settings.notchPosition },
                    set: { value in
                        // Snaps onto the camera notch near the middle, so it's easy to put back.
                        settings.notchPosition = abs(value - NotchPlacement.center) < 0.02 ? NotchPlacement.center : value
                    }
                ), in: 0...1)
                Image(systemName: "arrow.right.to.line").foregroundStyle(.secondary)
            }
            Text(settings.notchPosition == NotchPlacement.center
                 ? "On the camera notch (or the middle of displays without one)."
                 : "Moved along the menu bar: closed, it's a small pill there that may cover menu items (they still take clicks); open, it stays whole on screen.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private static func preset(for position: Double) -> Preset {
        if NotchPlacement.isCenter(position) { return .notch }
        if position <= 0.001 { return .left }
        if position >= 0.999 { return .right }
        return .custom
    }
}
