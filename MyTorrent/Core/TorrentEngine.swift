import Foundation
import UIKit
import Combine
import MyTorrentCore

// MARK: - FFI JSON DTOs

private struct FfiEnvelope<T: Decodable>: Decodable {
    let ok: Bool
    let data: T?
    let error: String?
}

private struct RawTorrentList: Decodable {
    let torrents: [RawTorrentDetails]
}

private struct RawAddTorrentResponse: Decodable {
    let id: Int?
    let details: RawTorrentDetails?
}

private struct RawTorrentDetails: Decodable {
    let id: Int?
    let info_hash: String
    let name: String?
    let output_folder: String?
    let files: [RawFile]?
    let stats: RawStats?
}

private struct RawFile: Decodable {
    let name: String
    let components: [String]
    let length: UInt64
    let included: Bool
    let attributes: Attributes?

    struct Attributes: Decodable {
        let padding: Bool
        let symlink: Bool
    }

    var payloadFile: PayloadFile? {
        guard attributes?.padding != true, attributes?.symlink != true else { return nil }
        return PayloadFile(components: components, length: length)
    }
}

private struct RawStats: Decodable {
    let state: String?
    let initializing_paused: Bool?
    let progress_bytes: UInt64?
    let total_bytes: UInt64?
    let finished: Bool?
    let error: String?
    let file_progress: [UInt64]?
    let live: RawLive?
}

private struct RawLive: Decodable {
    let download_speed: RawSpeed?
    let upload_speed: RawSpeed?
    let time_remaining: RawDuration?
    let snapshot: RawSnapshot?
}

private struct RawSpeed: Decodable {
    let mbps: Double?
}

private struct RawDuration: Decodable {
    let human_readable: String?
}

private struct RawSnapshot: Decodable {
    let peer_stats: RawPeerStats?
}

private struct RawPeerStats: Decodable {
    let live: Int?
    let seen: Int?
}

// MARK: - Torrent Engine

@MainActor
final class TorrentEngine: ObservableObject {
    @Published private(set) var torrents: [TorrentItem] = []
    @Published private(set) var isInitialized: Bool = false
    @Published private(set) var isNetworkBlocked: Bool = true
    @Published private(set) var inspectedFiles: [TorrentFileItem] = []
    @Published private(set) var isUpdatingFiles = false
    @Published var lastError: String?
    @Published var freeSpaceText: String = "—"
    @Published private(set) var pendingImportCount = 0
    @Published private(set) var exportingHashes = Set<String>()
    @Published private(set) var exportFailedHashes = Set<String>()

    private let settings: AppSettings
    private let networkMonitor: NetworkMonitor
    private let storage = StorageManager.shared
    private let workerQueue = DispatchQueue(label: "com.mytorrent.engine.worker", qos: .userInitiated)

    private let importQueue = DispatchQueue(label: "com.mytorrent.engine.import", qos: .utility)
    private let exportQueue = DispatchQueue(label: "com.mytorrent.engine.export", qos: .utility)
    private struct ImportRequest {
        let url: URL?
        let magnet: String?
        let fileAccess: FolderAccess?
    }
    private var queuedImports: [ImportRequest] = []
    private var importing = false
    private var sourceReceipts: [String: PayloadReceipt] = [:]
    private var exportRecords: [String: ExportRecord] = [:]
    private var sourceBookmarks: [String: Data] = [:]
    private var sourceScopes: [String: FolderAccess] = [:]
    private var legacyScope: FolderAccess?
    private var importsToKeepPaused = Set<String>()
    private var generation: UInt64 = 0
    private var currentInterface: String?
    private var uploadIsDisabled = false
    private var polling = false
    private var inspectedId: Int?
    private var attemptedExports = Set<String>()
    private var requestedRetries = Set<String>()
    private var pendingNetworkChanges = Set<Int>()
    private var exports: [String: Data] = [:]
    private var pollTimer: Timer?
    private var cancellables = Set<AnyCancellable>()

    // Track user-paused vs queue-paused vs completed notifications
    private var manuallyPausedHashes: Set<String> = []
    private var completedHashes: Set<String> = []
    private var notifiedErrorHashes: Set<String> = []

    private let pausedDefaultsKey = "mt.manuallyPausedHashes"
    private let completedDefaultsKey = "mt.completedHashes"

    init(settings: AppSettings, networkMonitor: NetworkMonitor) {
        self.settings = settings
        self.networkMonitor = networkMonitor

        if let savedPaused = UserDefaults.standard.array(forKey: pausedDefaultsKey) as? [String] {
            self.manuallyPausedHashes = Set(savedPaused)
        }
        if let savedCompleted = UserDefaults.standard.array(forKey: completedDefaultsKey) as? [String] {
            self.completedHashes = Set(savedCompleted)
        }

        exports = UserDefaults.standard.dictionary(forKey: "mt.exports") as? [String: Data] ?? [:]
        if let data = UserDefaults.standard.data(forKey: "mt.sourceReceipts") {
            sourceReceipts = (try? JSONDecoder().decode([String: PayloadReceipt].self, from: data)) ?? [:]
        }
        if let data = UserDefaults.standard.data(forKey: "mt.exportRecords") {
            exportRecords = (try? JSONDecoder().decode([String: ExportRecord].self, from: data)) ?? [:]
        }
        sourceBookmarks = UserDefaults.standard.dictionary(forKey: "mt.sourceBookmarks") as? [String: Data] ?? [:]
        for (hash, bookmark) in sourceBookmarks {
            sourceScopes[hash] = try? storage.resolveDirectory(bookmark: bookmark, fallback: storage.defaultIncompleteDirectory)
        }
        if let bookmark = settings.incompleteFolderBookmark {
            legacyScope = try? storage.resolveDirectory(bookmark: bookmark, fallback: storage.defaultIncompleteDirectory)
        }
        bindSettingsAndNetwork()
        startPolling()
    }

    deinit {
        pollTimer?.invalidate()
    }

    var totalDownloadSpeedMBps: Double {
        torrents.reduce(0) { $0 + ($1.status == .downloading ? $1.downloadSpeedMBps : 0) }
    }

    var totalUploadSpeedMBps: Double {
        torrents.reduce(0) { $0 + $1.uploadSpeedMBps }
    }

    var activeDownloadCount: Int {
        torrents.filter { $0.status == .downloading }.count
    }

    // MARK: - Lifecycle

    private func initializeCore(interface: String?) {
        generation += 1
        let generation = generation
        currentInterface = interface
        uploadIsDisabled = settings.uploadLimitKBps < 0
        isNetworkBlocked = interface == nil
        isInitialized = false
        pendingNetworkChanges.removeAll()
        mt_invalidate(generation)

        let incompleteDir = storage.defaultIncompleteDirectory
        let persistDir = storage.persistenceDirectory
        let downBps = limitKBpsToBps(settings.downloadLimitKBps)
        let upBps = limitKBpsToBps(settings.uploadLimitKBps)
        let uploadDisabled = settings.uploadLimitKBps < 0

        workerQueue.async { [weak self] in
            let rawPtr = incompleteDir.path.withCString { defPtr in
                persistDir.path.withCString { perPtr in
                    (interface ?? "").withCString { interfacePtr in
                        mt_init(defPtr, perPtr, interfacePtr, generation, downBps, upBps, uploadDisabled)
                    }
                }
            }
            let env: FfiEnvelope<Bool>? = Self.decodeAndFree(rawPtr)
            Task { @MainActor [weak self] in
                guard let self, self.generation == generation else { return }
                self.isInitialized = env?.ok == true
                if self.isInitialized {
                    self.refreshFreeSpace()
                    self.applyRateLimits(downKBps: self.settings.downloadLimitKBps, upKBps: self.settings.uploadLimitKBps)
                    self.pollOnce()
                    self.drainImports()
                } else {
                    self.lastError = env?.error ?? "Engine init failed"
                }
            }
        }
    }

    private func bindSettingsAndNetwork() {
        settings.$downloadLimitKBps
            .combineLatest(settings.$uploadLimitKBps)
            .dropFirst()
            .sink { [weak self] downKB, upKB in
                guard let self else { return }
                if self.uploadIsDisabled != (upKB < 0) {
                    // @Published доставляет новое значение до записи свойства.
                    Task { @MainActor [weak self] in
                        guard let self, self.uploadIsDisabled != (self.settings.uploadLimitKBps < 0) else { return }
                        self.initializeCore(interface: self.currentInterface)
                    }
                } else {
                    self.applyRateLimits(downKBps: downKB, upKBps: upKB)
                }
            }
            .store(in: &cancellables)

        settings.$maxConcurrentDownloads
            .dropFirst()
            .sink { [weak self] _ in
                self?.pollOnce()
            }
            .store(in: &cancellables)

        settings.$keepScreenAwake
            .sink { [weak self] _ in
                self?.updateIdleTimer()
            }
            .store(in: &cancellables)

        settings.$notificationsEnabled
            .sink { enabled in
                if enabled {
                    NotificationManager.shared.requestPermissionIfNeeded()
                }
            }
            .store(in: &cancellables)

        networkMonitor.$interfaces
            .combineLatest(settings.$networkMode)
            .map { interfaces, mode in interfaces.allowed(for: mode) }
            .removeDuplicates()
            .sink { [weak self] interface in self?.initializeCore(interface: interface) }
            .store(in: &cancellables)

        settings.$downloadFolderBookmark.dropFirst().sink { [weak self] _ in
            self?.attemptedExports.removeAll()
            self?.exportFailedHashes.removeAll()
        }
        .store(in: &cancellables)
    }

    private func startPolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pollOnce()
            }
        }
    }

    // MARK: - Public Actions

    func addMagnet(_ magnet: String) {
        let trimmed = magnet.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("magnet:?"), trimmed.utf8.count <= 16 * 1024 else {
            lastError = "Invalid magnet link"
            return
        }
        enqueueImport(ImportRequest(url: nil, magnet: "magnet:" + trimmed.dropFirst("magnet:".count), fileAccess: nil))
    }

    func addTorrentFile(at url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        enqueueImport(ImportRequest(url: url, magnet: nil, fileAccess: FolderAccess(url: url, scoped: scoped)))
    }

    private func enqueueImport(_ request: ImportRequest) {
        guard queuedImports.count + (importing ? 1 : 0) < 16 else {
            lastError = settings.language == .ru ? "Очередь добавления заполнена" : "Import queue is full"
            return
        }
        queuedImports.append(request)
        updateImportCount()
        drainImports()
    }

    func cancelWaitingImports() {
        queuedImports.removeAll()
        updateImportCount()
    }

    private func updateImportCount() {
        pendingImportCount = queuedImports.count + (importing ? 1 : 0)
    }

    private func drainImports() {
        guard isInitialized, !importing,
              let index = queuedImports.firstIndex(where: { $0.magnet == nil || !isNetworkBlocked }) else { return }
        let request = queuedImports.remove(at: index)
        importing = true
        updateImportCount()
        importTorrent(at: request.url, magnet: request.magnet, fileAccess: request.fileAccess)
    }

    private func finishImport() {
        importing = false
        updateImportCount()
        drainImports()
    }

    private func importTorrent(at url: URL?, magnet: String?, fileAccess: FolderAccess?) {
        let bookmark = settings.incompleteFolderBookmark
        let directory: FolderAccess
        do {
            directory = try storage.resolveDirectory(bookmark: bookmark, fallback: storage.defaultIncompleteDirectory)
        } catch {
            lastError = error.localizedDescription
            finishImport()
            return
        }
        let manualPause = !settings.autoStartAfterAdd
        let output = storage.newPayloadDirectory(in: directory.url)
        importsToKeepPaused.insert(output.path)
        let sourceGeneration = generation
        importQueue.async { [weak self, storage] in
            defer { withExtendedLifetime(fileAccess) {} }
            let result: FfiEnvelope<RawAddTorrentResponse>
            do {
                try FileManager.default.createDirectory(at: directory.url, withIntermediateDirectories: true)
                let pointer: UnsafeMutablePointer<CChar>?
                if let url {
                    let temporary = try storage.createImportCopy(from: url)
                    defer { try? FileManager.default.removeItem(at: temporary) }
                    pointer = temporary.path.withCString { path in
                        output.path.withCString { mt_add_torrent_file(path, $0, sourceGeneration) }
                    }
                } else if let magnet {
                    pointer = magnet.withCString { link in
                        output.path.withCString { mt_add_magnet(link, $0, sourceGeneration) }
                    }
                } else {
                    pointer = nil
                }
                result = Self.decodeAndFree(pointer) ?? FfiEnvelope(ok: false, data: nil, error: "Invalid import response")
            } catch {
                result = FfiEnvelope(ok: false, data: nil, error: error.localizedDescription)
            }

            let receipt: PayloadReceipt?
            if result.ok, let files = result.data?.details?.files {
                receipt = try? storage.claimPayload(at: output, files: files.compactMap(\.payloadFile))
            } else {
                receipt = nil
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                defer { self.finishImport() }
                self.importsToKeepPaused.remove(output.path)
                if result.ok {
                    if let hash = result.data?.details?.info_hash {
                        if let bookmark, self.sourceBookmarks[hash] == nil {
                            self.sourceBookmarks[hash] = bookmark
                            self.sourceScopes[hash] = directory
                        }
                        if let receipt { self.sourceReceipts[hash] = receipt }
                        if manualPause { self.manuallyPausedHashes.insert(hash) }
                        self.persistManualFlags()
                    }
                } else {
                    self.lastError = result.error
                }
                self.pollOnce()
            }
        }
    }

    func togglePause(_ item: TorrentItem) {
        guard item.status != .completed else { return }
        if item.status == .downloading || item.status == .queued {
            manuallyPausedHashes.insert(item.infoHash)
        } else {
            manuallyPausedHashes.remove(item.infoHash)
            if item.status == .error { requestedRetries.insert(item.infoHash) }
        }
        persistManualFlags()
        pollOnce()
    }

    func pauseOrResumeAll() {
        let unfinished = torrents.filter { $0.status != .completed }
        let pause = unfinished.contains { $0.status == .downloading || $0.status == .queued }
        for torrent in unfinished {
            if pause {
                manuallyPausedHashes.insert(torrent.infoHash)
            } else {
                manuallyPausedHashes.remove(torrent.infoHash)
                if torrent.status == .error { requestedRetries.insert(torrent.infoHash) }
            }
        }
        persistManualFlags()
        pollOnce()
    }

    func canDeleteFiles(_ item: TorrentItem) -> Bool {
        sourceReceipts[item.infoHash] != nil && !exportingHashes.contains(item.infoHash)
    }

    func deleteTorrent(_ item: TorrentItem, deleteFiles: Bool) {
        guard isInitialized, !exportingHashes.contains(item.infoHash) else { return }
        let original = URL(fileURLWithPath: item.outputFolder, isDirectory: true)
        let sourceReceipt = sourceReceipts[item.infoHash]
        let exportRecord = exportRecords[item.infoHash]
        let exported: FolderAccess?
        do {
            if deleteFiles {
                guard let sourceReceipt else {
                    lastError = settings.language == .ru
                        ? "Для старых загрузок удалите запись, а файлы — вручную через «Файлы»."
                        : "For older downloads, remove the entry and delete files manually in Files."
                    return
                }
                _ = try storage.verifyOwnership(at: original, receipt: sourceReceipt)
                if let record = exportRecord, let receipt = record.receipt {
                    let access = try storage.resolveDirectory(bookmark: record.bookmark.isEmpty ? nil : record.bookmark,
                                                              fallback: storage.defaultDownloadsDirectory)
                    _ = try storage.verifyOwnership(at: access.url.appendingPathComponent(receipt.directoryName), receipt: receipt)
                    exported = access
                } else {
                    exported = nil
                }
            } else { exported = nil }
        } catch {
            lastError = error.localizedDescription
            return
        }
        performAction({ generation in mt_forget(item.id, generation) }) { [weak self] in
            guard let self else { return }
            self.manuallyPausedHashes.remove(item.infoHash)
            self.notifiedErrorHashes.remove(item.infoHash)
            self.requestedRetries.remove(item.infoHash)
            self.completedHashes.remove(item.infoHash)
            self.attemptedExports.remove(item.infoHash)
            self.exportFailedHashes.remove(item.infoHash)
            self.exports.removeValue(forKey: item.infoHash)
            self.exportRecords.removeValue(forKey: item.infoHash)
            self.sourceReceipts.removeValue(forKey: item.infoHash)
            self.sourceBookmarks.removeValue(forKey: item.infoHash)
            let sourceAccess = self.sourceScopes.removeValue(forKey: item.infoHash)
            self.persistManualFlags()
            guard deleteFiles, let sourceReceipt else { return }
            self.exportQueue.async { [weak self, storage] in
                do {
                    if let exported, let receipt = exportRecord?.receipt {
                        let copy = exported.url.appendingPathComponent(receipt.directoryName, isDirectory: true)
                        try storage.removePayload(at: copy, receipt: receipt)
                    }
                    try withExtendedLifetime(sourceAccess) { try storage.removePayload(at: original, receipt: sourceReceipt) }
                } catch {
                    let message = error.localizedDescription
                    Task { @MainActor [weak self] in self?.lastError = message }
                }
                Task { @MainActor [weak self] in self?.refreshFreeSpace() }
            }
        }
    }

    func inspectFiles(for id: Int?) {
        guard inspectedId != id else { return }
        inspectedId = id
        inspectedFiles = []
        pollOnce()
    }

    func setFileIncluded(torrent: TorrentItem, fileId: Int, included: Bool) {
        guard inspectedId == torrent.id, !isUpdatingFiles, !exportingHashes.contains(torrent.infoHash) else { return }
        var selected = Set(inspectedFiles.filter { $0.included }.map { $0.id })
        if included { selected.insert(fileId) } else { selected.remove(fileId) }
        guard !selected.isEmpty else { return }
        let indices = "[" + selected.sorted().map(String.init).joined(separator: ",") + "]"
        isUpdatingFiles = true
        performAction({ generation in indices.withCString { mt_set_only_files(torrent.id, $0, generation) } },
                      refreshFilesFor: torrent.id) { [weak self] in
            guard let self else { return }
            // A previous export is a user's file, never overwrite or remove it
            // just because the selected file set changes.
            self.completedHashes.remove(torrent.infoHash)
            self.attemptedExports.remove(torrent.infoHash)
            self.exportFailedHashes.remove(torrent.infoHash)
            self.persistManualFlags()
        }
    }

    func refreshFreeSpace() {
        let directory = try? storage.resolveDirectory(
            bookmark: settings.incompleteFolderBookmark, fallback: storage.defaultIncompleteDirectory
        )
        exportQueue.async { [weak self, storage] in
            let space = directory.map { storage.formattedFreeSpace(at: $0.url) } ?? "—"
            Task { @MainActor [weak self] in self?.freeSpaceText = space }
        }
    }

    // MARK: - Polling & Policy Enforcement

    func pollOnce() {
        guard isInitialized, !polling else { return }
        polling = true
        let generation = generation
        let inspectedId = inspectedId
        workerQueue.async { [weak self] in
            let env: FfiEnvelope<RawTorrentList>? = Self.decodeAndFree(mt_list_torrents())
            let details: FfiEnvelope<RawTorrentDetails>? = inspectedId.flatMap {
                Self.decodeAndFree(mt_torrent_details($0))
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.polling = false
                guard self.generation == generation else {
                    self.pollOnce()
                    return
                }
                if let list = env?.data?.torrents {
                    self.processSnapshot(list)
                }
                if self.inspectedId == inspectedId, !self.isUpdatingFiles {
                    let files = details?.data.map(Self.mapFiles) ?? []
                    if self.inspectedFiles != files { self.inspectedFiles = files }
                }
            }
        }
    }

    private func processSnapshot(_ rawList: [RawTorrentDetails]) {
        var mapped: [TorrentItem] = []
        var activeIds: [Int] = []
        var eligibleToStartIds: [Int] = []
        var pauseIds: [Int] = []
        var retriesById: [Int: String] = [:]
        var legacyPaths: [Int: String] = [:]
        var occupiedLegacyPaths = Set<String>()
        var seedIds: [Int] = []

        for raw in rawList.sorted(by: { ($0.id ?? 0) < ($1.id ?? 0) }) {
            guard let id = raw.id else { continue }
            let stats = raw.stats
            let finished = stats?.finished ?? false
            let errMsg = stats?.error
            let stateStr = stats?.state ?? "paused"
            let name = raw.name ?? raw.info_hash
            let hash = raw.info_hash
            if let path = raw.output_folder, !path.isEmpty {
                let url = URL(fileURLWithPath: path, isDirectory: true)
                if !storage.isManagedPayload(url) {
                    legacyPaths[id] = url.standardizedFileURL.path
                }
            }
            let legacyPath = legacyPaths[id]
            let legacyBusy = legacyPath.map(occupiedLegacyPaths.contains) ?? false
            let pausedByUser = manuallyPausedHashes.contains(hash) || importsToKeepPaused.contains(raw.output_folder ?? "")

            let running = stateStr == "live" || (stateStr == "initializing" && stats?.initializing_paused != true)
            let status: TorrentStatus
            if let errMsg, !errMsg.isEmpty {
                status = .error
                if requestedRetries.contains(hash), !pausedByUser, settings.downloadLimitKBps >= 0 {
                    eligibleToStartIds.append(id)
                    retriesById[id] = hash
                }
                if !notifiedErrorHashes.contains(hash) {
                    notifiedErrorHashes.insert(hash)
                    if settings.notificationsEnabled {
                        NotificationManager.shared.notifyError(torrentName: name, error: errMsg, lang: settings.language)
                    }
                }
            } else if finished {
                status = .completed
                if running {
                    if isNetworkBlocked || settings.stopSeedingOnComplete || pausedByUser || legacyBusy {
                        pauseIds.append(id)
                    } else if let legacyPath {
                        occupiedLegacyPaths.insert(legacyPath)
                    }
                } else if stateStr == "paused" && !isNetworkBlocked && !settings.stopSeedingOnComplete && !pausedByUser {
                    seedIds.append(id)
                }
                handleNewlyCompleted(id: id, hash: hash, name: name, outputFolder: raw.output_folder)
            } else if running {
                if isNetworkBlocked || settings.downloadLimitKBps < 0 || pausedByUser || legacyBusy {
                    pauseIds.append(id)
                    status = .paused
                } else {
                    status = .downloading
                    activeIds.append(id)
                    if let legacyPath { occupiedLegacyPaths.insert(legacyPath) }
                }
            } else {
                if pausedByUser || isNetworkBlocked || settings.downloadLimitKBps < 0 {
                    status = .paused
                } else {
                    status = .queued
                    if stateStr == "paused" { eligibleToStartIds.append(id) }
                }
            }

            let downMB = stats?.live?.download_speed?.mbps ?? 0
            let upMB = stats?.live?.upload_speed?.mbps ?? 0
            let livePeers = stats?.live?.snapshot?.peer_stats?.live ?? 0
            let seenPeers = stats?.live?.snapshot?.peer_stats?.seen ?? 0
            let eta = stats?.live?.time_remaining?.human_readable ?? "—"

            mapped.append(TorrentItem(
                id: id,
                infoHash: hash,
                name: name,
                status: status,
                progressBytes: stats?.progress_bytes ?? 0,
                totalBytes: stats?.total_bytes ?? 0,
                downloadSpeedMBps: downMB,
                uploadSpeedMBps: upMB,
                livePeers: livePeers,
                seenPeers: seenPeers,
                etaText: status == .downloading ? eta : "—",
                outputFolder: raw.output_folder ?? "",
                errorMessage: errMsg
            ))
        }

        let updated = Array(mapped.reversed())
        if torrents != updated { torrents = updated }
        updateIdleTimer()

        let limit = settings.maxConcurrentDownloads
        if limit > 0 {
            for id in activeIds.dropFirst(limit) { pauseIds.append(id) }
        }
        for id in pauseIds { queueNetworkChange(id: id, resume: false) }
        guard !isNetworkBlocked else { return }
        var slots = limit == 0 ? eligibleToStartIds.count : max(0, limit - activeIds.count - pauseIds.count)
        for id in eligibleToStartIds where slots > 0 {
            if let path = legacyPaths[id], !occupiedLegacyPaths.insert(path).inserted { continue }
            if let hash = retriesById[id] { requestedRetries.remove(hash) }
            queueNetworkChange(id: id, resume: true)
            slots -= 1
        }
        for id in seedIds {
            if let path = legacyPaths[id], !occupiedLegacyPaths.insert(path).inserted { continue }
            queueNetworkChange(id: id, resume: true)
        }
    }

    private nonisolated static func mapFiles(_ details: RawTorrentDetails) -> [TorrentFileItem] {
        let progress = details.stats?.file_progress ?? []
        return (details.files ?? []).enumerated().map { index, file in
            TorrentFileItem(id: index, name: file.name, length: file.length,
                            progressBytes: index < progress.count ? progress[index] : 0, included: file.included)
        }
    }

    private func handleNewlyCompleted(id: Int, hash: String, name: String, outputFolder: String?) {
        guard !completedHashes.contains(hash), !attemptedExports.contains(hash),
              !exportingHashes.contains(hash), !isUpdatingFiles,
              let outputFolder, !outputFolder.isEmpty else { return }
        let source = URL(fileURLWithPath: outputFolder, isDirectory: true)
        guard storage.isManagedPayload(source) else { return }
        attemptedExports.insert(hash)
        let bookmark = settings.downloadFolderBookmark
        let destination: FolderAccess
        do {
            destination = try storage.resolveDirectory(bookmark: bookmark, fallback: storage.defaultDownloadsDirectory)
        } catch {
            lastError = error.localizedDescription
            exportFailedHashes.insert(hash)
            return
        }
        exportingHashes.insert(hash)
        let sourceAccess = sourceScopes[hash]
        // The compact list deliberately omits file details. Fetch the selection
        // on the same serialized engine worker and verify its identity.
        let exportQueue = exportQueue
        workerQueue.async { [weak self, storage] in
            let details: FfiEnvelope<RawTorrentDetails>? = Self.decodeAndFree(mt_torrent_details(id))
            let selection = details?.data.flatMap { data -> [PayloadFile]? in
                guard data.info_hash == hash, data.output_folder == outputFolder,
                      data.stats?.finished == true, let files = data.files else { return nil }
                let selected = files.filter { $0.included && $0.attributes?.padding != true }
                let payload = selected.compactMap(\.payloadFile)
                return payload.count == selected.count && !payload.isEmpty ? payload : nil
            }
            exportQueue.async { [weak self] in
                let result = Result {
                    guard let selection else { throw CocoaError(.fileReadCorruptFile) }
                    return try withExtendedLifetime(sourceAccess) {
                        try storage.exportPayload(from: source, to: destination.url, files: selection)
                    }
                }
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.exportingHashes.remove(hash)
                    switch result {
                    case .success(let receipt):
                        self.completedHashes.insert(hash)
                        self.exportRecords[hash] = ExportRecord(bookmark: bookmark ?? Data(), receipt: receipt)
                        self.exports.removeValue(forKey: hash)
                        self.exportFailedHashes.remove(hash)
                        self.persistManualFlags()
                        if self.settings.notificationsEnabled {
                            NotificationManager.shared.notifyCompleted(torrentName: name, lang: self.settings.language)
                        }
                        self.refreshFreeSpace()
                    case .failure(let error):
                        self.exportFailedHashes.insert(hash)
                        self.lastError = error.localizedDescription
                    }
                }
            }
        }
    }

    func needsExportRetry(_ torrent: TorrentItem) -> Bool {
        exportFailedHashes.contains(torrent.infoHash) ||
        (exportRecords[torrent.infoHash] == nil && exports[torrent.infoHash] != nil)
    }

    func openCompletedFolder(for torrent: TorrentItem) {
        guard !exportingHashes.contains(torrent.infoHash) else { return }
        let original = URL(fileURLWithPath: torrent.outputFolder, isDirectory: true)
        let unverifiedLegacyExport = exportRecords[torrent.infoHash] == nil && exports[torrent.infoHash] != nil
        if storage.isManagedPayload(original) && (!completedHashes.contains(torrent.infoHash) || unverifiedLegacyExport) {
            // Explicit retry for failed or legacy unverified copies; never
            // overwrite any existing export merely because its name matches.
            completedHashes.remove(torrent.infoHash)
            attemptedExports.remove(torrent.infoHash)
            exportFailedHashes.remove(torrent.infoHash)
            pollOnce()
            return
        }
        do {
            let record = exportRecords[torrent.infoHash]
            let bookmark = record?.bookmark ?? exports[torrent.infoHash]
            let access = try bookmark.map {
                try storage.resolveDirectory(bookmark: $0.isEmpty ? nil : $0, fallback: storage.defaultDownloadsDirectory)
            }
            let directory: URL
            if let record {
                directory = record.receipt.flatMap { receipt in
                    access?.url.appendingPathComponent(receipt.directoryName, isDirectory: true)
                } ?? original
            } else {
                directory = access?.url.appendingPathComponent(original.lastPathComponent, isDirectory: true) ?? original
            }
            var components = URLComponents()
            components.scheme = "shareddocuments"
            components.host = ""
            components.path = directory.path
            if let url = components.url {
                UIApplication.shared.open(url) { [weak self] opened in
                    withExtendedLifetime(access) { }
                    if !opened { self?.lastError = CocoaError(.fileReadUnsupportedScheme).localizedDescription }
                }
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func applyRateLimits(downKBps: Int, upKBps: Int) {
        guard isInitialized else { return }
        let down = limitKBpsToBps(downKBps)
        let up = limitKBpsToBps(upKBps)
        performAction({ generation in mt_set_rate_limits(down, up, generation) }) { }
    }

    private func queueNetworkChange(id: Int, resume: Bool) {
        guard pendingNetworkChanges.insert(id).inserted else { return }
        performAction({ generation in resume ? mt_resume(id, generation) : mt_pause(id, generation) }, refreshSnapshot: false, finished: { [weak self] in
            self?.pendingNetworkChanges.remove(id)
        }) { }
    }

    private func performAction(
        _ action: @escaping @Sendable (UInt64) -> UnsafeMutablePointer<CChar>?,
        refreshFilesFor id: Int? = nil,
        refreshSnapshot: Bool = true,
        finished: @escaping @MainActor () -> Void = {},
        onSuccess: @escaping @MainActor () -> Void
    ) {
        let generation = generation
        workerQueue.async { [weak self] in
            let env: FfiEnvelope<Bool>? = Self.decodeAndFree(action(generation))
            let details: FfiEnvelope<RawTorrentDetails>? = id.flatMap {
                Self.decodeAndFree(mt_torrent_details($0))
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let id {
                    if self.generation == generation, self.inspectedId == id, let details = details?.data {
                        self.inspectedFiles = Self.mapFiles(details)
                    }
                    self.isUpdatingFiles = false
                }
                // Successful mutating actions remain successful if an interface
                // change was queued before the completion was delivered.
                if env?.ok == true {
                    onSuccess()
                } else if self.generation == generation {
                    self.lastError = env?.error ?? "The torrent operation failed"
                }
                if self.generation == generation { finished() }
                if refreshSnapshot { self.pollOnce() }
            }
        }
    }

    private func updateIdleTimer() {
        UIApplication.shared.isIdleTimerDisabled = settings.keepScreenAwake && activeDownloadCount > 0
    }

    private func persistManualFlags() {
        UserDefaults.standard.set(Array(manuallyPausedHashes), forKey: pausedDefaultsKey)
        UserDefaults.standard.set(Array(completedHashes), forKey: completedDefaultsKey)
        UserDefaults.standard.set(exports, forKey: "mt.exports")
        UserDefaults.standard.set(sourceBookmarks, forKey: "mt.sourceBookmarks")
        if let data = try? JSONEncoder().encode(sourceReceipts) {
            UserDefaults.standard.set(data, forKey: "mt.sourceReceipts")
        }
        if let data = try? JSONEncoder().encode(exportRecords) {
            UserDefaults.standard.set(data, forKey: "mt.exportRecords")
        }
    }

    private func limitKBpsToBps(_ kbps: Int) -> UInt32 {
        if kbps <= 0 { return 0 }
        return UInt32(min(kbps, Int(UInt32.max / 1_024))) * 1_024
    }

    private nonisolated static func decodeAndFree<T: Decodable>(_ ptr: UnsafeMutablePointer<CChar>?) -> FfiEnvelope<T>? {
        guard let ptr else { return nil }
        defer { mt_free_string(ptr) }
        let data = Data(bytes: ptr, count: strlen(ptr))
        return try? JSONDecoder().decode(FfiEnvelope<T>.self, from: data)
    }
}
