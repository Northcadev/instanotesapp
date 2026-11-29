import Foundation
import UIKit

/// Files shared between the app and the share extension live in the App Group container.
enum AppGroup {
    static let identifier: String =
        (Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String) ?? "group.com.rorylennon.reelnotes"

    static var isAvailable: Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) != nil
    }

    static let containerURL: URL = {
        if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) {
            return url
        }
        // Falls back to the app's own Documents folder if the App Group isn't set up.
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }()

    static func directory(_ name: String) -> URL {
        let url = containerURL.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static var storeURL: URL { containerURL.appendingPathComponent("store.json") }
    static var backupURL: URL { containerURL.appendingPathComponent("store.backup.json") }
    static var inboxURL: URL { directory("Inbox") }
    static var imagesURL: URL { directory("Images") }
}

enum SharedFiles {
    static let encoder = JSONEncoder()
    static let decoder = JSONDecoder()

    // MARK: Store

    static func loadSnapshot() -> StoreSnapshot? {
        guard let data = try? Data(contentsOf: AppGroup.storeURL) else { return nil }
        return try? decoder.decode(StoreSnapshot.self, from: data)
    }

    static func save(_ snapshot: StoreSnapshot) throws {
        let data = try encoder.encode(snapshot)
        try data.write(to: AppGroup.storeURL, options: .atomic)
    }

    // MARK: Inbox (boards created by the share extension)

    static func writeInbox(_ board: Board) throws {
        let data = try encoder.encode(board)
        let url = AppGroup.inboxURL.appendingPathComponent("\(board.id.uuidString).json")
        try data.write(to: url, options: .atomic)
    }

    static func readInbox() -> [(url: URL, board: Board)] {
        let dir = AppGroup.inboxURL
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
        ) else { return [] }

        var results: [(url: URL, board: Board)] = []
        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file),
                  let board = try? decoder.decode(Board.self, from: data) else { continue }
            results.append((url: file, board: board))
        }
        return results.sorted { $0.board.createdAt < $1.board.createdAt }
    }

    // MARK: Images

    static func imageURL(_ file: String) -> URL {
        AppGroup.imagesURL.appendingPathComponent(file)
    }

    static func saveThumbnail(_ image: UIImage) -> (file: String, aspect: Double)? {
        let resized = image.resized(maxDimension: 900)
        guard let data = resized.jpegData(compressionQuality: 0.82) else { return nil }
        let name = UUID().uuidString + ".jpg"
        do {
            try data.write(to: imageURL(name), options: .atomic)
        } catch {
            return nil
        }
        let aspect = Double(resized.size.width / max(resized.size.height, 1))
        return (file: name, aspect: aspect)
    }

    static func deleteImage(_ file: String) {
        try? FileManager.default.removeItem(at: imageURL(file))
    }
}

extension UIImage {
    func resized(maxDimension: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxDimension, longest > 0 else { return self }
        let factor = maxDimension / longest
        let newSize = CGSize(width: (size.width * factor).rounded(), height: (size.height * factor).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: newSize, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}
