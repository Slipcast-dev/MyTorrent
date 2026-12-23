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
    let length: UInt64
    let included: Bool
}

private struct RawStats: Decodable {
    let state: String?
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
    @Published private(set) var isNetworkBlocked: Bool = false
    @Published var lastError: String?
    @Published var freeSpaceText: String = "—"

    private let settings: AppSettings
    private let networkMonitor: NetworkMonitor
    private let storage = StorageManager.shared
    private let workerQueue = DispatchQueue(label: "com.mytorrent.engine.worker", qos: .userInitiated)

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

        bindSettingsAndNetwork()
        initializeCore()
    }

    deinit {
        pollTimer?.invalidate()
    }

    var totalDownloadSpeedMBps: Double {
        torrents.reduce(0) { $0 + ($1.status == .downloading ? $1.downloadSpeedMBps : 0) }
    }

    var totalUploadSpeedMBps: Double {
        torrents.reduce(0) { $0 + ($1.status == .downloading ? $1.uploadSpeedMBps : 0) }
    }

    var activeDownloadCount: Int {
        torrents.filter { $0.status == .downloading }.count
    }

    // MARK: - Lifecycle

    private func initializeCore() {
        let incompleteDir = storage.resolveDirectory(
            bookmark: settings.incompleteFolderBookmark,
            fallback: storage.defaultIncompleteDirectory
        )
        let persistDir = storage.persistenceDirectory
        let downBps = limitKBpsToBps(settings.downloadLimitKBps)
        let upBps = limitKBpsToBps(settings.uploadLimitKBps)

        workerQueue.async { [weak self] in
            let rawPtr = incompleteDir.path.withCString { defPtr in
                persistDir.path.withCString { perPtr in
                    mt_init(defPtr, perPtr, downBps, upBps)
                }
            }
            let env: FfiEnvelope<Bool>? = Self.decodeAndFree(rawPtr)
            Task { @MainActor [weak self] in
                guard let self else { return }
                if env?.ok == true {
                    self.isInitialized = true
                    self.refreshFreeSpace()
                    self.startPolling()
                    self.pollOnce()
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
                self?.applyRateLimits(downKBps: downKB, upKBps: upKB)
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

        networkMonitor.$isWifi
            .combineLatest(networkMonitor.$isCellular, networkMonitor.$isConnected, settings.$networkMode)
            .sink { [weak self] _, _, _, _ in
                self?.evaluateNetworkPolicy()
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
        guard !trimmed.isEmpty else { return }

        let targetDir = storage.resolveDirectory(
            bookmark: settings.incompleteFolderBookmark,
            fallback: storage.defaultIncompleteDirectory
        )
        let shouldStartPaused = !settings.autoStartAfterAdd || isNetworkBlocked

        workerQueue.async { [weak self] in
            let ptr = trimmed.withCString { mPtr in
                targetDir.path.withCString { oPtr in
                    mt_add_magnet(mPtr, oPtr, shouldStartPaused)
                }
            }
            let env: FfiEnvelope<RawAddTorrentResponse>? = Self.decodeAndFree(ptr)
            Task { @MainActor [weak self] in
                guard let self else { return }
                if env?.ok == true {
                    if !self.settings.autoStartAfterAdd, let hash = env?.data?.details?.info_hash {
                        self.manuallyPausedHashes.insert(hash)
                        self.persistManualFlags()
                    }
                    self.pollOnce()
                } else {
                    let err = env?.error ?? "Failed to add magnet"
                    self.lastError = err
                    if self.settings.notificationsEnabled {
                        NotificationManager.shared.notifyError(torrentName: "Magnet", error: err, lang: self.settings.language)
                    }
                }
            }
        }
    }

    func addTorrentFile(at url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        let tempCopy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".torrent")
        do {
            let data = try Data(contentsOf: url)
            try data.write(to: tempCopy)
        } catch {
            if accessed { url.stopAccessingSecurityScopedResource() }
            self.lastError = error.localizedDescription
            return
        }
        if accessed { url.stopAccessingSecurityScopedResource() }

        let targetDir = storage.resolveDirectory(
            bookmark: settings.incompleteFolderBookmark,
            fallback: storage.defaultIncompleteDirectory
        )
        let shouldStartPaused = !settings.autoStartAfterAdd || isNetworkBlocked

        workerQueue.async { [weak self] in
            let ptr = tempCopy.path.withCString { pPtr in
                targetDir.path.withCString { oPtr in
                    mt_add_torrent_file(pPtr, oPtr, shouldStartPaused)
                }
            }
            try? FileManager.default.removeItem(at: tempCopy)
            let env: FfiEnvelope<RawAddTorrentResponse>? = Self.decodeAndFree(ptr)
            Task { @MainActor [weak self] in
                guard let self else { return }
                if env?.ok == true {
                    if !self.settings.autoStartAfterAdd, let hash = env?.data?.details?.info_hash {
                        self.manuallyPausedHashes.insert(hash)
                        self.persistManualFlags()
                    }
                    self.pollOnce()
                } else {
                    let err = env?.error ?? "Failed to add torrent file"
                    self.lastError = err
                    if self.settings.notificationsEnabled {
                        NotificationManager.shared.notifyError(torrentName: url.lastPathComponent, error: err, lang: self.settings.language)
                    }
                }
            }
        }
    }

    func togglePause(_ item: TorrentItem) {
        guard item.status != .completed else { return }
        if item.status == .downloading || item.status == .queued {
            manuallyPausedHashes.insert(item.infoHash)
            persistManualFlags()
            callPause(id: item.id)
        } else {
            manuallyPausedHashes.remove(item.infoHash)
            persistManualFlags()
            if !isNetworkBlocked {
                callResume(id: item.id)
            }
        }
    }

    func pauseOrResumeAll() {
        let hasActive = torrents.contains { $0.status == .downloading || $0.status == .queued }
        for item in torrents where item.status != .completed {
            if hasActive {
                manuallyPausedHashes.insert(item.infoHash)
                callPause(id: item.id)
            } else {
                manuallyPausedHashes.remove(item.infoHash)
                if !isNetworkBlocked {
                    callResume(id: item.id)
                }
            }
        }
        persistManualFlags()
    }

    func deleteTorrent(_ item: TorrentItem, deleteFiles: Bool) {
        manuallyPausedHashes.remove(item.infoHash)
        completedHashes.remove(item.infoHash)
        notifiedErrorHashes.remove(item.infoHash)
        persistManualFlags()

        workerQueue.async { [weak self] in
            let ptr = mt_delete(item.id, deleteFiles)
            let _: FfiEnvelope<Bool>? = Self.decodeAndFree(ptr)
            Task { @MainActor [weak self] in
                self?.refreshFreeSpace()
                self?.pollOnce()
            }
        }
    }

    func setFileIncluded(torrent: TorrentItem, fileId: Int, included: Bool) {
        var selected = Set(torrent.files.filter { $0.included }.map { $0.id })
        if included {
            selected.insert(fileId)
        } else {
            selected.remove(fileId)
        }
        guard !selected.isEmpty else { return }
        let sorted = Array(selected).sorted()
        guard let jsonData = try? JSONEncoder().encode(sorted),
              let jsonStr = String(data: jsonData, encoding: .utf8) else { return }

        workerQueue.async { [weak self] in
            let ptr = jsonStr.withCString { jPtr in
                mt_set_only_files(torrent.id, jPtr)
            }
            let _: FfiEnvelope<Bool>? = Self.decodeAndFree(ptr)
            Task { @MainActor [weak self] in
                self?.pollOnce()
            }
        }
    }

    func refreshFreeSpace() {
        freeSpaceText = storage.formattedFreeSpace()
    }

    // MARK: - Polling & Policy Enforcement

    func pollOnce() {
        guard isInitialized else { return }
        workerQueue.async { [weak self] in
            let ptr = mt_list_torrents()
            let env: FfiEnvelope<RawTorrentList>? = Self.decodeAndFree(ptr)
            guard let rawList = env?.data?.torrents else { return }
            Task { @MainActor [weak self] in
                self?.processSnapshot(rawList)
            }
        }
    }

    private func processSnapshot(_ rawList: [RawTorrentDetails]) {
        let allowedNet = networkMonitor.isAllowed(for: settings.networkMode)
        isNetworkBlocked = !allowedNet

        var mapped: [TorrentItem] = []
        var activeIds: [Int] = []
        var eligibleToStartIds: [Int] = []

        for raw in rawList {
            guard let id = raw.id else { continue }
            let stats = raw.stats
            let finished = stats?.finished ?? false
            let errMsg = stats?.error
            let stateStr = stats?.state ?? "paused"
            let name = raw.name ?? raw.info_hash
            let hash = raw.info_hash

            let status: TorrentStatus
            if let errMsg, !errMsg.isEmpty {
                status = .error
                if !notifiedErrorHashes.contains(hash) {
                    notifiedErrorHashes.insert(hash)
                    if settings.notificationsEnabled {
                        NotificationManager.shared.notifyError(torrentName: name, error: errMsg, lang: settings.language)
                    }
                }
            } else if finished {
                status = .completed
                handleNewlyCompleted(id: id, hash: hash, name: name, outputFolder: raw.output_folder)
            } else if stateStr == "live" || stateStr == "initializing" {
                status = .downloading
                activeIds.append(id)
            } else {
                if manuallyPausedHashes.contains(hash) || isNetworkBlocked {
                    status = .paused
                } else {
                    status = .queued
                    eligibleToStartIds.append(id)
                }
            }

            let fileProgress = stats?.file_progress ?? []
            let files: [TorrentFileItem] = (raw.files ?? []).enumerated().map { idx, rf in
                TorrentFileItem(
                    id: idx,
                    name: rf.name,
                    length: rf.length,
                    progressBytes: idx < fileProgress.count ? fileProgress[idx] : 0,
                    included: rf.included
                )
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
                errorMessage: errMsg,
                files: files
            ))
        }

        torrents = mapped.sorted { $0.id > $1.id }
        updateIdleTimer()

        // Enforce network restriction or concurrency queue
        if isNetworkBlocked {
            for id in activeIds {
                callPause(id: id, refreshAfter: false)
            }
        } else {
            let maxC = settings.maxConcurrentDownloads
            if maxC > 0 && activeIds.count > maxC {
                for id in activeIds.dropFirst(maxC) {
                    callPause(id: id, refreshAfter: false)
                }
            } else if maxC == 0 || activeIds.count < maxC {
                let slots = maxC == 0 ? eligibleToStartIds.count : (maxC - activeIds.count)
                for id in eligibleToStartIds.prefix(slots) {
                    callResume(id: id, refreshAfter: false)
                }
            }
        }
    }

    private func handleNewlyCompleted(id: Int, hash: String, name: String, outputFolder: String?) {
        guard !completedHashes.contains(hash) else { return }
        completedHashes.insert(hash)
        persistManualFlags()

        if settings.stopSeedingOnComplete {
            callPause(id: id, refreshAfter: false)
        }

        if let outPath = outputFolder, !outPath.isEmpty {
            let srcURL = URL(fileURLWithPath: outPath, isDirectory: true)
            let destURL = storage.resolveDirectory(
                bookmark: settings.downloadFolderBookmark,
                fallback: storage.defaultDownloadsDirectory
            )
            workerQueue.async { [storage] in
                storage.moveCompletedPayload(from: srcURL, torrentName: name, to: destURL)
            }
        }

        if settings.notificationsEnabled {
            NotificationManager.shared.notifyCompleted(torrentName: name, lang: settings.language)
        }
        refreshFreeSpace()
    }

    private func evaluateNetworkPolicy() {
        isNetworkBlocked = !networkMonitor.isAllowed(for: settings.networkMode)
        pollOnce()
    }

    private func applyRateLimits(downKBps: Int, upKBps: Int) {
        let d = limitKBpsToBps(downKBps)
        let u = limitKBpsToBps(upKBps)
        workerQueue.async {
            let ptr = mt_set_rate_limits(d, u)
            let _: FfiEnvelope<Bool>? = Self.decodeAndFree(ptr)
        }
    }

    private func callPause(id: Int, refreshAfter: Bool = true) {
        workerQueue.async { [weak self] in
            let ptr = mt_pause(id)
            let _: FfiEnvelope<Bool>? = Self.decodeAndFree(ptr)
            if refreshAfter {
                Task { @MainActor [weak self] in self?.pollOnce() }
            }
        }
    }

    private func callResume(id: Int, refreshAfter: Bool = true) {
        workerQueue.async { [weak self] in
            let ptr = mt_resume(id)
            let _: FfiEnvelope<Bool>? = Self.decodeAndFree(ptr)
            if refreshAfter {
                Task { @MainActor [weak self] in self?.pollOnce() }
            }
        }
    }

    private func updateIdleTimer() {
        UIApplication.shared.isIdleTimerDisabled = settings.keepScreenAwake && activeDownloadCount > 0
    }

    private func persistManualFlags() {
        UserDefaults.standard.set(Array(manuallyPausedHashes), forKey: pausedDefaultsKey)
        UserDefaults.standard.set(Array(completedHashes), forKey: completedDefaultsKey)
    }

    /// -1 = Off (1 B/s throttle), 0 = Unlimited (0 -> None), >0 = KB/s
    private func limitKBpsToBps(_ kbps: Int) -> UInt32 {
        if kbps < 0 { return 1 }
        if kbps == 0 { return 0 }
        return UInt32(min(UInt64(kbps) * 1_024, UInt64(UInt32.max)))
    }

    private nonisolated static func decodeAndFree<T: Decodable>(_ ptr: UnsafeMutablePointer<CChar>?) -> FfiEnvelope<T>? {
        guard let ptr else { return nil }
        defer { mt_free_string(ptr) }
        let str = String(cString: ptr)
        guard let data = str.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(FfiEnvelope<T>.self, from: data)
    }
}
