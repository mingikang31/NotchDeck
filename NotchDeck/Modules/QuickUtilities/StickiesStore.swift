import Foundation
import Observation
import OSLog
import SwiftUI

/// Sticky note colors (the classic Stickies palette, a little softer).
nonisolated enum StickyColor: String, Codable, CaseIterable, Identifiable, Sendable {
    case yellow, blue, green, pink, purple, gray

    var id: String { rawValue }

    var displayName: String { rawValue.capitalized }

    var paper: Color {
        switch self {
        case .yellow: Color(red: 1.00, green: 0.93, blue: 0.55)
        case .blue: Color(red: 0.69, green: 0.86, blue: 1.00)
        case .green: Color(red: 0.72, green: 0.94, blue: 0.66)
        case .pink: Color(red: 1.00, green: 0.75, blue: 0.84)
        case .purple: Color(red: 0.84, green: 0.76, blue: 1.00)
        case .gray: Color(red: 0.88, green: 0.88, blue: 0.86)
        }
    }

    /// Slightly darker band along the top of the note.
    var band: Color {
        switch self {
        case .yellow: Color(red: 0.98, green: 0.86, blue: 0.36)
        case .blue: Color(red: 0.55, green: 0.77, blue: 0.98)
        case .green: Color(red: 0.58, green: 0.87, blue: 0.51)
        case .pink: Color(red: 0.98, green: 0.62, blue: 0.75)
        case .purple: Color(red: 0.74, green: 0.64, blue: 0.98)
        case .gray: Color(red: 0.78, green: 0.78, blue: 0.76)
        }
    }

    /// The color after this one, for new notes (so neighbors differ).
    var next: StickyColor {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }
}

nonisolated struct StickyNote: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var text = ""
    var color: StickyColor = .yellow
    var created = Date()
    var modified = Date()

    /// First line, for the page list and accessibility.
    var title: String {
        let line = text.split(separator: "\n", omittingEmptySubsequences: true).first.map(String.init) ?? ""
        return line.isEmpty ? "Empty note" : line
    }
}

/// Notes kept for later, saved as JSON in Application Support/NotchDeck/stickies.json. Typing saves
/// shortly after you pause (and on quit), so a note is never lost when the notch closes.
@Observable
final class StickiesStore {
    private(set) var notes: [StickyNote] = []
    /// The note in the middle of the carousel.
    var currentID: StickyNote.ID?
    private(set) var lastError: String?
    /// The last deleted note, for Undo.
    private(set) var recentlyDeleted: (note: StickyNote, index: Int)?

    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private let logger = Logger(subsystem: "com.notchdeck.NotchDeck", category: "Stickies")

    static let saveDelay: Duration = .milliseconds(600)

    init(directory: URL = URL.applicationSupportDirectory.appending(path: "NotchDeck", directoryHint: .isDirectory)) {
        fileURL = directory.appending(path: "stickies.json")
        load()
        currentID = notes.first?.id
    }

    var currentIndex: Int? { notes.firstIndex { $0.id == currentID } ?? (notes.isEmpty ? nil : 0) }
    var current: StickyNote? { currentIndex.map { notes[$0] } }

    // MARK: Editing

    /// Adds an empty note right after the current one and makes it current.
    @discardableResult
    func add() -> StickyNote {
        let color = current?.color.next ?? .yellow
        let note = StickyNote(color: color)
        let index = currentIndex.map { $0 + 1 } ?? notes.count
        notes.insert(note, at: index)
        currentID = note.id
        recentlyDeleted = nil
        save()
        return note
    }

    func setText(_ text: String, for id: StickyNote.ID) {
        guard let index = notes.firstIndex(where: { $0.id == id }), notes[index].text != text else { return }
        notes[index].text = text
        notes[index].modified = Date()
        scheduleSave()
    }

    func setColor(_ color: StickyColor, for id: StickyNote.ID) {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[index].color = color
        notes[index].modified = Date()
        save()
    }

    func delete(_ id: StickyNote.ID) {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return }
        let note = notes.remove(at: index)
        recentlyDeleted = note.text.isEmpty ? nil : (note, index)
        if currentID == id {
            currentID = notes.isEmpty ? nil : notes[min(index, notes.count - 1)].id
        }
        save()
    }

    func undoDelete() {
        guard let (note, index) = recentlyDeleted else { return }
        notes.insert(note, at: min(index, notes.count))
        currentID = note.id
        recentlyDeleted = nil
        save()
    }

    // MARK: Moving through the carousel

    func select(_ id: StickyNote.ID) {
        guard notes.contains(where: { $0.id == id }) else { return }
        currentID = id
    }

    /// Moves `offset` notes (clamped to the ends). Returns false when already at that end.
    @discardableResult
    func move(by offset: Int) -> Bool {
        guard let index = currentIndex else { return false }
        let target = min(max(index + offset, 0), notes.count - 1)
        guard target != index else { return false }
        currentID = notes[target].id
        return true
    }

    // MARK: Persistence

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        do {
            notes = try JSONDecoder().decode([StickyNote].self, from: data)
        } catch {
            lastError = "Couldn't read your stickies: \(error.localizedDescription)"
            logger.error("Couldn't read stickies: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: Self.saveDelay)
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    /// Writes now (also called on quit for a pending edit).
    func save() {
        saveTask?.cancel()
        saveTask = nil
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(notes).write(to: fileURL, options: .atomic)
            lastError = nil
        } catch {
            lastError = "Couldn't save your stickies: \(error.localizedDescription)"
            logger.error("Couldn't save stickies: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Saves a pending edit right away (on quit).
    func flush() {
        if saveTask != nil { save() }
    }
}
