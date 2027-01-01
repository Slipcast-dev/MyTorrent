import Foundation

struct L10n {
    let lang: AppLanguage
    private var isRu: Bool { lang == .ru }

    var appName: String { "MyTorrent" }
    var screenAwakeBadge: String { isRu ? "Экран активен" : "Screen Awake" }

    // Tabs
    var tabAll: String { isRu ? "Все" : "All" }
    var tabActive: String { isRu ? "Загрузки" : "Active" }
    var tabCompleted: String { isRu ? "Готово" : "Done" }
    var tabPaused: String { isRu ? "Пауза" : "Paused" }

    // Top bar
    var searchPlaceholder: String { isRu ? "Поиск..." : "Search..." }
    var pauseAll: String { isRu ? "Пауза все" : "Pause All" }
    var resumeAll: String { isRu ? "Запустить все" : "Resume All" }
    var addButton: String { isRu ? "Добавить" : "Add" }
    var torrentsHeader: String { isRu ? "Торренты" : "Torrents" }
    func itemsCount(_ n: Int) -> String { isRu ? "\(n) шт." : "\(n) items" }
    var emptyListTitle: String { isRu ? "Нет торрентов" : "No Torrents" }
    var emptyListHint: String { isRu ? "Нажмите «+ Добавить», чтобы вставить magnet-ссылку или выбрать .torrent файл" : "Tap \"+ Add\" to paste a magnet link or choose a .torrent file" }

    // Status
    func statusLabel(_ status: TorrentStatus) -> String {
        switch status {
        case .downloading: return isRu ? "Загрузка" : "Downloading"
        case .queued: return isRu ? "В очереди" : "Queued"
        case .paused: return isRu ? "Пауза" : "Paused"
        case .completed: return isRu ? "Готово" : "Completed"
        case .error: return isRu ? "Ошибка" : "Error"
        }
    }

    // Inspector
    var inspectorTitle: String { isRu ? "Детали" : "Inspector" }
    var selectTorrentPrompt: String { isRu ? "Выберите торрент слева" : "Select a torrent on the left" }
    var metricProgress: String { isRu ? "Готово" : "Progress" }
    var metricSpeed: String { isRu ? "Скорость" : "Speed" }
    var metricPeers: String { isRu ? "Пиры" : "Peers" }
    var metricEta: String { isRu ? "Осталось" : "ETA" }
    func filesHeader(_ n: Int) -> String { isRu ? "Файлы внутри (\(n))" : "Files (\(n))" }
    var pause: String { isRu ? "Пауза" : "Pause" }
    var resume: String { isRu ? "Продолжить" : "Resume" }
    var openInFiles: String { isRu ? "Открыть в «Файлах»" : "Open in Files" }
    var exporting: String { isRu ? "Сохранение…" : "Exporting…" }
    var retryExport: String { isRu ? "Повторить сохранение" : "Retry export" }
    func pendingImports(_ count: Int) -> String { isRu ? "Добавление: \(count)" : "Importing / waiting: \(count)" }
    var clearImportQueue: String { isRu ? "Очистить очередь" : "Clear waiting" }
    var delete: String { isRu ? "Удалить" : "Delete" }
    var deleteConfirmTitle: String { isRu ? "Удалить торрент?" : "Delete Torrent?" }
    var deleteOnlyList: String { isRu ? "Только из списка" : "Remove from list only" }
    var deleteWithFiles: String { isRu ? "Удалить вместе с файлами" : "Delete with files" }
    var cancel: String { isRu ? "Отмена" : "Cancel" }

    // Footer
    func activeCounter(_ active: Int, max: Int) -> String {
        let maxStr = max == 0 ? "∞" : "\(max)"
        return isRu ? "Активных: \(active) / \(maxStr)" : "Active: \(active) / \(maxStr)"
    }
    func freeSpace(_ value: String) -> String {
        isRu ? "Свободно: \(value)" : "Free: \(value)"
    }
    var networkBlockedBanner: String {
        isRu ? "Пауза: сеть не соответствует настройкам" : "Paused: network restricted by settings"
    }

    // Add Sheet
    var addTitle: String { isRu ? "Добавить торрент" : "Add Torrent" }
    var addMagnetLabel: String { isRu ? "Magnet-ссылка" : "Magnet Link" }
    var pasteClipboard: String { isRu ? "Вставить из буфера" : "Paste from Clipboard" }
    var chooseTorrentFile: String { isRu ? "Выбрать .torrent файл" : "Choose .torrent File" }
    var autoStartOnHint: String { isRu ? "Загрузка начнётся сразу после добавления" : "Download will start immediately after adding" }
    var autoStartOffHint: String { isRu ? "Торрент добавится на паузе" : "Torrent will be added paused" }
    var downloadAction: String { isRu ? "Скачать" : "Download" }

    // Settings
    var settingsTitle: String { isRu ? "Настройки MyTorrent" : "MyTorrent Settings" }
    var settingsSubtitle: String { isRu ? "Сохраняются автоматически" : "Saved automatically" }
    var done: String { isRu ? "Готово" : "Done" }
    var concurrentDownloads: String { isRu ? "Одновременных скачиваний" : "Max concurrent downloads" }
    var unlimited: String { isRu ? "Без лимита" : "Unlimited" }
    var disabledLimit: String { isRu ? "Откл" : "Off" }
    var downloadLimit: String { isRu ? "Лимит скорости загрузки" : "Download speed limit" }
    var uploadLimit: String { isRu ? "Лимит скорости раздачи" : "Upload speed limit" }
    var networkTitle: String { isRu ? "Сеть для скачивания" : "Allowed network" }
    func networkLabel(_ mode: NetworkMode) -> String {
        switch mode {
        case .wifiOnly: return isRu ? "Только Wi-Fi" : "Wi-Fi Only"
        case .cellularOnly: return isRu ? "Только сотовая" : "Cellular Only"
        case .wifiAndCellular: return isRu ? "Wi-Fi + Сотовая" : "Wi-Fi + Cellular"
        }
    }
    var autoStartToggle: String { isRu ? "Сразу скачивать после добавления" : "Start downloading immediately" }
    var keepAwakeToggle: String { isRu ? "Не выключать экран при загрузке" : "Keep screen awake while active" }
    var stopSeedToggle: String { isRu ? "Останавливать раздачу после 100%" : "Stop seeding at 100%" }
    var defaultFolderTitle: String { isRu ? "Папка загрузок по умолчанию" : "Default download folder" }
    var incompleteFolderTitle: String { isRu ? "Папка для недокачанных файлов" : "Incomplete files folder" }
    var changeFolder: String { isRu ? "Выбрать" : "Choose" }
    var resetFolder: String { isRu ? "Сброс" : "Reset" }
    var themeTitle: String { isRu ? "Тема интерфейса" : "Appearance" }
    func themeLabel(_ theme: AppTheme) -> String {
        switch theme {
        case .light: return isRu ? "Светлая" : "Light"
        case .dark: return isRu ? "Тёмная" : "Dark"
        case .system: return isRu ? "Система" : "System"
        }
    }
    var languageTitle: String { isRu ? "Язык интерфейса" : "Language" }
    var notificationsTitle: String { isRu ? "Уведомления" : "Notifications" }
    var notificationsSub: String { isRu ? "Завершение загрузки и ошибки" : "Completion & error alerts" }

    // Notifications
    var notifCompletedTitle: String { isRu ? "Загрузка завершена" : "Download Completed" }
    var notifErrorTitle: String { isRu ? "Ошибка загрузки" : "Download Error" }
}
