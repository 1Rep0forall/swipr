import Foundation
import Observation

/// Remembers keep / delete decisions and the undo history.
/// Stored only on this device, in the app's private Application Support folder.
@MainActor
@Observable
final class DecisionStore {
    struct UndoEntry: Codable {
        let mediaId: String
        let previous: MediaDecision
        let new: MediaDecision
    }

    private struct Snapshot: Codable {
        var decisions: [String: MediaDecision]
        var undo: [UndoEntry]
    }

    private(set) var decisions: [String: MediaDecision] = [:]
    private(set) var undoStack: [UndoEntry] = []

    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private let fileURL: URL
    private static let maxUndo = 500

    init() {
        let dir = (try? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )) ?? FileManager.default.temporaryDirectory
        fileURL = dir.appendingPathComponent("swipr-decisions.json")
        load()
    }

    var canUndo: Bool { !undoStack.isEmpty }

    func decision(for id: String) -> MediaDecision {
        decisions[id] ?? .unreviewed
    }

    var pendingDeleteIds: [String] {
        decisions.compactMap { $0.value == .pendingDelete ? $0.key : nil }
    }

    func record(_ decision: MediaDecision, for id: String) {
        let previous = self.decision(for: id)
        guard previous != decision else { return }
        set(decision, for: id)
        undoStack.append(UndoEntry(mediaId: id, previous: previous, new: decision))
        if undoStack.count > Self.maxUndo {
            undoStack.removeFirst(undoStack.count - Self.maxUndo)
        }
        scheduleSave()
    }

    /// Reverts the latest decision. Returns the media id that was restored.
    @discardableResult
    func undo() -> String? {
        guard let last = undoStack.popLast() else { return nil }
        set(last.previous, for: last.mediaId)
        scheduleSave()
        return last.mediaId
    }

    func markKeep(_ ids: [String]) {
        for id in ids where decision(for: id) == .pendingDelete {
            decisions[id] = .keep
        }
        undoStack.removeAll { ids.contains($0.mediaId) }
        scheduleSave()
    }

    /// Forgets everything about these ids (used after deletion and for resets).
    func reset(_ ids: some Sequence<String>) {
        let set = Set(ids)
        guard !set.isEmpty else { return }
        for id in set { decisions[id] = nil }
        undoStack.removeAll { set.contains($0.mediaId) }
        scheduleSave()
    }

    func resetAll() {
        decisions = [:]
        undoStack = []
        scheduleSave()
    }

    /// Drops decisions for items that no longer exist in the library.
    func prune(keeping existingIds: Set<String>) {
        let gone = decisions.keys.filter { !existingIds.contains($0) }
        if !gone.isEmpty { reset(gone) }
    }

    func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        let snapshot = Snapshot(decisions: decisions, undo: undoStack)
        do {
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            // Saving is best-effort; the next change tries again.
        }
    }

    private func set(_ decision: MediaDecision, for id: String) {
        decisions[id] = decision == .unreviewed ? nil : decision
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        decisions = snapshot.decisions
        undoStack = snapshot.undo
    }
}
