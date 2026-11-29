import AppKit
import ApplicationServices
import OSLog

/// Tells the notch when the user leaves the desktop they were working on, so an open notch can get out
/// of the way instead of floating over Mission Control or the next Space:
///
/// - **Space switches** (Control-arrow, three/four-finger swipes, picking another desktop or
///   full-screen app in Mission Control): `NSWorkspace.activeSpaceDidChangeNotification`. No permission.
/// - **Mission Control / App Exposé / Show Desktop**: the Dock's accessibility notifications
///   (`AXExposeShowAllWindows` …, the same signal window managers use). These need Accessibility
///   permission; NotchDeck never asks for it on its own. It only listens when the permission is already
///   granted (Settings → General → "Mission Control").
final class WorkspaceTransitionMonitor {
    var onSpaceChanged: () -> Void = {}
    /// Mission Control (or App Exposé / Show Desktop) opened (true) or closed (false).
    var onMissionControlChanged: (Bool) -> Void = { _ in }

    private(set) var isMissionControlActive = false
    private var observers: [NSObjectProtocol] = []
    private var axObserver: AXObserver?
    private var dockElement: AXUIElement?
    private let logger = Logger(subsystem: "com.notchdeck.NotchDeck", category: "Windowing")

    static let showNotifications = ["AXExposeShowAllWindows", "AXExposeShowFrontWindows", "AXExposeShowDesktop"]
    static let exitNotification = "AXExposeExit"

    /// Whether Mission Control can be detected (Accessibility permission granted).
    static var canDetectMissionControl: Bool { AXIsProcessTrusted() }

    /// Shows the system Accessibility prompt (the user asked for it in Settings).
    static func requestAccessibilityPermission() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    func start() {
        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.attachToDockIfPossible()
                self.onSpaceChanged()
            }
        })
        // The Dock restarts now and then (and on login); listen to the new process.
        observers.append(center.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let bundleID = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            guard bundleID == "com.apple.dock" else { return }
            MainActor.assumeIsolated {
                self?.detachFromDock()
                self?.attachToDockIfPossible()
            }
        })
        // Permission granted later (Settings): pick it up the next time an app comes to the front.
        observers.append(center.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.attachToDockIfPossible() }
        })
        attachToDockIfPossible()
    }

    func stop() {
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        observers.removeAll()
        detachFromDock()
    }

    /// Starts listening to the Dock if Accessibility is granted and we aren't already.
    func attachToDockIfPossible() {
        guard axObserver == nil, AXIsProcessTrusted(),
              let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return }
        let pid = dock.processIdentifier
        var created: AXObserver?
        let callback: AXObserverCallback = { _, _, notification, refcon in
            guard let refcon else { return }
            let name = notification as String
            let address = Int(bitPattern: refcon)
            MainActor.assumeIsolated {
                guard let pointer = UnsafeMutableRawPointer(bitPattern: address) else { return }
                Unmanaged<WorkspaceTransitionMonitor>.fromOpaque(pointer).takeUnretainedValue().dockPosted(name)
            }
        }
        guard AXObserverCreate(pid, callback, &created) == .success, let observer = created else { return }
        let element = AXUIElementCreateApplication(pid)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        var added = 0
        for name in Self.showNotifications + [Self.exitNotification]
            where AXObserverAddNotification(observer, element, name as CFString, refcon) == .success {
            added += 1
        }
        guard added > 0 else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        axObserver = observer
        dockElement = element
        logger.notice("Listening for Mission Control (\(added) Dock notifications)")
    }

    private func detachFromDock() {
        if let axObserver {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(axObserver), .defaultMode)
        }
        axObserver = nil
        dockElement = nil
        if isMissionControlActive {
            isMissionControlActive = false
            onMissionControlChanged(false)
        }
    }

    private func dockPosted(_ name: String) {
        let active = Self.showNotifications.contains(name)
        guard active || name == Self.exitNotification else { return }
        guard active != isMissionControlActive else { return }
        isMissionControlActive = active
        onMissionControlChanged(active)
    }
}
