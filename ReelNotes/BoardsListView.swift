import SwiftUI
import UIKit

struct BoardsListView: View {
    let filter: FolderFilter

    @Environment(Store.self) private var store
    @Environment(Router.self) private var router

    @State private var searchText = ""
    @State private var movingBoard: Board?
    @State private var confirmDeleteAll = false

    private var isTrash: Bool { filter == .recentlyDeleted }

    private var visibleBoards: [Board] {
        let query = searchText.trimmed
        let base = store.filteredBoards(filter)
        let matched = query.isEmpty ? base : base.filter { $0.matches(query) }
        return matched.sorted { $0.updatedAt > $1.updatedAt }
    }

    var body: some View {
        let boards = visibleBoards
        let pinned = isTrash ? [] : boards.filter { $0.isPinned }
        let others = isTrash ? boards : boards.filter { !$0.isPinned }
        let sections = BoardSection.group(others)

        List {
            if isTrash && !boards.isEmpty {
                Section {
                    Text("Boards are available here for 30 days. After that time, boards will be permanently deleted.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            if !pinned.isEmpty {
                Section {
                    rows(pinned)
                } header: {
                    SectionHeader(title: "Pinned", systemImage: "pin.fill")
                }
            }

            ForEach(sections) { section in
                Section {
                    rows(section.boards)
                } header: {
                    SectionHeader(title: section.title)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(store.title(for: filter))
        .searchable(text: $searchText)
        .overlay {
            if boards.isEmpty {
                if searchText.trimmed.isEmpty {
                    emptyState
                } else {
                    ContentUnavailableView.search(text: searchText)
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .status) {
                Text(countLabel(boards.count))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
            ToolbarItemGroup(placement: .bottomBar) {
                Spacer()
                if isTrash {
                    Button("Delete All") { confirmDeleteAll = true }
                        .disabled(boards.isEmpty)
                } else {
                    Button {
                        router.compose = ComposeRequest(folder: filter)
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                    .accessibilityLabel("New Board")
                }
            }
        }
        .sheet(item: $movingBoard) { board in
            MoveBoardSheet(boardID: board.id)
                .environment(store)
                .tint(.notesAccent)
        }
        .confirmationDialog("Delete all boards in Recently Deleted?", isPresented: $confirmDeleteAll, titleVisibility: .visible) {
            Button("Delete All", role: .destructive) { store.emptyRecentlyDeleted() }
        } message: {
            Text("This can't be undone.")
        }
    }

    @ViewBuilder
    private func rows(_ boards: [Board]) -> some View {
        ForEach(boards) { board in
            NavigationLink(value: Route.board(board.id)) {
                BoardRow(board: board, folderName: filter == .all ? store.folderName(board.folderID) : nil)
            }
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                if isTrash {
                    Button {
                        withAnimation { store.recover(board.id) }
                    } label: {
                        Label("Recover", systemImage: "arrow.uturn.backward")
                    }
                    .tint(.blue)
                } else {
                    Button {
                        withAnimation { store.togglePin(board.id) }
                    } label: {
                        Label(board.isPinned ? "Unpin" : "Pin", systemImage: board.isPinned ? "pin.slash.fill" : "pin.fill")
                    }
                    .tint(.orange)
                }
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                if isTrash {
                    Button(role: .destructive) {
                        withAnimation { store.deletePermanently(board.id) }
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                } else {
                    Button(role: .destructive) {
                        withAnimation { store.moveToTrash(board.id) }
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    Button {
                        movingBoard = board
                    } label: {
                        Label("Move", systemImage: "folder")
                    }
                    .tint(.purple)
                }
            }
            .contextMenu {
                if isTrash {
                    Button {
                        store.recover(board.id)
                    } label: {
                        Label("Recover", systemImage: "arrow.uturn.backward")
                    }
                    Button(role: .destructive) {
                        store.deletePermanently(board.id)
                    } label: {
                        Label("Delete Permanently", systemImage: "trash")
                    }
                } else {
                    Button {
                        store.togglePin(board.id)
                    } label: {
                        Label(board.isPinned ? "Unpin Board" : "Pin Board", systemImage: board.isPinned ? "pin.slash" : "pin")
                    }
                    Button {
                        movingBoard = board
                    } label: {
                        Label("Move", systemImage: "folder")
                    }
                    Divider()
                    Button(role: .destructive) {
                        store.moveToTrash(board.id)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if isTrash {
            ContentUnavailableView("No Boards", systemImage: "trash", description: Text("Deleted boards show up here for 30 days."))
        } else {
            ContentUnavailableView {
                Label("No Boards", systemImage: "square.on.square.dashed")
            } description: {
                Text("In Instagram, tap the share button on a reel or post and choose Reel Notes. Or tap the compose button to paste a link.")
            } actions: {
                Button("New Board") {
                    router.compose = ComposeRequest(folder: filter)
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private func countLabel(_ count: Int) -> String {
        count == 1 ? "1 Board" : "\(count) Boards"
    }
}

// MARK: - Row

struct BoardRow: View {
    let board: Board
    let folderName: String?

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(board.displayTitle)
                    .font(.headline)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(board.updatedAt.notesListLabel)
                        .foregroundStyle(Color.primary.opacity(0.75))
                    Text(board.previewText)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .font(.subheadline)
                if let folderName {
                    HStack(spacing: 4) {
                        Image(systemName: "folder")
                            .font(.caption)
                        Text(folderName)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if board.source != nil {
                BoardThumbnail(source: board.source)
                    .frame(width: 52, height: 52)
            }
        }
        .padding(.vertical, 3)
    }
}

struct BoardThumbnail: View {
    let source: ReelSource?

    var body: some View {
        Color.clear
            .overlay {
                if let file = source?.thumbnailFile, let image = ImageCache.shared.image(for: file) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    LinearGradient(colors: [Color(.systemGray4), Color(.systemGray3)], startPoint: .top, endPoint: .bottom)
                        .overlay {
                            Image(systemName: source?.kind == .post ? "photo" : "play.fill")
                                .foregroundStyle(.white)
                        }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
            )
    }
}

// MARK: - Date sections (Today, Yesterday, Previous 7 Days…)

struct BoardSection: Identifiable {
    let id: String
    let title: String
    var boards: [Board]

    static func group(_ boards: [Board], now: Date = Date()) -> [BoardSection] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        var sections: [BoardSection] = []

        func add(_ key: String, _ title: String, _ board: Board) {
            if let index = sections.firstIndex(where: { $0.id == key }) {
                sections[index].boards.append(board)
            } else {
                sections.append(BoardSection(id: key, title: title, boards: [board]))
            }
        }

        for board in boards {
            let date = board.updatedAt
            let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: today).day ?? 0
            if days <= 0 {
                add("today", "Today", board)
            } else if days == 1 {
                add("yesterday", "Yesterday", board)
            } else if days < 7 {
                add("week", "Previous 7 Days", board)
            } else if days < 30 {
                add("month", "Previous 30 Days", board)
            } else if calendar.isDate(date, equalTo: now, toGranularity: .year) {
                let month = date.formatted(.dateTime.month(.wide))
                add("m-\(month)", month, board)
            } else {
                let year = date.formatted(.dateTime.year())
                add("y-\(year)", year, board)
            }
        }
        return sections
    }
}

extension Date {
    /// "9:41 PM", "Yesterday", "Tuesday" or "11/2/26", like the Notes list.
    var notesListLabel: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(self) {
            return formatted(date: .omitted, time: .shortened)
        }
        if calendar.isDateInYesterday(self) {
            return "Yesterday"
        }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: self), to: calendar.startOfDay(for: Date())).day ?? 99
        if days < 7 {
            return formatted(.dateTime.weekday(.wide))
        }
        return formatted(date: .numeric, time: .omitted)
    }
}

// MARK: - Image cache

final class ImageCache {
    static let shared = ImageCache()
    private let cache = NSCache<NSString, UIImage>()

    func image(for file: String) -> UIImage? {
        if let cached = cache.object(forKey: file as NSString) {
            return cached
        }
        guard let image = UIImage(contentsOfFile: SharedFiles.imageURL(file).path) else { return nil }
        cache.setObject(image, forKey: file as NSString)
        return image
    }
}
