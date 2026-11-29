import Foundation

enum LinkParser {
    static func firstURL(in text: String) -> URL? {
        let trimmed = text.trimmed
        guard !trimmed.isEmpty,
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        else { return nil }
        let range = NSRange(trimmed.startIndex..., in: trimmed)
        guard let url = detector.firstMatch(in: trimmed, options: [], range: range)?.url else { return nil }
        if url.scheme == nil || url.scheme == "http" {
            var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            components?.scheme = "https"
            return components?.url ?? url
        }
        return url
    }

    static func isInstagram(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return host == "instagram.com" || host.hasSuffix(".instagram.com") || host == "instagr.am"
    }

    /// Turns any shared URL into a board source. Instagram links are cleaned
    /// (tracking parameters removed) and their shortcode is pulled out so we can embed them.
    static func makeSource(from url: URL) -> ReelSource {
        guard isInstagram(url) else {
            return ReelSource(url: url, kind: .link)
        }

        // Shortcodes are case-sensitive, so keep the original parts and match on a lowercased copy.
        let parts = url.pathComponents.filter { $0 != "/" }
        let lowered = parts.map { $0.lowercased() }

        // instagram.com/share/reel/<token> links redirect to the real post; resolve them later.
        if lowered.first == "share" {
            let kind: SourceKind = lowered.dropFirst().first == "p" ? .post : .reel
            return ReelSource(url: url, kind: kind)
        }

        let markers: [String: SourceKind] = ["reel": .reel, "reels": .reel, "tv": .reel, "p": .post]
        for (index, part) in lowered.enumerated() {
            guard let kind = markers[part], index + 1 < parts.count else { continue }
            let code = parts[index + 1]
            let path = kind == .post ? "p" : "reel"
            let clean = URL(string: "https://www.instagram.com/\(path)/\(code)/") ?? url
            return ReelSource(url: clean, kind: kind, shortcode: code)
        }
        return ReelSource(url: url, kind: .post)
    }

    /// The page shown in the in-app viewer. Instagram's embed page works without logging in.
    static func viewerURL(for source: ReelSource) -> URL {
        if let code = source.shortcode {
            let path = source.kind == .post ? "p" : "reel"
            if let url = URL(string: "https://www.instagram.com/\(path)/\(code)/embed/captioned/") {
                return url
            }
        }
        return source.url
    }
}
