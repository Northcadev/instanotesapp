import SwiftUI
import UIKit
import Observation

@main
struct ReelNotesApp: App {
    @State private var store = Store()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
        }
    }
}

enum Route: Hashable {
    case folder(FolderFilter)
    case board(UUID)
}

struct ComposeRequest: Identifiable {
    let id = UUID()
    var folder: FolderFilter
}

@Observable
final class Router {
    /// Starts inside "All Boards" with a "Folders" back button, just like Notes.
    var path: [Route] = [.folder(.all)]
    var compose: ComposeRequest?

    func open(_ boardID: UUID) {
        if case .board = path.last {
            path.removeLast()
        }
        path.append(.board(boardID))
    }

    func show(_ board: Board) {
        let folder: FolderFilter = board.folderID.map { .folder($0) } ?? .all
        path = [.folder(folder), .board(board.id)]
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var router = Router()

    var body: some View {
        NavigationStack(path: $router.path) {
            FoldersView()
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .folder(let filter):
                        BoardsListView(filter: filter)
                    case .board(let id):
                        BoardView(boardID: id)
                    }
                }
        }
        .environment(router)
        .tint(.notesAccent)
        .sheet(item: $router.compose) { request in
            NewBoardSheet(request: request)
                .environment(store)
                .environment(router)
                .tint(.notesAccent)
        }
        .onAppear {
            #if DEBUG
            // Used by the simulator screenshot workflow only.
            if ProcessInfo.processInfo.arguments.contains("-demoFolders") { router.path = [] }
            #endif
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active:
                let imported = store.importInbox()
                // Shared a single reel? Jump straight into its board.
                if imported.count == 1, let board = store.board(imported[0]) {
                    router.show(board)
                }
            case .background:
                store.saveNow()
            default:
                break
            }
        }
    }
}
