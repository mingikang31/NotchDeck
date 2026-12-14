import AppKit
import SwiftUI

/// Expanded Stickies: notes in a horizontal carousel. Swipe sideways on the trackpad (or Shift-scroll a
/// mouse wheel) to move between them; scroll up / down to read a long note; click the middle one to
/// type. Notes save as you type.
struct StickiesModuleView: View {
    let tokens: ThemeTokens

    @Environment(StickiesStore.self) private var stickies
    /// The note being typed in (its text view is first responder), nil when none.
    @State private var focusedNote: StickyNote.ID?
    /// Live trackpad offset while scrolling (points); settles to the nearest note when the fingers lift.
    @State private var dragOffset: CGFloat = 0
    @State private var carouselFrame: CGRect = .zero
    @State private var scrollMonitor: Any?
    @State private var lastWheelStep = Date.distantPast
    /// The current trackpad gesture's direction, decided by its first events: a sideways swipe moves
    /// between notes, an up / down one scrolls the note's text (never both).
    @State private var gestureIsHorizontal: Bool?

    static let cardSize = CGSize(width: 196, height: 150)
    static let spacing: CGFloat = 16
    static var step: CGFloat { cardSize.width + spacing }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            toolbar
            if stickies.notes.isEmpty {
                emptyState
            } else {
                carousel
            }
        }
        .onAppear(perform: installScrollMonitor)
        .onDisappear(perform: removeScrollMonitor)
    }

    // MARK: Toolbar

    private var toolbar: some View {
        HStack(spacing: 8) {
            Label("Stickies", systemImage: "note.text")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tokens.secondaryText)
            if let index = stickies.currentIndex, !stickies.notes.isEmpty {
                Text("\(index + 1) of \(stickies.notes.count)")
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(tokens.secondaryText.opacity(0.8))
            }
            if let error = stickies.lastError {
                Text(error).font(.system(size: 10)).foregroundStyle(.orange).lineLimit(1)
            }
            Spacer(minLength: 6)
            if stickies.recentlyDeleted != nil {
                Button("Undo Delete") { withAnimation(.smooth) { stickies.undoDelete() } }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .semibold))
                    .padding(.horizontal, 8)
                    .frame(height: 20)
                    .background(tokens.controlSelectedFill, in: Capsule())
            }
            if let current = stickies.current {
                HStack(spacing: 4) {
                    ForEach(StickyColor.allCases) { color in
                        Button {
                            withAnimation(.smooth(duration: 0.2)) { stickies.setColor(color, for: current.id) }
                        } label: {
                            Circle()
                                .fill(color.paper)
                                .frame(width: 12, height: 12)
                                .overlay(Circle().strokeBorder(.white, lineWidth: current.color == color ? 1.5 : 0))
                                .padding(2)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help(color.displayName)
                    }
                }
                toolButton("trash", help: "Delete this sticky") {
                    focusedNote = nil
                    withAnimation(.smooth(duration: 0.25)) { stickies.delete(current.id) }
                }
            }
            toolButton("plus", help: "New sticky") { addNote() }
        }
    }

    private func toolButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10.5, weight: .bold))
                .frame(width: 24, height: 20)
                .background(tokens.controlFill, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .foregroundStyle(tokens.secondaryText)
        .help(help)
    }

    // MARK: Carousel

    private var carousel: some View {
        let currentIndex = stickies.currentIndex ?? 0
        return GeometryReader { proxy in
            ZStack {
                ForEach(Array(stickies.notes.enumerated()), id: \.element.id) { index, note in
                    // Position relative to the middle, in notes (fractional while scrolling).
                    let distance = CGFloat(index - currentIndex) + dragOffset / Self.step
                    if abs(distance) < 3.2 {
                        StickyCard(
                            note: note,
                            isCurrent: index == currentIndex,
                            focus: $focusedNote,
                            text: Binding(get: { note.text }, set: { stickies.setText($0, for: note.id) })
                        )
                        .frame(width: Self.cardSize.width, height: Self.cardSize.height)
                        .scaleEffect(1 - min(abs(distance), 1.5) * 0.08)
                        .opacity(1 - min(abs(distance), 2.5) * 0.28)
                        .offset(x: distance * Self.step)
                        .zIndex(-abs(distance))
                        .onTapGesture {
                            guard index != currentIndex else { return }
                            focusedNote = nil
                            withAnimation(Self.settleAnimation) { stickies.select(note.id) }
                        }
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .onAppear { carouselFrame = proxy.frame(in: .global) }
            .onChange(of: proxy.frame(in: .global)) { _, frame in carouselFrame = frame }
        }
        .frame(height: Self.cardSize.height + 6)
        // Fade the neighbors out toward the edges.
        .mask {
            LinearGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: .black, location: 0.12),
                .init(color: .black, location: 0.88),
                .init(color: .clear, location: 1),
            ], startPoint: .leading, endPoint: .trailing)
        }
    }

    private var emptyState: some View {
        Button(action: addNote) {
            VStack(spacing: 6) {
                Image(systemName: "note.text.badge.plus").font(.system(size: 22, weight: .semibold))
                Text("New Sticky").font(.system(size: 12.5, weight: .semibold))
                Text("Jot something down for later. Notes are saved and wait here until you open the notch.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(tokens.secondaryText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 260)
            }
            .frame(maxWidth: .infinity)
            .frame(height: Self.cardSize.height)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(tokens.secondaryText.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private static let settleAnimation = Animation.spring(response: 0.36, dampingFraction: 0.86)

    private func addNote() {
        withAnimation(Self.settleAnimation) {
            dragOffset = 0
            _ = stickies.add()
        }
        // Typing needs keyboard focus; the notch only takes it on request (it never activates the app).
        let id = stickies.currentID
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            notchPanelUnderPointer()?.makeKey()
            focusedNote = id
        }
    }

    private func notchPanelUnderPointer() -> NSWindow? {
        let mouse = NSEvent.mouseLocation
        return NSApp.windows.first { $0 is NotchPanel && $0.isVisible && $0.frame.contains(mouse) }
    }

    // MARK: Scrolling

    private func installScrollMonitor() {
        guard scrollMonitor == nil else { return }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            handleScroll(event) ? nil : event
        }
    }

    private func removeScrollMonitor() {
        if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
        scrollMonitor = nil
        dragOffset = 0
    }

    /// Returns true when the carousel used the event. Sideways scrolling moves between notes; up / down
    /// scrolling is left alone, so a long note's text scrolls (the middle note is a scrollable editor).
    private func handleScroll(_ event: NSEvent) -> Bool {
        guard let window = event.window, window is NotchPanel, let content = window.contentView,
              stickies.notes.count > 0 else { return false }
        // Window coordinates (bottom-left origin) → the hosting view's top-left space.
        let point = CGPoint(x: event.locationInWindow.x, y: content.bounds.height - event.locationInWindow.y)
        let dx = event.scrollingDeltaX
        let dy = event.scrollingDeltaY

        guard event.hasPreciseScrollingDeltas else {
            // Mouse wheel: up / down scrolls the text; sideways (Shift-wheel or a tilt wheel) moves notes,
            // one note per click.
            guard carouselFrame.contains(point), abs(dx) > abs(dy), dx != 0 else { return false }
            if Date().timeIntervalSince(lastWheelStep) > 0.12 {
                lastWheelStep = Date()
                withAnimation(Self.settleAnimation) { _ = stickies.move(by: dx < 0 ? 1 : -1) }
            }
            return true
        }

        // Trackpad: decide the gesture's direction once, from its first movement.
        if event.phase == .began || event.phase == .mayBegin {
            gestureIsHorizontal = nil
        }
        if gestureIsHorizontal == nil, event.momentumPhase.isEmpty, dx != 0 || dy != 0 {
            guard carouselFrame.contains(point) else { return false }
            gestureIsHorizontal = abs(dx) > abs(dy)
        }
        guard gestureIsHorizontal == true else {
            if event.phase == .ended || event.phase == .cancelled || event.momentumPhase == .ended { gestureIsHorizontal = nil }
            return false
        }
        // A sideways swipe: the notes follow the fingers, then settle on the nearest one.
        if !event.momentumPhase.isEmpty {
            if event.momentumPhase == .ended { gestureIsHorizontal = nil }
            return true
        }
        switch event.phase {
        case .ended, .cancelled:
            settle()
        case .mayBegin:
            break
        default:
            if focusedNote != nil { focusedNote = nil }
            let index = stickies.currentIndex ?? 0
            let atStart = index == 0 && dragOffset + dx > 0
            let atEnd = index == stickies.notes.count - 1 && dragOffset + dx < 0
            dragOffset += (atStart || atEnd) ? dx * 0.3 : dx
        }
        return true
    }

    private func settle() {
        let raw = -dragOffset / Self.step
        var notes = Int(raw.rounded())
        if notes == 0, abs(raw) > 0.18 { notes = raw > 0 ? 1 : -1 }
        withAnimation(Self.settleAnimation) {
            if notes != 0 { _ = stickies.move(by: notes) }
            dragOffset = 0
        }
    }
}

/// One note: a colored card with a darker band along the top. The middle one is editable.
private struct StickyCard: View {
    let note: StickyNote
    let isCurrent: Bool
    @Binding var focus: StickyNote.ID?
    @Binding var text: String

    var body: some View {
        VStack(spacing: 0) {
            note.color.band.frame(height: 12)
            Group {
                if isCurrent {
                    StickyTextView(text: $text, focus: $focus, noteID: note.id)
                        .padding(.horizontal, 6)
                        .padding(.top, 4)
                        .overlay(alignment: .topLeading) {
                            if text.isEmpty {
                                Text("Type a note…")
                                    .font(.system(size: 13, design: .rounded))
                                    .foregroundStyle(.black.opacity(0.35))
                                    .padding(.horizontal, 11)
                                    .padding(.top, 4)
                                    .allowsHitTesting(false)
                            }
                        }
                } else {
                    Text(note.text.isEmpty ? "Empty note" : note.text)
                        .font(.system(size: 13, design: .rounded))
                        .foregroundStyle(.black.opacity(note.text.isEmpty ? 0.35 : 0.8))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(.horizontal, 11)
                        .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            HStack {
                Spacer()
                Text(note.modified.formatted(.relative(presentation: .named)))
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.black.opacity(0.35))
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 5)
        }
        .foregroundStyle(.black.opacity(0.85))
        .environment(\.colorScheme, .light)
        .background(note.color.paper)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .shadow(color: .black.opacity(isCurrent ? 0.35 : 0.2), radius: isCurrent ? 8 : 4, y: 3)
        .accessibilityLabel(note.title)
    }
}

/// The middle note's editor: a plain AppKit text view instead of SwiftUI's `TextEditor`, which on macOS
/// lost the caret when its text came back from the store (typing in the middle of a note landed at the
/// bottom, Return jumped to the end) and scrolled to the caret late while typing past the bottom.
/// Here the text is only replaced when it really changed from outside (never while you type), the caret
/// stays where you put it, and every edit scrolls the caret into view.
private struct StickyTextView: NSViewRepresentable {
    @Binding var text: String
    @Binding var focus: StickyNote.ID?
    let noteID: StickyNote.ID

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.hasHorizontalScroller = false
        guard let textView = scrollView.documentView as? NSTextView else { return scrollView }
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        let base = NSFont.systemFont(ofSize: 13)
        textView.font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 13) } ?? base
        textView.textColor = NSColor.black.withAlphaComponent(0.85)
        textView.insertionPointColor = .black
        textView.textContainerInset = NSSize(width: 0, height: 2)
        textView.textContainer?.lineFragmentPadding = 5
        textView.string = text
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? NSTextView else { return }
        // Only a change from outside (another note, undo-delete…) replaces the text; the caret is kept.
        if textView.string != text, !context.coordinator.isEditing {
            let selection = textView.selectedRange()
            context.coordinator.isApplyingOutsideChange = true
            textView.string = text
            let length = (text as NSString).length
            textView.setSelectedRange(NSRange(location: min(selection.location, length), length: 0))
            context.coordinator.isApplyingOutsideChange = false
        }
        // Focus requests from the carousel ("+" focuses the new note; swiping away ends typing).
        let isFirstResponder = textView.window?.firstResponder === textView
        if focus == noteID, !isFirstResponder, let window = textView.window {
            DispatchQueue.main.async { window.makeFirstResponder(textView) }
        } else if focus != noteID, isFirstResponder, let window = textView.window {
            DispatchQueue.main.async { window.makeFirstResponder(nil) }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: StickyTextView
        /// True while a change is coming from the text view itself.
        var isEditing = false
        /// True while SwiftUI is replacing the text (no state changes from the callbacks then).
        var isApplyingOutsideChange = false

        init(_ parent: StickyTextView) { self.parent = parent }

        func textDidBeginEditing(_ notification: Notification) {
            if parent.focus != parent.noteID { parent.focus = parent.noteID }
        }

        func textDidEndEditing(_ notification: Notification) {
            if parent.focus == parent.noteID { parent.focus = nil }
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            isEditing = true
            parent.text = textView.string
            isEditing = false
            scrollCaretIntoView(textView)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard !isApplyingOutsideChange, let textView = notification.object as? NSTextView else { return }
            // Clicking into the note counts as typing in it.
            if textView.window?.firstResponder === textView, parent.focus != parent.noteID { parent.focus = parent.noteID }
            scrollCaretIntoView(textView)
        }

        /// Lays out up to the caret first, so the scroll lands on the new line right away.
        private func scrollCaretIntoView(_ textView: NSTextView) {
            if let layoutManager = textView.layoutManager, let container = textView.textContainer {
                layoutManager.ensureLayout(for: container)
            }
            textView.scrollRangeToVisible(textView.selectedRange())
        }
    }
}
