import Foundation
import LinkPresentation
import UIKit

struct FetchedMetadata {
    var title: String?
    var resolvedURL: URL?
    var image: UIImage?
}

enum MetadataFetcher {
    /// Uses Apple's LinkPresentation (the same thing Messages uses for link previews)
    /// to grab the cover image and caption of a reel or post.
    @MainActor
    static func fetch(_ url: URL) async -> FetchedMetadata {
        let provider = LPMetadataProvider()
        provider.timeout = 15
        guard let metadata = try? await provider.startFetchingMetadata(for: url) else {
            return FetchedMetadata()
        }
        var result = FetchedMetadata(title: metadata.title, resolvedURL: metadata.url)
        if let imageProvider = metadata.imageProvider {
            result.image = await loadImage(from: imageProvider)
        }
        return result
    }

    private static func loadImage(from provider: NSItemProvider) async -> UIImage? {
        await withCheckedContinuation { continuation in
            provider.loadObject(ofClass: UIImage.self) { object, _ in
                continuation.resume(returning: object as? UIImage)
            }
        }
    }

    /// Instagram titles usually look like: `Name on Instagram: "caption…"`.
    static func parseTitle(_ rawTitle: String?, isInstagram: Bool) -> (author: String?, caption: String?) {
        guard let title = rawTitle?.trimmed, !title.isEmpty else { return (nil, nil) }
        guard isInstagram else { return (nil, title) }

        let ignored = ["instagram", "login • instagram", "instagram photos and videos"]
        if ignored.contains(title.lowercased()) { return (nil, nil) }

        if let range = title.range(of: " on Instagram: ") {
            let author = String(title[..<range.lowerBound]).trimmed
            let quotes = CharacterSet(charactersIn: "\"“”'")
            let caption = String(title[range.upperBound...]).trimmed.trimmingCharacters(in: quotes).trimmed
            return (author.isEmpty ? nil : author, caption.isEmpty ? nil : caption)
        }
        if let range = title.range(of: " • ") {
            let author = String(title[..<range.lowerBound]).trimmed
            return (author.isEmpty ? nil : author, nil)
        }
        return (nil, title)
    }

    static func suggestedTitle(for source: ReelSource) -> String {
        if let caption = source.caption?.trimmed, !caption.isEmpty {
            let firstLine = caption.components(separatedBy: .newlines).map { $0.trimmed }.first { !$0.isEmpty } ?? caption
            if firstLine.count > 60 {
                return String(firstLine.prefix(57)).trimmed + "…"
            }
            return firstLine
        }
        if let author = source.author, !author.isEmpty {
            switch source.kind {
            case .reel: return "Reel by \(author)"
            case .post: return "Post by \(author)"
            case .link: return author
            }
        }
        switch source.kind {
        case .reel: return "Instagram Reel"
        case .post: return "Instagram Post"
        case .link: return source.url.host ?? "Saved Link"
        }
    }
}

extension ReelSource {
    /// Applies the text part of fetched metadata (author, caption, resolved link).
    mutating func applyText(_ meta: FetchedMetadata) {
        if shortcode == nil, let resolved = meta.resolvedURL {
            let reparsed = LinkParser.makeSource(from: resolved)
            if reparsed.shortcode != nil {
                url = reparsed.url
                kind = reparsed.kind
                shortcode = reparsed.shortcode
            }
        }
        let parsed = MetadataFetcher.parseTitle(meta.title, isInstagram: LinkParser.isInstagram(url))
        if let author = parsed.author { self.author = author }
        if let caption = parsed.caption { self.caption = caption }
        lastFetchAttempt = Date()
    }

    /// Saves a cover image into the shared Images folder.
    mutating func applyImage(_ image: UIImage?, replacing: Bool) {
        guard let image else { return }
        if thumbnailFile != nil && !replacing { return }
        guard let saved = SharedFiles.saveThumbnail(image) else { return }
        if let old = thumbnailFile { SharedFiles.deleteImage(old) }
        thumbnailFile = saved.file
        aspectRatio = saved.aspect
    }
}
