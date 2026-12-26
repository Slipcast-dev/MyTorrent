import SwiftUI
import Combine

enum AppLanguage: String, CaseIterable, Identifiable {
    case ru
    case en
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .ru: return "Русский"
        case .en: return "English"
        }
    }
}

enum AppTheme: String, CaseIterable, Identifiable {
    case light
    case dark
    case system
    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .light: return .light
        case .dark: return .dark
        case .system: return nil
        }
    }
}

enum SpeedOptions {
    static let concurrent = [1, 2, 3, 5, 0]
    static let download = [-1, 256, 512, 1024, 2048, 4096, 8192, 10240, 20480, 0]
    static let upload = [-1, 32, 64, 128, 256, 512, 1024, 2048, 4096, 8192, 10240]
}

enum NetworkMode: String, CaseIterable, Identifiable {
    case wifiOnly
    case cellularOnly
    case wifiAndCellular
    var id: String { rawValue }
}

@MainActor
final class AppSettings: ObservableObject {
    private let defaults = UserDefaults.standard

    @Published var language: AppLanguage {
        didSet { defaults.set(language.rawValue, forKey: Keys.language) }
    }
    @Published var theme: AppTheme {
        didSet { defaults.set(theme.rawValue, forKey: Keys.theme) }
    }
    @Published var maxConcurrentDownloads: Int {
        didSet { defaults.set(maxConcurrentDownloads, forKey: Keys.maxConcurrent) }
    }
    /// -1 = Off, 0 = Unlimited, >0 = KB/s
    @Published var downloadLimitKBps: Int {
        didSet { defaults.set(downloadLimitKBps, forKey: Keys.downLimitKBps) }
    }
    /// -1 = Off (disable upload), >0 = KB/s
    @Published var uploadLimitKBps: Int {
        didSet { defaults.set(uploadLimitKBps, forKey: Keys.upLimitKBps) }
    }
    @Published var networkMode: NetworkMode {
        didSet { defaults.set(networkMode.rawValue, forKey: Keys.networkMode) }
    }
    @Published var autoStartAfterAdd: Bool {
        didSet { defaults.set(autoStartAfterAdd, forKey: Keys.autoStart) }
    }
    @Published var keepScreenAwake: Bool {
        didSet { defaults.set(keepScreenAwake, forKey: Keys.keepAwake) }
    }
    @Published var stopSeedingOnComplete: Bool {
        didSet { defaults.set(stopSeedingOnComplete, forKey: Keys.stopSeed) }
    }
    @Published var notificationsEnabled: Bool {
        didSet { defaults.set(notificationsEnabled, forKey: Keys.notifications) }
    }
    @Published var downloadFolderBookmark: Data? {
        didSet { defaults.set(downloadFolderBookmark, forKey: Keys.downloadBookmark) }
    }
    @Published var downloadFolderLabel: String {
        didSet { defaults.set(downloadFolderLabel, forKey: Keys.downloadLabel) }
    }
    @Published var incompleteFolderBookmark: Data? {
        didSet { defaults.set(incompleteFolderBookmark, forKey: Keys.incompleteBookmark) }
    }
    @Published var incompleteFolderLabel: String {
        didSet { defaults.set(incompleteFolderLabel, forKey: Keys.incompleteLabel) }
    }

    func selectStorageFolder(_ url: URL, forIncomplete: Bool) -> Bool {
        guard let bookmark = StorageManager.shared.createBookmark(for: url) else { return false }
        if forIncomplete {
            incompleteFolderBookmark = bookmark
            incompleteFolderLabel = url.lastPathComponent
        } else {
            downloadFolderBookmark = bookmark
            downloadFolderLabel = url.lastPathComponent
        }
        return true
    }

    private enum Keys {
        static let language = "mt.language"
        static let theme = "mt.theme"
        static let maxConcurrent = "mt.maxConcurrent"
        static let downLimitKBps = "mt.downLimitKBps"
        static let upLimitKBps = "mt.upLimitKBps"
        static let networkMode = "mt.networkMode"
        static let autoStart = "mt.autoStart"
        static let keepAwake = "mt.keepAwake"
        static let stopSeed = "mt.stopSeed"
        static let notifications = "mt.notifications"
        static let downloadBookmark = "mt.downloadBookmark"
        static let downloadLabel = "mt.downloadLabel"
        static let incompleteBookmark = "mt.incompleteBookmark"
        static let incompleteLabel = "mt.incompleteLabel"
    }

    init() {
        self.language = AppLanguage(rawValue: defaults.string(forKey: Keys.language) ?? "") ?? .ru
        self.theme = AppTheme(rawValue: defaults.string(forKey: Keys.theme) ?? "") ?? .system
        self.maxConcurrentDownloads = defaults.object(forKey: Keys.maxConcurrent) as? Int ?? 3
        self.downloadLimitKBps = defaults.object(forKey: Keys.downLimitKBps) as? Int ?? 0
        self.uploadLimitKBps = defaults.object(forKey: Keys.upLimitKBps) as? Int ?? 512
        self.networkMode = NetworkMode(rawValue: defaults.string(forKey: Keys.networkMode) ?? "") ?? .wifiOnly
        self.autoStartAfterAdd = defaults.object(forKey: Keys.autoStart) as? Bool ?? true
        self.keepScreenAwake = defaults.object(forKey: Keys.keepAwake) as? Bool ?? true
        self.stopSeedingOnComplete = defaults.object(forKey: Keys.stopSeed) as? Bool ?? true
        self.notificationsEnabled = defaults.object(forKey: Keys.notifications) as? Bool ?? true
        self.downloadFolderBookmark = defaults.data(forKey: Keys.downloadBookmark)
        self.downloadFolderLabel = defaults.string(forKey: Keys.downloadLabel) ?? "MyTorrent / Downloads"
        self.incompleteFolderBookmark = defaults.data(forKey: Keys.incompleteBookmark)
        self.incompleteFolderLabel = defaults.string(forKey: Keys.incompleteLabel) ?? "MyTorrent / Incomplete"
    }
}
