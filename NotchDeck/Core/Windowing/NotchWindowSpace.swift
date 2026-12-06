import AppKit
import Darwin
import OSLog

/// Keeps the notch on screen while you switch Spaces (three-finger swipe, Control-arrow) or open Mission
/// Control.
///
/// A window that's on every Space (`canJoinAllSpaces`) is hidden by macOS while a Space switch or Mission
/// Control animates and shown again about a second later; no public window setting avoids that. Notch apps
/// solve it by putting their window into a window-server space of their own that's always shown
/// (`CGSSpaceCreate` + `CGSAddWindowsToSpaces`, the private CoreGraphics / SkyLight API). At the maximum
/// absolute level, windows still stack by their normal window levels (measured 2026-12-05: the drag image
/// and tooltips stay above the notch, menus behave as before), so only the hiding goes away.
///
/// Private API, so: every function is looked up at runtime and nothing happens if one is missing (the
/// notch then behaves as before), and Settings → General → Displays can turn it off.
final class NotchWindowSpace {
    private typealias DefaultConnection = @convention(c) () -> Int32
    private typealias SpaceCreate = @convention(c) (Int32, Int, CFDictionary?) -> UInt64
    private typealias SpaceDestroy = @convention(c) (Int32, UInt64) -> Void
    private typealias SpaceSetLevel = @convention(c) (Int32, UInt64, Int) -> Void
    private typealias SpacesCall = @convention(c) (Int32, CFArray) -> Void
    private typealias WindowsSpacesCall = @convention(c) (Int32, CFArray, CFArray) -> Void

    /// The level other notch apps use; windows inside still order by their own window levels.
    static let absoluteLevel = Int(Int32.max)

    private let connection: Int32
    private let space: UInt64
    private let destroy: SpaceDestroy
    private let hide: SpacesCall
    private let addWindows: WindowsSpacesCall
    private let removeWindows: WindowsSpacesCall
    private var windowNumbers: Set<Int> = []
    private let logger = Logger(subsystem: "com.notchdeck.NotchDeck", category: "Windowing")

    /// Whether this macOS has the functions (checked without creating anything).
    static var isAvailable: Bool {
        ["_CGSDefaultConnection", "CGSSpaceCreate", "CGSSpaceDestroy", "CGSSpaceSetAbsoluteLevel", "CGSShowSpaces",
         "CGSHideSpaces", "CGSAddWindowsToSpaces", "CGSRemoveWindowsFromSpaces"].allSatisfy { lookup($0) != nil }
    }

    /// nil when the private functions aren't there (then nothing changes).
    init?() {
        guard let defaultConnection = Self.function("_CGSDefaultConnection", DefaultConnection.self),
              let create = Self.function("CGSSpaceCreate", SpaceCreate.self),
              let destroy = Self.function("CGSSpaceDestroy", SpaceDestroy.self),
              let setLevel = Self.function("CGSSpaceSetAbsoluteLevel", SpaceSetLevel.self),
              let show = Self.function("CGSShowSpaces", SpacesCall.self),
              let hide = Self.function("CGSHideSpaces", SpacesCall.self),
              let addWindows = Self.function("CGSAddWindowsToSpaces", WindowsSpacesCall.self),
              let removeWindows = Self.function("CGSRemoveWindowsFromSpaces", WindowsSpacesCall.self) else { return nil }
        connection = defaultConnection()
        // 1 = an ordinary space (other values make Finder draw desktop icons into it).
        let space = create(connection, 1, nil)
        guard space != 0 else { return nil }
        self.space = space
        self.destroy = destroy
        self.hide = hide
        self.addWindows = addWindows
        self.removeWindows = removeWindows
        setLevel(connection, space, Self.absoluteLevel)
        show(connection, [NSNumber(value: space)] as CFArray)
        logger.notice("Notch space created (stays on screen during Space switches)")
    }

    /// - Parameter again: re-add a window that was ordered out and back in (that can drop it from the space).
    func add(_ window: NSWindow, again: Bool = false) {
        guard window.windowNumber > 0 else { return }
        guard windowNumbers.insert(window.windowNumber).inserted || again else { return }
        addWindows(connection, [NSNumber(value: window.windowNumber)] as CFArray, [NSNumber(value: space)] as CFArray)
    }

    func remove(_ window: NSWindow) {
        guard windowNumbers.remove(window.windowNumber) != nil else { return }
        removeWindows(connection, [NSNumber(value: window.windowNumber)] as CFArray, [NSNumber(value: space)] as CFArray)
    }

    /// Takes every window out and removes the space (turning the option off, or quitting).
    func invalidate() {
        if !windowNumbers.isEmpty {
            removeWindows(connection, windowNumbers.map { NSNumber(value: $0) } as CFArray, [NSNumber(value: space)] as CFArray)
            windowNumbers.removeAll()
        }
        hide(connection, [NSNumber(value: space)] as CFArray)
        destroy(connection, space)
    }

    private static func lookup(_ name: String) -> UnsafeMutableRawPointer? {
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), name)   // RTLD_DEFAULT
    }

    private static func function<T>(_ name: String, _: T.Type) -> T? {
        lookup(name).map { unsafeBitCast($0, to: T.self) }
    }
}
