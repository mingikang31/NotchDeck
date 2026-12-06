import AppKit
import SwiftUI

/// The three visual states of a notch surface.
nonisolated enum NotchState: Equatable, Sendable {
    /// Idle: the surface exactly covers the hardware cutout (or fallback pill).
    case collapsed
    /// The cursor is dwelling over the notch; the surface swells slightly as feedback.
    case peek
    /// Fully opened command center.
    case expanded
}

/// User-selectable expanded sizes (Appearance presets; full UI lands in Phase 2).
nonisolated enum NotchSizePreset: String, CaseIterable, Identifiable, Sendable {
    case compact, medium, large

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .compact: "Compact"
        case .medium: "Medium"
        case .large: "Large"
        }
    }

    /// Width of the expanded body (excluding the flared "ears").
    var expandedBodyWidth: CGFloat {
        switch self {
        case .compact: 520
        case .medium: 600
        case .large: 680
        }
    }

    /// Height below the cutout for the tall layout (AI Chat needs room for a conversation).
    var tallContentHeight: CGFloat {
        switch self {
        case .compact: 300
        case .medium: 360
        case .large: 440
        }
    }

    /// Height available for content *below* the cutout strip.
    var contentHeight: CGFloat {
        switch self {
        case .compact: 130
        case .medium: 150
        case .large: 190
        }
    }
}

/// Which expanded size to use: standard modules, or the taller conversation layout.
nonisolated enum ExpandedLayout: Equatable, Sendable {
    case standard, tall
    /// Exactly as tall as the module's measured content (body height, cutout strip included).
    case fitted(CGFloat)

    /// Per-module display choices that change a module's height.
    struct Options: Equatable, Sendable {
        var agentStyle: AgentDisplayStyle = .progress
        var calendarShowsMonth = false
        /// The waiting request has a diff / file to show (the Progress view then uses the tall notch).
        var approvalNeedsRoom = false
    }

    /// Modules whose notch always hugs their content instead of using a fixed height.
    static let contentFittedModules: Set<NotchModule> = [.systemMonitor, .liveActivities, .worldClock, .stickies]

    /// Whether `module` is laid out at its natural height and measured (see `fitted`).
    /// Agent Hooks' Progress view and the Calendar with its month grid hug their content too.
    static func fitsContent(_ module: NotchModule, hasPendingApproval: Bool, options: Options = Options()) -> Bool {
        if contentFittedModules.contains(module) { return true }
        switch module {
        case .agentHooks: return options.agentStyle == .progress && (!hasPendingApproval || !options.approvalNeedsRoom)
        case .calendar: return options.calendarShowsMonth
        default: return false
        }
    }

    /// AI Chat, the list modules (To-Dos, Clipboard), the camera Mirror, and Agent Hooks while an
    /// approval card is showing (or in the Conversation view) need the extra height; content-fitted
    /// modules use their measured height (tall until the first measurement arrives).
    static func forModule(
        _ module: NotchModule?, hasPendingApproval: Bool, fittedHeight: CGFloat? = nil, options: Options = Options()
    ) -> ExpandedLayout {
        if let module, fitsContent(module, hasPendingApproval: hasPendingApproval, options: options) {
            // Until the first measurement: standard, then it grows once to the measured height (starting
            // tall made the notch go up, then down, the first time a fitted tab was opened).
            return fittedHeight.map { .fitted($0) } ?? .standard
        }
        switch module {
        case .aiChat, .todos, .clipboard, .mirror, .usage, .commandRunner: return .tall
        case .agentHooks: return hasPendingApproval || options.agentStyle == .conversation ? .tall : .standard
        default: return .standard
        }
    }
}

/// Size and curvature of the notch silhouette for a given state.
nonisolated struct NotchShapeMetrics: Equatable, Sendable {
    /// The main body (the part that sits under / extends the hardware notch).
    var bodySize: CGSize
    /// Radius of the concave top "ears" that flare outward into the menu bar.
    var earRadius: CGFloat
    /// Continuous corner radius of the bottom corners.
    var bottomRadius: CGFloat

    /// Full bounding size of the silhouette including both ears.
    var shapeSize: CGSize {
        CGSize(width: bodySize.width + 2 * earRadius, height: bodySize.height)
    }
}

/// Pure geometry for one display: where the cutout is, how large each state is,
/// where the panel sits, and which screen regions count as "inside" for hover.
///
/// All rects are in global AppKit screen coordinates (origin bottom-left of the
/// primary display), the same space as `NSEvent.mouseLocation` and `NSWindow.frame`.
nonisolated struct NotchGeometry: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        /// A real camera housing reported by `NSScreen.auxiliaryTopLeftArea/RightArea`.
        case hardwareNotch
        /// External monitor or pre-notch Mac: a virtual top-center pill.
        case fallbackPill
    }

    // MARK: Tunables

    /// Room around the expanded silhouette for the drop shadow.
    static let shadowPadding: CGFloat = 36
    /// How much the surface swells while the cursor dwells on it.
    static let peekGrowth = CGSize(width: 14, height: 4)
    /// Extra slop around the cutout that still counts as hovering it.
    static let hoverSlop: CGFloat = 6
    /// Extra slop around the expanded surface before auto-collapse kicks in.
    static let exitSlop: CGFloat = 14
    /// Minimum gap between the expanded surface and the screen edges.
    static let minimumScreenMargin: CGFloat = 24
    /// Fallback pill size on displays without a notch.
    static let fallbackPillWidth: CGFloat = 164
    static let fallbackPillDefaultHeight: CGFloat = 24

    // Curvature per state. The collapsed values approximate the physical
    // notch's own fillets so the drawn silhouette disappears into the hardware.
    static let collapsedEarRadius: CGFloat = 4
    static let collapsedBottomRadius: CGFloat = 8
    static let peekEarRadius: CGFloat = 6
    static let peekBottomRadius: CGFloat = 10
    static let expandedEarRadius: CGFloat = 12
    static let expandedBottomRadius: CGFloat = 24

    // MARK: Stored geometry

    let kind: Kind
    let screenFrame: CGRect
    /// The hardware notch rect, or the virtual pill rect on non-notch displays.
    let cutout: CGRect
    let expandedBodySize: CGSize
    /// Expanded size for the tall (chat) layout: same width, more height.
    let tallExpandedBodySize: CGSize
    /// Panel frame for the standard layout: large enough for the expanded state + shadow, so
    /// the window never resizes mid-animation (resizing NSWindows per frame stutters).
    let panelFrame: CGRect
    /// Panel frame while the tall layout is (or is becoming) visible. Same top edge and width.
    let tallPanelFrame: CGRect
    /// Where the expanded notch is centered: on the cutout, unless that would push it off screen
    /// (the notch moved to the left or right of the menu bar).
    let expandedCenterX: CGFloat

    /// How far the collapsed / peeking notch sits from the expanded one's center (0 on the camera notch).
    var collapsedOffsetX: CGFloat { cutout.midX - expandedCenterX }

    func panelFrame(for layout: ExpandedLayout) -> CGRect {
        switch layout {
        case .standard: return panelFrame
        case .tall: return tallPanelFrame
        case .fitted:
            let height = (metrics(for: .expanded, layout: layout).bodySize.height + Self.shadowPadding).rounded(.up)
            return CGRect(x: panelFrame.minX, y: screenFrame.maxY - height, width: panelFrame.width, height: height)
        }
    }

    /// Body height for the expanded state in `layout`. Fitted heights are clamped between a small
    /// minimum and the tall layout's height.
    private func expandedBodyHeight(_ layout: ExpandedLayout) -> CGFloat {
        switch layout {
        case .standard: return expandedBodySize.height
        case .tall: return tallExpandedBodySize.height
        case .fitted(let height): return min(max(height.rounded(.up), cutout.height + 60), tallExpandedBodySize.height)
        }
    }

    /// Height of the strip occupied by the cutout; expanded content starts below it.
    var topInset: CGFloat { cutout.height }

    // MARK: Per-state metrics

    /// Widest live-activity "wing" (content beside the cutout) that still fits the panel.
    var maximumWingWidth: CGFloat {
        max(0, (expandedBodySize.width - cutout.width - Self.peekGrowth.width) / 2)
    }

    /// - Parameter wing: width of the live-activity content shown on *each* side of the cutout
    ///   while collapsed or peeking (album art + visualizer, next meeting). 0 when idle.
    func metrics(for state: NotchState, wing: CGFloat = 0, layout: ExpandedLayout = .standard) -> NotchShapeMetrics {
        let wing = min(max(wing, 0), maximumWingWidth)
        return switch state {
        case .collapsed:
            NotchShapeMetrics(
                bodySize: CGSize(width: cutout.width + 2 * wing, height: cutout.height),
                earRadius: Self.collapsedEarRadius,
                bottomRadius: Self.collapsedBottomRadius
            )
        case .peek:
            NotchShapeMetrics(
                bodySize: CGSize(
                    width: cutout.width + 2 * wing + Self.peekGrowth.width,
                    height: cutout.height + Self.peekGrowth.height
                ),
                earRadius: Self.peekEarRadius,
                bottomRadius: Self.peekBottomRadius
            )
        case .expanded:
            NotchShapeMetrics(
                bodySize: CGSize(width: expandedBodySize.width, height: expandedBodyHeight(layout)),
                earRadius: Self.expandedEarRadius,
                bottomRadius: Self.expandedBottomRadius
            )
        }
    }

    /// Global rect of the full silhouette (ears included), top-anchored and centered on the cutout
    /// (the expanded notch on `expandedCenterX`, which is the cutout unless it's moved to an edge).
    func shapeRect(for state: NotchState, wing: CGFloat = 0, layout: ExpandedLayout = .standard) -> CGRect {
        let size = metrics(for: state, wing: wing, layout: layout).shapeSize
        let centerX = state == .expanded ? expandedCenterX : cutout.midX
        return CGRect(
            x: centerX - size.width / 2,
            y: screenFrame.maxY - size.height,
            width: size.width,
            height: size.height
        )
    }

    /// Global rect of the body only (ears excluded).
    func bodyRect(for state: NotchState, wing: CGFloat = 0) -> CGRect {
        let m = metrics(for: state, wing: wing)
        return shapeRect(for: state, wing: wing).insetBy(dx: m.earRadius, dy: 0)
    }

    /// Region in which the pointer is considered "on" the notch for the given state.
    /// Extends above the screen's top edge so the very top pixel row is included.
    func interactionZone(for state: NotchState, wing: CGFloat = 0, layout: ExpandedLayout = .standard) -> CGRect {
        switch state {
        case .collapsed:
            bodyRect(for: .collapsed, wing: wing).insetBy(dx: -Self.hoverSlop, dy: -Self.hoverSlop)
        case .peek:
            shapeRect(for: .peek, wing: wing).insetBy(dx: -Self.hoverSlop, dy: -Self.hoverSlop)
        case .expanded:
            shapeRect(for: .expanded, layout: layout).insetBy(dx: -Self.exitSlop, dy: -Self.exitSlop)
        }
    }

    // MARK: Construction

    /// Computes geometry from raw screen values. Kept free of `NSScreen` so it is unit-testable.
    ///
    /// The notch width is derived from the *widths* of the auxiliary areas rather than
    /// their origins, so the math is correct whether AppKit reports those rects in
    /// screen-local or global coordinates (it matters on secondary displays).
    static func compute(
        screenFrame: CGRect,
        visibleFrame: CGRect,
        safeAreaTop: CGFloat,
        auxiliaryTopLeft: CGRect?,
        auxiliaryTopRight: CGRect?,
        preset: NotchSizePreset,
        position: Double = NotchPlacement.center
    ) -> NotchGeometry {
        let kind: Kind
        let cutout: CGRect
        let onCamera = NotchPlacement.isCenter(position)

        if onCamera, safeAreaTop > 0,
           let left = auxiliaryTopLeft, let right = auxiliaryTopRight,
           left.width > 0, right.width > 0,
           screenFrame.width - left.width - right.width > 0 {
            let notchWidth = screenFrame.width - left.width - right.width
            cutout = CGRect(
                x: screenFrame.minX + left.width,
                y: screenFrame.maxY - safeAreaTop,
                width: notchWidth,
                height: safeAreaTop
            )
            kind = .hardwareNotch
        } else {
            // A pill in the menu bar: displays without a notch, or the notch moved along the top
            // (Settings → General → Displays → Notch position).
            let menuBarHeight = screenFrame.maxY - visibleFrame.maxY
            let height = (18...44).contains(menuBarHeight) ? menuBarHeight
                : (safeAreaTop > 0 ? safeAreaTop : fallbackPillDefaultHeight)
            let travel = max(0, screenFrame.width - 2 * NotchPlacement.edgeMargin - fallbackPillWidth)
            let x = onCamera
                ? screenFrame.midX - fallbackPillWidth / 2
                : screenFrame.minX + NotchPlacement.edgeMargin + travel * min(max(position, 0), 1)
            cutout = CGRect(x: x.rounded(), y: screenFrame.maxY - height, width: fallbackPillWidth, height: height)
            kind = .fallbackPill
        }

        let maxBodyWidth = screenFrame.width - 2 * expandedEarRadius - 2 * minimumScreenMargin
        let expandedBodySize = CGSize(
            width: max(cutout.width, min(preset.expandedBodyWidth, maxBodyWidth)),
            height: cutout.height + preset.contentHeight
        )

        // Even integer width keeps the panel origin on whole points when the cutout
        // center is integral, so the silhouette lands on exact device pixels.
        let expandedShapeWidth = expandedBodySize.width + 2 * expandedEarRadius
        let panelWidth = (((expandedShapeWidth + 2 * shadowPadding) / 2).rounded(.up)) * 2
        let panelHeight = (expandedBodySize.height + shadowPadding).rounded(.up)
        // On the camera notch the expanded notch is centered on it; moved toward an edge, it stays whole
        // on screen and the pill slides into it when opening.
        let lowestCenter = screenFrame.minX + minimumScreenMargin + expandedShapeWidth / 2
        let highestCenter = screenFrame.maxX - minimumScreenMargin - expandedShapeWidth / 2
        let expandedCenterX = lowestCenter <= highestCenter
            ? min(max(cutout.midX, lowestCenter), highestCenter).rounded()
            : cutout.midX
        let panelFrame = CGRect(
            x: expandedCenterX - panelWidth / 2,
            y: screenFrame.maxY - panelHeight,
            width: panelWidth,
            height: panelHeight
        )

        // Tall layout: capped at 70% of the screen so it never swallows a small display.
        let tallBodyHeight = min(cutout.height + preset.tallContentHeight, (screenFrame.height * 0.7).rounded(.down))
        let tallExpandedBodySize = CGSize(width: expandedBodySize.width, height: max(expandedBodySize.height, tallBodyHeight))
        let tallPanelHeight = (tallExpandedBodySize.height + shadowPadding).rounded(.up)
        let tallPanelFrame = CGRect(
            x: panelFrame.minX,
            y: screenFrame.maxY - tallPanelHeight,
            width: panelWidth,
            height: tallPanelHeight
        )

        return NotchGeometry(
            kind: kind,
            screenFrame: screenFrame,
            cutout: cutout,
            expandedBodySize: expandedBodySize,
            tallExpandedBodySize: tallExpandedBodySize,
            panelFrame: panelFrame,
            tallPanelFrame: tallPanelFrame,
            expandedCenterX: expandedCenterX
        )
    }
}

// MARK: - Notch position

/// Where along the top of the screen the notch sits: 0 = far left (over the Apple menu), 0.5 = the
/// camera notch (or the middle on displays without one), 1 = far right.
nonisolated enum NotchPlacement {
    static let center = 0.5
    static let left = 0.0
    static let right = 1.0
    /// Gap kept between the moved pill and the screen edge.
    static let edgeMargin: CGFloat = 8

    static func isCenter(_ position: Double) -> Bool { abs(position - center) < 0.005 }
}

// MARK: - Spring animation metrics

enum NotchMotion {
    /// Springs tuned per destination: a lively open, a quick peek, a well-damped close.
    /// SwiftUI drives these from the display link, so they run at 120 Hz on ProMotion panels.
    static func animation(to state: NotchState) -> Animation {
        switch state {
        case .expanded: .spring(response: 0.42, dampingFraction: 0.78)
        case .peek: .spring(response: 0.26, dampingFraction: 0.72)
        case .collapsed: .spring(response: 0.34, dampingFraction: 0.92)
        }
    }

    static let themeSwitch: Animation = .smooth(duration: 0.35)
}

// MARK: - NSScreen bridging

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }

    func notchGeometry(preset: NotchSizePreset, position: Double = NotchPlacement.center) -> NotchGeometry {
        NotchGeometry.compute(
            screenFrame: frame,
            visibleFrame: visibleFrame,
            safeAreaTop: safeAreaInsets.top,
            auxiliaryTopLeft: auxiliaryTopLeftArea,
            auxiliaryTopRight: auxiliaryTopRightArea,
            preset: preset,
            position: position
        )
    }

    var hasHardwareNotch: Bool {
        notchGeometry(preset: .medium).kind == .hardwareNotch
    }
}
