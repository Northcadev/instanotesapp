import SwiftUI
import UIKit
import Observation

enum FolderFilter: Hashable {
    case all
    case folder(UUID)
    case recentlyDeleted
}

/// All boards and folders. Saved as JSON in the shared App Group container.
@Observable
final class Store {
    var folders: [Folder] = []
    var boards: [Board] = []

    @ObservationIgnored private var pendingSave: DispatchWorkItem?
    @ObservationIgnored private var fetchingIDs = Set<UUID>()

    init() {
        load()
        purgeOldDeleted()
    }

    // MARK: - Persistence

    private func load() {
        let url = AppGroup.storeURL
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            let data = try Data(contentsOf: url)
            let snapshot = try SharedFiles.decoder.decode(StoreSnapshot.self, from: data)
            folders = snapshot.folders
            boards = snapshot.boards
            try? data.write(to: AppGroup.backupURL, options: .atomic)
        } catch {
            // Never overwrite a file we couldn't read: keep a copy so nothing is lost.
            let stamp = Int(Date().timeIntervalSince1970)
            let copy = AppGroup.containerURL.appendingPathComponent("store-unreadable-\(stamp).json")
            try? FileManager.default.copyItem(at: url, to: copy)
        }
    }

    func scheduleSave() {
        pendingSave?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.saveNow() }
        pendingSave = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: item)
    }

    func saveNow() {
        pendingSave?.cancel()
        pendingSave = nil
        try? SharedFiles.save(StoreSnapshot(folders: folders, boards: boards))
    }

    /// Pulls in boards created from the Instagram share sheet.
    @discardableResult
    func importInbox() -> [UUID] {
        let items = SharedFiles.readInbox()
        guard !items.isEmpty else { return [] }

        var imported: [UUID] = []
        for item in items where !boards.contains(where: { $0.id == item.board.id }) {
            var board = item.board
            if let folderID = board.folderID, !folders.contains(where: { $0.id == folderID }) {
                board.folderID = nil
            }
            boards.append(board)
            imported.append(board.id)
        }
        saveNow()
        for item in items {
            try? FileManager.default.removeItem(at: item.url)
        }
        for id in imported {
            refreshMetadataIfNeeded(id)
        }
        return imported
    }

    // MARK: - Queries

    func board(_ id: UUID) -> Board? {
        boards.first { $0.id == id }
    }

    func filteredBoards(_ filter: FolderFilter) -> [Board] {
        switch filter {
        case .all:
            return boards.filter { $0.deletedAt == nil }
        case .folder(let id):
            return boards.filter { $0.deletedAt == nil && $0.folderID == id }
        case .recentlyDeleted:
            return boards.filter { $0.deletedAt != nil }
        }
    }

    func count(in filter: FolderFilter) -> Int {
        filteredBoards(filter).count
    }

    func folderName(_ id: UUID?) -> String? {
        guard let id else { return nil }
        return folders.first { $0.id == id }?.name
    }

    func title(for filter: FolderFilter) -> String {
        switch filter {
        case .all: return "All Boards"
        case .folder(let id): return folderName(id) ?? "Folder"
        case .recentlyDeleted: return "Recently Deleted"
        }
    }

    // MARK: - Boards

    func updateBoard(_ id: UUID, touch: Bool = true, _ change: (inout Board) -> Void) {
        guard let index = boards.firstIndex(where: { $0.id == id }) else { return }
        change(&boards[index])
        if touch { boards[index].updatedAt = Date() }
        scheduleSave()
    }

    @discardableResult
    func createBoard(title: String, source: ReelSource?, folderID: UUID?) -> UUID {
        let board = Board(title: title, folderID: folderID, source: source)
        boards.append(board)
        saveNow()
        refreshMetadataIfNeeded(board.id)
        return board.id
    }

    func moveToTrash(_ id: UUID) {
        updateBoard(id, touch: false) {
            $0.deletedAt = Date()
            $0.isPinned = false
        }
    }

    func recover(_ id: UUID) {
        updateBoard(id, touch: false) { $0.deletedAt = nil }
    }

    func deletePermanently(_ id: UUID) {
        if let file = board(id)?.source?.thumbnailFile {
            SharedFiles.deleteImage(file)
        }
        boards.removeAll { $0.id == id }
        saveNow()
    }

    func emptyRecentlyDeleted() {
        for board in boards where board.deletedAt != nil {
            if let file = board.source?.thumbnailFile { SharedFiles.deleteImage(file) }
        }
        boards.removeAll { $0.deletedAt != nil }
        saveNow()
    }

    private func purgeOldDeleted() {
        let cutoff = Date().addingTimeInterval(-30 * 24 * 60 * 60)
        let expired = boards.filter { ($0.deletedAt ?? .distantFuture) < cutoff }
        guard !expired.isEmpty else { return }
        for board in expired {
            if let file = board.source?.thumbnailFile { SharedFiles.deleteImage(file) }
        }
        boards.removeAll { ($0.deletedAt ?? .distantFuture) < cutoff }
        saveNow()
    }

    func togglePin(_ id: UUID) {
        updateBoard(id, touch: false) { $0.isPinned.toggle() }
    }

    func move(_ id: UUID, to folderID: UUID?) {
        updateBoard(id, touch: false) { $0.folderID = folderID }
    }

    // MARK: - Sticky notes

    @discardableResult
    func addNote(to boardID: UUID, at point: CGPoint, link: NoteLink, color: NoteColor) -> UUID {
        let note = StickyNote(x: Double(point.x), y: Double(point.y), color: color, link: link)
        updateBoard(boardID) { $0.notes.append(note) }
        return note.id
    }

    func updateNote(_ noteID: UUID, in boardID: UUID, _ change: (inout StickyNote) -> Void) {
        updateBoard(boardID) { board in
            if let index = board.notes.firstIndex(where: { $0.id == noteID }) {
                change(&board.notes[index])
            }
        }
    }

    func deleteNote(_ noteID: UUID, in boardID: UUID) {
        updateBoard(boardID) { board in
            guard let note = board.notes.first(where: { $0.id == noteID }) else { return }
            // Anything branching off this note gets re-attached to whatever it was attached to.
            for index in board.notes.indices where board.notes[index].link == .note(noteID) {
                board.notes[index].link = note.link
            }
            board.notes.removeAll { $0.id == noteID }
        }
    }

    // MARK: - Folders

    @discardableResult
    func addFolder(named name: String) -> UUID {
        let folder = Folder(name: name)
        folders.append(folder)
        saveNow()
        return folder.id
    }

    func renameFolder(_ id: UUID, to name: String) {
        guard !name.isEmpty, let index = folders.firstIndex(where: { $0.id == id }) else { return }
        folders[index].name = name
        saveNow()
    }

    /// Like Notes: deleting a folder moves its boards to Recently Deleted.
    func deleteFolder(_ id: UUID) {
        folders.removeAll { $0.id == id }
        for index in boards.indices where boards[index].folderID == id {
            boards[index].folderID = nil
            if boards[index].deletedAt == nil {
                boards[index].deletedAt = Date()
                boards[index].isPinned = false
            }
        }
        saveNow()
    }

    // MARK: - Link previews

    func refreshMetadataIfNeeded(_ id: UUID, force: Bool = false) {
        guard let source = board(id)?.source else { return }
        if !force {
            let hasPreview = source.thumbnailFile != nil && (source.caption != nil || source.author != nil)
            if hasPreview { return }
            if let last = source.lastFetchAttempt, Date().timeIntervalSince(last) < 10 * 60 { return }
        }
        guard !fetchingIDs.contains(id) else { return }
        fetchingIDs.insert(id)

        Task { @MainActor in
            let meta = await MetadataFetcher.fetch(source.url)
            self.fetchingIDs.remove(id)
            self.updateBoard(id, touch: false) { board in
                guard var updated = board.source else { return }
                let titleWasDefault = board.title.trimmed.isEmpty
                    || board.title == MetadataFetcher.suggestedTitle(for: updated)
                updated.applyText(meta)
                updated.applyImage(meta.image, replacing: force)
                board.source = updated
                if titleWasDefault {
                    board.title = MetadataFetcher.suggestedTitle(for: updated)
                }
            }
        }
    }
}
