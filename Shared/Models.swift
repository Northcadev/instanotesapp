import Foundation
import CoreGraphics

// MARK: - Source (the reel / post at the core of a board)

enum SourceKind: String, Codable {
    case reel
    case post
    case link
}

struct ReelSource: Codable, Hashable {
    var url: URL
    var kind: SourceKind
    var shortcode: String?
    var author: String?
    var caption: String?
    var thumbnailFile: String?
    /// width / height of the thumbnail
    var aspectRatio: Double?
    var lastFetchAttempt: Date?
}

// MARK: - Sticky notes

enum NoteColor: String, Codable, CaseIterable, Identifiable {
    case yellow, orange, pink, purple, blue, green

    var id: String { rawValue }
    var name: String { rawValue.capitalized }
}

/// What a sticky note's pencil line is drawn to.
enum NoteLink: Codable, Hashable {
    case core
    case note(UUID)
    case free
}

struct StickyNote: Codable, Identifiable, Hashable {
    var id: UUID
    var text: String
    var x: Double
    var y: Double
    var color: NoteColor
    var link: NoteLink
    var createdAt: Date

    init(id: UUID = UUID(), text: String = "", x: Double, y: Double,
         color: NoteColor = .yellow, link: NoteLink = .core, createdAt: Date = Date()) {
        self.id = id
        self.text = text
        self.x = x
        self.y = y
        self.color = color
        self.link = link
        self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id, text, x, y, color, link, createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        x = try c.decodeIfPresent(Double.self, forKey: .x) ?? 0
        y = try c.decodeIfPresent(Double.self, forKey: .y) ?? 0
        color = (try? c.decodeIfPresent(NoteColor.self, forKey: .color)) ?? .yellow
        link = (try? c.decodeIfPresent(NoteLink.self, forKey: .link)) ?? .core
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }

    var position: CGPoint { CGPoint(x: x, y: y) }

    /// A small, stable tilt so notes look hand-placed.
    var tilt: Double { Double(Int(id.uuid.0) % 7 - 3) * 0.7 }
}

// MARK: - Boards and folders

struct Board: Codable, Identifiable, Hashable {
    var id: UUID
    var title: String
    var createdAt: Date
    var updatedAt: Date
    var folderID: UUID?
    var isPinned: Bool
    var deletedAt: Date?
    var source: ReelSource?
    var notes: [StickyNote]

    init(id: UUID = UUID(), title: String, createdAt: Date = Date(), updatedAt: Date = Date(),
         folderID: UUID? = nil, isPinned: Bool = false, deletedAt: Date? = nil,
         source: ReelSource? = nil, notes: [StickyNote] = []) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.folderID = folderID
        self.isPinned = isPinned
        self.deletedAt = deletedAt
        self.source = source
        self.notes = notes
    }

    enum CodingKeys: String, CodingKey {
        case id, title, createdAt, updatedAt, folderID, isPinned, deletedAt, source, notes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
        folderID = try c.decodeIfPresent(UUID.self, forKey: .folderID)
        isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        deletedAt = try c.decodeIfPresent(Date.self, forKey: .deletedAt)
        source = try? c.decodeIfPresent(ReelSource.self, forKey: .source)
        notes = (try? c.decodeIfPresent([StickyNote].self, forKey: .notes)) ?? []
    }

    var displayTitle: String {
        title.trimmed.isEmpty ? "New Board" : title
    }

    var previewText: String {
        let written = notes
            .sorted { $0.createdAt < $1.createdAt }
            .first { !$0.text.trimmed.isEmpty }
        if let written {
            return written.text.oneLine
        }
        if let caption = source?.caption, !caption.trimmed.isEmpty {
            return caption.oneLine
        }
        return "No notes yet"
    }

    func matches(_ query: String) -> Bool {
        if title.localizedCaseInsensitiveContains(query) { return true }
        if notes.contains(where: { $0.text.localizedCaseInsensitiveContains(query) }) { return true }
        if let caption = source?.caption, caption.localizedCaseInsensitiveContains(query) { return true }
        if let author = source?.author, author.localizedCaseInsensitiveContains(query) { return true }
        return false
    }
}

struct Folder: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var createdAt: Date

    init(id: UUID = UUID(), name: String, createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
    }
}

struct StoreSnapshot: Codable {
    var version: Int
    var folders: [Folder]
    var boards: [Board]

    init(version: Int = 1, folders: [Folder] = [], boards: [Board] = []) {
        self.version = version
        self.folders = folders
        self.boards = boards
    }

    enum CodingKeys: String, CodingKey {
        case version, folders, boards
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        folders = try c.decodeIfPresent([Folder].self, forKey: .folders) ?? []
        boards = try c.decodeIfPresent([Board].self, forKey: .boards) ?? []
    }
}

// MARK: - Helpers

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }

    var oneLine: String {
        components(separatedBy: .newlines)
            .map { $0.trimmed }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}

extension UUID {
    /// Stable 64-bit seed derived from the UUID bytes.
    var seed: UInt64 {
        let u = uuid
        let bytes: [UInt8] = [u.0, u.1, u.2, u.3, u.4, u.5, u.6, u.7]
        return bytes.reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
    }
}

/// Deterministic random numbers (SplitMix64) so hand-drawn lines don't wiggle between redraws.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
