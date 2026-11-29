import SwiftUI
import UIKit
import UniformTypeIdentifiers
import Observation

@Observable
final class ShareModel {
    var source: ReelSource?
    var title = ""
    var thought = ""
    var folderID: UUID?
    var folders: [Folder] = []
    var previewImage: UIImage?
    var isLoading = true
    var didFail = false

    @ObservationIgnored weak var context: NSExtensionContext?
    @ObservationIgnored private var lastSuggestedTitle = ""

    func start() {
        folders = SharedFiles.loadSnapshot()?.folders ?? []

        Task { @MainActor in
            guard let url = await ShareModel.extractURL(from: self.context) else {
                self.didFail = true
                self.isLoading = false
                return
            }
            var source = LinkParser.makeSource(from: url)
            self.source = source
            self.suggestTitle(MetadataFetcher.suggestedTitle(for: source))

            let meta = await MetadataFetcher.fetch(source.url)
            source.applyText(meta)
            self.source = source
            self.previewImage = meta.image
            self.suggestTitle(MetadataFetcher.suggestedTitle(for: source))
            self.isLoading = false
        }
    }

    /// Only replaces the title if you haven't typed your own.
    private func suggestTitle(_ suggestion: String) {
        if title.isEmpty || title == lastSuggestedTitle {
            title = suggestion
        }
        lastSuggestedTitle = suggestion
    }

    func save() {
        guard var source else {
            cancel()
            return
        }
        source.applyImage(previewImage, replacing: true)
        if isLoading { source.lastFetchAttempt = nil }

        var notes: [StickyNote] = []
        let firstThought = thought.trimmed
        if !firstThought.isEmpty {
            notes.append(StickyNote(text: firstThought, x: 205, y: -170, color: .yellow, link: .core))
        }

        let finalTitle = title.trimmed.isEmpty ? MetadataFetcher.suggestedTitle(for: source) : title.trimmed
        let board = Board(title: finalTitle, folderID: folderID, source: source, notes: notes)
        try? SharedFiles.writeInbox(board)
        context?.completeRequest(returningItems: [], completionHandler: nil)
    }

    func cancel() {
        let error = NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError)
        context?.cancelRequest(withError: error)
    }

    // MARK: - Finding the link in what was shared

    @MainActor
    static func extractURL(from context: NSExtensionContext?) async -> URL? {
        guard let items = context?.inputItems as? [NSExtensionItem] else { return nil }

        for item in items {
            for provider in item.attachments ?? [] {
                if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
                   let url = await loadURL(from: provider) {
                    return url
                }
            }
        }
        for item in items {
            for provider in item.attachments ?? [] {
                if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
                   let text = await loadText(from: provider),
                   let url = LinkParser.firstURL(in: text) {
                    return url
                }
            }
            if let text = item.attributedContentText?.string, let url = LinkParser.firstURL(in: text) {
                return url
            }
        }
        return nil
    }

    private static func loadURL(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, _ in
                if let url = item as? URL {
                    continuation.resume(returning: url)
                } else if let url = item as? NSURL {
                    continuation.resume(returning: url as URL)
                } else if let string = item as? String {
                    continuation.resume(returning: LinkParser.firstURL(in: string))
                } else if let data = item as? Data, let string = String(data: data, encoding: .utf8) {
                    continuation.resume(returning: LinkParser.firstURL(in: string))
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    private static func loadText(from provider: NSItemProvider) async -> String? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { item, _ in
                if let string = item as? String {
                    continuation.resume(returning: string)
                } else if let string = item as? NSString {
                    continuation.resume(returning: string as String)
                } else if let data = item as? Data {
                    continuation.resume(returning: String(data: data, encoding: .utf8))
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}

// MARK: - The share sheet

struct ShareView: View {
    @Bindable var model: ShareModel

    var body: some View {
        NavigationStack {
            Group {
                if model.didFail {
                    ContentUnavailableView(
                        "No Link Found",
                        systemImage: "link",
                        description: Text("Reel Notes couldn't find a link in what you shared. Try sharing the reel or post itself.")
                    )
                } else {
                    form
                }
            }
            .navigationTitle("Reel Notes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { model.cancel() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { model.save() }
                        .fontWeight(.semibold)
                        .disabled(model.source == nil)
                }
            }
        }
        .tint(.notesAccent)
    }

    private var form: some View {
        Form {
            Section {
                HStack(alignment: .top, spacing: 14) {
                    preview
                        .frame(width: 66, height: 116)
                    VStack(alignment: .leading, spacing: 6) {
                        TextField("Board title", text: $model.title, axis: .vertical)
                            .font(.headline)
                            .lineLimit(1...3)
                        if let author = model.source?.author {
                            Text(author)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        if model.isLoading {
                            HStack(spacing: 6) {
                                ProgressView()
                                    .controlSize(.small)
                                Text("Loading preview…")
                            }
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                TextField("What stood out? Jot your first thought…", text: $model.thought, axis: .vertical)
                    .lineLimit(3...8)
            } header: {
                Text("First Sticky Note")
            }

            Section {
                Picker("Folder", selection: $model.folderID) {
                    Text("None").tag(UUID?.none)
                    ForEach(model.folders) { folder in
                        Text(folder.name).tag(UUID?.some(folder.id))
                    }
                }
            }
        }
    }

    private var preview: some View {
        Color.clear
            .overlay {
                if let image = model.previewImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    LinearGradient(colors: [Color(.systemGray4), Color(.systemGray2)], startPoint: .top, endPoint: .bottom)
                        .overlay {
                            Image(systemName: model.source?.kind == .post ? "photo" : "play.fill")
                                .foregroundStyle(.white)
                        }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
