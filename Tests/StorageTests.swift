import Foundation

@main
struct StorageTests {
    static func require(_ value: @autoclosure () -> Bool, _ message: String) {
        if !value() { fatalError(message) }
    }

    static func main() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("mytorrent-storage-tests-" + UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let storage = StorageManager(documentsRoot: root.appendingPathComponent("Documents"),
                                     supportRoot: root.appendingPathComponent("Support"))
        let source = storage.newPayloadDirectory(in: storage.defaultIncompleteDirectory)
        let downloads = storage.defaultDownloadsDirectory
        try fm.createDirectory(at: source, withIntermediateDirectories: true)
        let a = PayloadFile(components: ["nested", "a.txt"], length: 3)
        let b = PayloadFile(components: ["b.txt"], length: 4)
        try fm.createDirectory(at: source.appendingPathComponent("nested"), withIntermediateDirectories: true)
        try Data("abc".utf8).write(to: source.appendingPathComponent("nested/a.txt"))
        try Data("defg".utf8).write(to: source.appendingPathComponent("b.txt"))
        let sourceReceipt = try storage.claimPayload(at: source, files: [a, b])

        // Existing matching-name directory must never be considered a success.
        let collision = downloads.appendingPathComponent(source.lastPathComponent)
        try fm.createDirectory(at: collision, withIntermediateDirectories: false)
        try Data("keep".utf8).write(to: collision.appendingPathComponent("unrelated.txt"))
        let export1 = try storage.exportPayload(from: source, to: downloads, files: [a])!
        let dir1 = downloads.appendingPathComponent(export1.directoryName)
        require(dir1 != collision, "collision must get a unique directory")
        require(fm.fileExists(atPath: dir1.appendingPathComponent("nested/a.txt").path), "selected file missing")
        require(!fm.fileExists(atPath: dir1.appendingPathComponent("b.txt").path), "unselected file copied")
        require(fm.fileExists(atPath: collision.appendingPathComponent("unrelated.txt").path), "unrelated destination changed")
        print("PASS export collision and selection")

        // A changed selection publishes a new immutable snapshot.
        let export2 = try storage.exportPayload(from: source, to: downloads, files: [a, b])!
        let dir2 = downloads.appendingPathComponent(export2.directoryName)
        require(dir2 != dir1 && dir2 != collision, "selection overwrote prior snapshot")
        require(fm.fileExists(atPath: dir2.appendingPathComponent("b.txt").path), "expanded selection missing")
        require(!fm.fileExists(atPath: dir1.appendingPathComponent("b.txt").path), "prior snapshot mutated")
        print("PASS changed selection publishes new copy")

        // A failed selected-file check must not publish anything, and retry works.
        let missing = PayloadFile(components: ["missing.txt"], length: 1)
        let before = try fm.contentsOfDirectory(atPath: downloads.path)
        do {
            _ = try storage.exportPayload(from: source, to: downloads, files: [missing])
            fatalError("missing selected file was reported exported")
        } catch {}
        let after = try fm.contentsOfDirectory(atPath: downloads.path)
        require(Set(before) == Set(after), "failed export left files in destination")
        try Data("x".utf8).write(to: source.appendingPathComponent("missing.txt"))
        let retry = try storage.exportPayload(from: source, to: downloads, files: [missing])!
        require(fm.fileExists(atPath: downloads.appendingPathComponent(retry.directoryName).appendingPathComponent("missing.txt").path), "retry failed")
        print("PASS failed export leaves no copy; retry succeeds")

        // Owner receipt is required; unrelated directory and arbitrary new file survive.
        do {
            try storage.removePayload(at: collision, receipt: export1)
            fatalError("unowned folder was deleted")
        } catch {}
        try Data("personal".utf8).write(to: dir1.appendingPathComponent("personal.txt"))
        try storage.removePayload(at: dir1, receipt: export1)
        require(fm.fileExists(atPath: dir1.appendingPathComponent("personal.txt").path), "unrelated user file deleted")
        require(!fm.fileExists(atPath: dir1.appendingPathComponent("nested/a.txt").path), "owned file not deleted")
        require(fm.fileExists(atPath: collision.appendingPathComponent("unrelated.txt").path), "collision folder changed")
        print("PASS deletion bound to ownership and known files")

        // Refuse symlinks and traversal before the first file deletion.
        let outside = root.appendingPathComponent("outside.txt")
        try Data("private".utf8).write(to: outside)
        let link = source.appendingPathComponent("link.txt")
        try fm.createSymbolicLink(at: link, withDestinationURL: outside)
        do {
            _ = try storage.exportPayload(from: source, to: downloads, files: [PayloadFile(components: ["link.txt"], length: 7)])
            fatalError("symlink was exported")
        } catch {}
        do {
            _ = try storage.exportPayload(from: source, to: downloads, files: [PayloadFile(components: ["..", "outside.txt"], length: 7)])
            fatalError("path traversal was exported")
        } catch {}
        let readback = try Data(contentsOf: outside)
        require(readback == Data("private".utf8), "outside file modified")
        try storage.removePayload(at: source, receipt: sourceReceipt)
        require(fm.fileExists(atPath: source.appendingPathComponent("missing.txt").path), "unowned source file deleted")
        require(fm.fileExists(atPath: link.path), "unowned symlink deleted")
        require(fm.fileExists(atPath: outside.path), "outside file deleted")
        print("PASS symlink/traversal rejection and source receipt")
        print("5 storage regression groups passed")
    }
}
