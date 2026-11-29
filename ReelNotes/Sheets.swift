import SwiftUI
import UIKit

// MARK: - New board (compose button)

struct NewBoardSheet: View {
    let request: ComposeRequest

    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss

    @State private var linkText = ""
    @State private var title = ""
    @FocusState private var focusedField: Field?

    private enum Field { case link, title }

    private var parsedURL: URL? { LinkParser.firstURL(in: linkText) }
    private var linkIsInvalid: Bool { !linkText.trimmed.isEmpty && parsedURL == nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("instagram.com/reel/…", text: $linkText)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focusedField, equals: .link)
                    PasteButton(payloadType: String.self) { strings in
                        guard let first = strings.first else { return }
                        DispatchQueue.main.async { linkText = first }
                    }
                } header: {
                    Text("Reel or Post Link")
                } footer: {
                    if linkIsInvalid {
                        Text("That doesn't look like a link.")
                            .foregroundStyle(.red)
                    } else {
                        Text("Tip: in Instagram, tap the share button and choose Reel Notes to skip this step.")
                    }
                }

                Section {
                    TextField("Title (optional)", text: $title)
                        .focused($focusedField, equals: .title)
                } footer: {
                    Text("Leave the link empty to start a blank board around an idea.")
                }
            }
            .navigationTitle("New Board")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { create() }
                        .fontWeight(.semibold)
                        .disabled(linkIsInvalid)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear { focusedField = .link }
    }

    private func create() {
        let source = parsedURL.map { LinkParser.makeSource(from: $0) }
        let typedTitle = title.trimmed
        let finalTitle: String
        if !typedTitle.isEmpty {
            finalTitle = typedTitle
        } else if let source {
            finalTitle = MetadataFetcher.suggestedTitle(for: source)
        } else {
            finalTitle = "New Board"
        }

        var folderID: UUID?
        if case .folder(let id) = request.folder { folderID = id }

        let id = store.createBoard(title: finalTitle, source: source, folderID: folderID)
        dismiss()
        router.open(id)
    }
}

// MARK: - Move to folder

struct MoveBoardSheet: View {
    let boardID: UUID

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var showNewFolder = false
    @State private var newFolderName = ""

    var body: some View {
        let current = store.board(boardID)?.folderID

        NavigationStack {
            List {
                Section {
                    folderButton(name: "No Folder", systemImage: "tray", id: nil, current: current)
                    ForEach(store.folders) { folder in
                        folderButton(name: folder.name, systemImage: "folder", id: folder.id, current: current)
                    }
                }
                Section {
                    Button {
                        newFolderName = ""
                        showNewFolder = true
                    } label: {
                        Label("New Folder", systemImage: "folder.badge.plus")
                    }
                }
            }
            .navigationTitle("Move to Folder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .alert("New Folder", isPresented: $showNewFolder) {
                TextField("Name", text: $newFolderName)
                Button("Cancel", role: .cancel) {}
                Button("Save") {
                    let name = newFolderName.trimmed
                    guard !name.isEmpty else { return }
                    let id = store.addFolder(named: name)
                    store.move(boardID, to: id)
                    dismiss()
                }
            } message: {
                Text("The board will be moved into the new folder.")
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func folderButton(name: String, systemImage: String, id: UUID?, current: UUID?) -> some View {
        Button {
            store.move(boardID, to: id)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .foregroundStyle(Color.notesAccent)
                    .frame(width: 26)
                Text(name)
                    .foregroundStyle(.primary)
                Spacer()
                if current == id {
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.notesAccent)
                }
            }
        }
    }
}
