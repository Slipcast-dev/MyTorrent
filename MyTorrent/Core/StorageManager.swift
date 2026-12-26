import Foundation

/// Удерживает доступ к внешней папке на время операции либо жизни сессии Rust.
final class FolderAccess: Sendable {
    let url: URL
    private let scoped: Bool

    init(url: URL, scoped: Bool = false) {
        self.url = url
        self.scoped = scoped
    }

    deinit {
        if scoped { url.stopAccessingSecurityScopedResource() }
    }
}

struct StorageManager: Sendable {
    static let metadataLimit = 8 * 1024 * 1024
    static let shared = StorageManager()
    private var fm: FileManager { .default }

    private init() {
        ensureDefaultDirectories()
    }

    var documentsDirectory: URL {
        URL.documentsDirectory
    }

    var defaultDownloadsDirectory: URL {
        documentsDirectory.appendingPathComponent("Downloads", isDirectory: true)
    }

    var defaultIncompleteDirectory: URL {
        documentsDirectory.appendingPathComponent("Incomplete", isDirectory: true)
    }

    var persistenceDirectory: URL {
        URL.applicationSupportDirectory.appendingPathComponent("MyTorrent/SessionState", isDirectory: true)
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

    func resolveDirectory(bookmark: Data?, fallback: URL) throws -> FolderAccess {
        guard let bookmark else { return FolderAccess(url: fallback) }
        var stale = false
        let url = try URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
        guard !stale else { throw CocoaError(.fileReadNoPermission) }
        let scoped = url.startAccessingSecurityScopedResource()
        guard scoped || url.standardizedFileURL.path.hasPrefix(documentsDirectory.standardizedFileURL.path + "/") else {
            throw CocoaError(.fileReadNoPermission)
        }
        return FolderAccess(url: url, scoped: scoped)
    }

    func createImportCopy(from url: URL) throws -> URL {
        guard url.isFileURL, url.pathExtension.lowercased() == "torrent" else {
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let temporary = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".torrent")
        var coordinationError: NSError?
        var result: Result<Void, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { path in
            result = Result {
                let values = try path.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
                guard values.isRegularFile == true, let size = values.fileSize else {
                    throw CocoaError(.fileReadUnsupportedScheme)
                }
                guard size <= Self.metadataLimit else { throw CocoaError(.fileReadTooLarge) }
                let file = try FileHandle(forReadingFrom: path)
                defer { try? file.close() }
                let data = try file.read(upToCount: Self.metadataLimit + 1) ?? Data()
                guard data.count <= Self.metadataLimit else { throw CocoaError(.fileReadTooLarge) }
                try data.write(to: temporary, options: .atomic)
            }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw CocoaError(.fileReadUnknown) }
        try result.get()
        return temporary
    }

    func newPayloadDirectory(in root: URL) -> URL {
        root.appendingPathComponent("MyTorrent-" + UUID().uuidString, isDirectory: true)
    }

    func isManagedPayload(_ directory: URL) -> Bool {
        let name = directory.lastPathComponent
        return name.hasPrefix("MyTorrent-") && UUID(uuidString: String(name.dropFirst("MyTorrent-".count))) != nil
    }

    /// Публикуем готовую копию атомарным переименованием в каталоге назначения.
    /// Рабочий каталог остаётся доступным ядру для восстановления и раздачи.
    func exportPayload(from input: URL, to output: URL) throws {
        guard isManagedPayload(input) else { throw CocoaError(.fileWriteInvalidFileName) }
        let source = input.standardizedFileURL.resolvingSymlinksInPath()
        let destination = output.standardizedFileURL.resolvingSymlinksInPath()
        guard source.deletingLastPathComponent() != destination else { return }
        guard destination != source, !destination.path.hasPrefix(source.path + "/") else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let target = destination.appendingPathComponent(source.lastPathComponent, isDirectory: true)
        try fm.createDirectory(at: destination, withIntermediateDirectories: true)
        if fm.fileExists(atPath: target.path) { return }
        let staging = destination.appendingPathComponent(".mytorrent-" + UUID().uuidString, isDirectory: true)
        defer { try? fm.removeItem(at: staging) }
        try fm.copyItem(at: source, to: staging)
        try fm.moveItem(at: staging, to: target)
    }

    func removePayload(at directory: URL) throws {
        guard isManagedPayload(directory) else { throw CocoaError(.fileWriteInvalidFileName) }
        guard fm.fileExists(atPath: directory.path) else { return }
        try fm.removeItem(at: directory)
    }

    func formattedFreeSpace(at directory: URL) -> String {
        do {
            let values = try directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            if let bytes = values.volumeAvailableCapacityForImportantUsage {
                return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
            }
        } catch {}
        return "—"
    }
}
