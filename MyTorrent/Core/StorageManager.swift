import Foundation

final class StorageManager {
    static let shared = StorageManager()
    private let fm = FileManager.default

    private init() {
        ensureDefaultDirectories()
    }

    var documentsDirectory: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask).first!
    }

    var defaultDownloadsDirectory: URL {
        documentsDirectory.appendingPathComponent("Downloads", isDirectory: true)
    }

    var defaultIncompleteDirectory: URL {
        documentsDirectory.appendingPathComponent("Incomplete", isDirectory: true)
    }

    var persistenceDirectory: URL {
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("MyTorrent/SessionState", isDirectory: true)
    }

    func ensureDefaultDirectories() {
        for dir in [defaultDownloadsDirectory, defaultIncompleteDirectory, persistenceDirectory] {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }

    func createBookmark(for url: URL) -> Data? {
        let didStart = url.startAccessingSecurityScopedResource()
        defer { if didStart { url.stopAccessingSecurityScopedResource() } }
        return try? url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    func resolveDirectory(bookmark: Data?, fallback: URL) -> URL {
        guard let bookmark else { return fallback }
        var isStale = false
        if let url = try? URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &isStale) {
            _ = url.startAccessingSecurityScopedResource()
            return url
        }
        return fallback
    }

    func moveCompletedPayload(from sourceFolder: URL, torrentName: String, to destinationFolder: URL) {
        guard sourceFolder.standardizedFileURL != destinationFolder.standardizedFileURL else { return }
        let candidate = sourceFolder.appendingPathComponent(torrentName)
        guard fm.fileExists(atPath: candidate.path) else { return }

        try? fm.createDirectory(at: destinationFolder, withIntermediateDirectories: true)
        var target = destinationFolder.appendingPathComponent(torrentName)
        if fm.fileExists(atPath: target.path) {
            let suffix = Int(Date().timeIntervalSince1970)
            target = destinationFolder.appendingPathComponent("\(torrentName)_\(suffix)")
        }
        try? fm.moveItem(at: candidate, to: target)
    }

    func formattedFreeSpace() -> String {
        do {
            let values = try documentsDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            if let bytes = values.volumeAvailableCapacityForImportantUsage {
                return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
            }
        } catch {}
        return "—"
    }
}
