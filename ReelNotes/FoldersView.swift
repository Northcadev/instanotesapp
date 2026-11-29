import SwiftUI
import UIKit

struct FoldersView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router

    @State private var showNewFolder = false
    @State private var newFolderName = ""
    @State private var renamingFolder: Folder?
    @State private var renameText = ""
    @State private var deletingFolder: Folder?

    var body: some View {
        List {
            Section {
                NavigationLink(value: Route.folder(.all)) {
                    FolderRow(name: "All Boards", systemImage: "folder", count: store.count(in: .all))
                }

                ForEach(store.folders) { folder in
                    NavigationLink(value: Route.folder(.folder(folder.id))) {
                        FolderRow(name: folder.name, systemImage: "folder", count: store.count(in: .folder(folder.id)))
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            deletingFolder = folder
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        Button {
                            renameText = folder.name
                            renamingFolder = folder
                        } label: {
                            Label("Rename", systemImage: "pencil")
                        }
                        .tint(.indigo)
                    }
                    .contextMenu {
                        Button {
                            renameText = folder.name
                            renamingFolder = folder
                        } label: {
                            Label("Rename", systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            deletingFolder = folder
                        } label: {
                            Label("Delete Folder", systemImage: "trash")
                        }
                    }
                }

                if store.count(in: .recentlyDeleted) > 0 {
                    NavigationLink(value: Route.folder(.recentlyDeleted)) {
                        FolderRow(name: "Recently Deleted", systemImage: "trash", count: store.count(in: .recentlyDeleted))
                    }
                }
            } header: {
                SectionHeader(title: "On My iPhone")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Folders")
        .toolbar {
            ToolbarItemGroup(placement: .bottomBar) {
                Button {
                    newFolderName = ""
                    showNewFolder = true
                } label: {
                    Image(systemName: "folder.badge.plus")
                }
                .accessibilityLabel("New Folder")

                Spacer()

                Button {
                    router.compose = ComposeRequest(folder: .all)
                } label: {
                    Image(systemName: "square.and.pencil")
                }
                .accessibilityLabel("New Board")
            }
        }
        .alert("New Folder", isPresented: $showNewFolder) {
            TextField("Name", text: $newFolderName)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let name = newFolderName.trimmed
                if !name.isEmpty { store.addFolder(named: name) }
            }
        } message: {
            Text("Enter a name for this folder.")
        }
        .alert("Rename Folder", isPresented: isRenaming) {
            TextField("Name", text: $renameText)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                if let folder = renamingFolder {
                    store.renameFolder(folder.id, to: renameText.trimmed)
                }
            }
        }
        .confirmationDialog("Delete Folder?", isPresented: isDeleting, titleVisibility: .visible, presenting: deletingFolder) { folder in
            Button("Delete Folder", role: .destructive) {
                store.deleteFolder(folder.id)
            }
        } message: { _ in
            Text("Boards in this folder will be moved to Recently Deleted.")
        }
    }

    private var isRenaming: Binding<Bool> {
        Binding(get: { renamingFolder != nil }, set: { if !$0 { renamingFolder = nil } })
    }

    private var isDeleting: Binding<Bool> {
        Binding(get: { deletingFolder != nil }, set: { if !$0 { deletingFolder = nil } })
    }
}

struct FolderRow: View {
    let name: String
    let systemImage: String
    let count: Int

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(Color.notesAccent)
                .frame(width: 28)
            Text(name)
            Spacer()
            Text("\(count)")
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

struct SectionHeader: View {
    let title: String
    var systemImage: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let systemImage {
                Image(systemName: systemImage)
            }
            Text(title)
        }
        .font(.title3.weight(.bold))
        .foregroundStyle(.primary)
        .textCase(nil)
        .padding(.leading, -4)
    }
}
