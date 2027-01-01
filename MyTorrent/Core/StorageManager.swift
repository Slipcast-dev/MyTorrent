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

struct PayloadFile: Codable, Equatable, Sendable {
    let components: [String]
    let length: UInt64
}

struct PayloadReceipt: Codable, Sendable {
    let directoryName: String
    let markerName: String
    let token: String
    let files: [PayloadFile]
}

struct ExportRecord: Codable, Sendable {
    let bookmark: Data
    /// nil when the working directory is already inside Downloads.
    let receipt: PayloadReceipt?
}

struct StorageManager: Sendable {
    static let metadataLimit = 8 * 1024 * 1024
    static let shared = StorageManager()
    private var fm: FileManager { .default }

    private let documentsRoot: URL
    private let supportRoot: URL

    init(documentsRoot: URL = .documentsDirectory, supportRoot: URL = .applicationSupportDirectory) {
        self.documentsRoot = documentsRoot
        self.supportRoot = supportRoot
        ensureDefaultDirectories()
    }

    var documentsDirectory: URL { documentsRoot }

    var defaultDownloadsDirectory: URL {
        documentsDirectory.appendingPathComponent("Downloads", isDirectory: true)
    }

    var defaultIncompleteDirectory: URL {
        documentsDirectory.appendingPathComponent("Incomplete", isDirectory: true)
    }

    var persistenceDirectory: URL {
        supportRoot.appendingPathComponent("MyTorrent/SessionState", isDirectory: true)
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
        if let coordinationError {
            try? fm.removeItem(at: temporary)
            throw coordinationError
        }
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

    private func checkedDirectory(_ url: URL) throws -> URL {
        guard url.isFileURL else { throw CocoaError(.fileWriteInvalidFileName) }
        let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard values.isDirectory == true, values.isSymbolicLink != true else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        return url.standardizedFileURL.resolvingSymlinksInPath()
    }

    private func validComponent(_ name: String) -> Bool {
        !name.isEmpty && name != "." && name != ".." &&
        !name.contains("/") && !name.contains("\\") && !name.contains("\0")
    }

    /// Only explicitly listed, contained regular files are accessed. A symlink
    /// at any level is rejected, including when a Files provider changes a path.
    private func checkedFile(in root: URL, components: [String], allowMissing: Bool = false) throws -> URL? {
        guard !components.isEmpty, components.allSatisfy(validComponent) else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        var current = root
        for (index, component) in components.enumerated() {
            current.appendPathComponent(component, isDirectory: index + 1 < components.count)
            let values: URLResourceValues
            do {
                values = try current.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey])
            } catch let error as CocoaError where allowMissing && (error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile) {
                return nil
            }
            guard values.isSymbolicLink != true,
                  index + 1 == components.count ? values.isRegularFile == true : values.isDirectory == true else {
                throw CocoaError(.fileWriteInvalidFileName)
            }
        }
        return current
    }

    /// A receipt is made only for a newly created task or newly exported copy.
    /// Directory names are not proof of ownership.
    func claimPayload(at directory: URL, files: [PayloadFile]) throws -> PayloadReceipt {
        guard isManagedPayload(directory), !files.isEmpty,
              files.allSatisfy({ !$0.components.isEmpty && $0.components.allSatisfy(validComponent) }) else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let root = try checkedDirectory(directory)
        let markerName = ".mytorrent-owner-" + UUID().uuidString
        let token = UUID().uuidString + UUID().uuidString
        let marker = root.appendingPathComponent(markerName)
        try Data(token.utf8).write(to: marker, options: .withoutOverwriting)
        return PayloadReceipt(directoryName: directory.lastPathComponent, markerName: markerName,
                              token: token, files: files)
    }

    func verifyOwnership(at directory: URL, receipt: PayloadReceipt) throws -> URL {
        guard isManagedPayload(directory), directory.lastPathComponent == receipt.directoryName,
              receipt.markerName.hasPrefix(".mytorrent-owner-"),
              validComponent(receipt.markerName) else { throw CocoaError(.fileWriteInvalidFileName) }
        let root = try checkedDirectory(directory)
        guard let marker = try checkedFile(in: root, components: [receipt.markerName]) else {
            throw CocoaError(.fileReadNoSuchFile)
        }
        let handle = try FileHandle(forReadingFrom: marker)
        defer { try? handle.close() }
        let expected = Data(receipt.token.utf8)
        guard try handle.read(upToCount: expected.count + 1) == expected else {
            throw CocoaError(.fileWriteNoPermission)
        }
        return root
    }

    /// Publish only completed, selected files. Never reuse an existing target;
    /// a collision creates a fresh directory. Keep previous exports unchanged.
    func exportPayload(from input: URL, to output: URL, files: [PayloadFile]) throws -> PayloadReceipt? {
        guard isManagedPayload(input), !files.isEmpty else { throw CocoaError(.fileWriteInvalidFileName) }
        let source = try checkedDirectory(input)
        try fm.createDirectory(at: output, withIntermediateDirectories: true)
        let destination = try checkedDirectory(output)
        guard destination != source, !destination.path.hasPrefix(source.path + "/") else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        var total: UInt64 = 0
        var verified: [(PayloadFile, URL)] = []
        var names = Set<[String]>()
        for file in files {
            guard names.insert(file.components).inserted,
                  let url = try checkedFile(in: source, components: file.components),
                  let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  size >= 0, UInt64(size) == file.length else {
                throw CocoaError(.fileReadCorruptFile)
            }
            let (sum, overflow) = total.addingReportingOverflow(file.length)
            guard !overflow else { throw CocoaError(.fileWriteOutOfSpace) }
            total = sum
            verified.append((file, url))
        }
        if source.deletingLastPathComponent() == destination { return nil }
        if let capacity = try? destination.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage,
           capacity >= 0, total > UInt64(capacity) { throw CocoaError(.fileWriteOutOfSpace) }
        var target = destination.appendingPathComponent(source.lastPathComponent, isDirectory: true)
        if fm.fileExists(atPath: target.path) || (try? target.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true {
            target = newPayloadDirectory(in: destination)
        }
        let staging = destination.appendingPathComponent(".mytorrent-stage-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: staging) }
        for (file, url) in verified {
            var copy = staging
            for component in file.components { copy.appendPathComponent(component) }
            try fm.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.copyItem(at: url, to: copy)
            guard let size = try copy.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  size >= 0, UInt64(size) == file.length else { throw CocoaError(.fileReadCorruptFile) }
        }
        // Marker is created in this private staging directory before the atomic rename.
        let markerName = ".mytorrent-owner-" + UUID().uuidString
        let token = UUID().uuidString + UUID().uuidString
        try Data(token.utf8).write(to: staging.appendingPathComponent(markerName), options: .withoutOverwriting)
        try fm.moveItem(at: staging, to: target)
        return PayloadReceipt(directoryName: target.lastPathComponent, markerName: markerName,
                              token: token, files: files)
    }

    /// Delete only files from the receipt and empty parent directories.
    /// Unexpected/sibling files, unowned old exports and symlinks survive.
    func removePayload(at directory: URL, receipt: PayloadReceipt) throws {
        let root = try verifyOwnership(at: directory, receipt: receipt)
        var files: [URL] = []
        var parents = Set<URL>()
        // Preflight every path before deleting a single file.
        for file in receipt.files {
            if let url = try checkedFile(in: root, components: file.components, allowMissing: true) {
                files.append(url)
                var parent = url.deletingLastPathComponent()
                while parent != root { parents.insert(parent); parent.deleteLastPathComponent() }
            }
        }
        for url in files { try fm.removeItem(at: url) }
        for parent in parents.sorted(by: { $0.pathComponents.count > $1.pathComponents.count }) {
            if try fm.contentsOfDirectory(atPath: parent.path).isEmpty { try fm.removeItem(at: parent) }
        }
        try fm.removeItem(at: root.appendingPathComponent(receipt.markerName))
        if try fm.contentsOfDirectory(atPath: root.path).isEmpty { try fm.removeItem(at: root) }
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
