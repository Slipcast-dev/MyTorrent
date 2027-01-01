import SwiftUI
import UniformTypeIdentifiers

/// Compact mobile interface for iPhone (and narrow iPad Slide Over / Split View).
struct MainMobileView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var engine: TorrentEngine

    @State private var selectedFilter: TorrentFilter = .all
    @State private var searchText: String = ""
    @State private var detailTorrentId: Int?
    @State private var showAddSheet: Bool = false
    @State private var showSettingsSheet: Bool = false

    private var l: L10n { L10n(lang: settings.language) }

    private var filteredTorrents: [TorrentItem] {
        engine.torrents.filter { item in
            let matchesFilter: Bool
            switch selectedFilter {
            case .all: matchesFilter = true
            case .active: matchesFilter = (item.status == .downloading || item.status == .queued)
            case .completed: matchesFilter = (item.status == .completed)
            case .paused: matchesFilter = (item.status == .paused || item.status == .error)
            }
            let matchesSearch = searchText.trimmingCharacters(in: .whitespaces).isEmpty ||
                item.name.localizedCaseInsensitiveContains(searchText)
            return matchesFilter && matchesSearch
        }
    }

    private var detailTorrent: TorrentItem? {
        guard let id = detailTorrentId else { return nil }
        return engine.torrents.first { $0.id == id }
    }

    var body: some View {
        VStack(spacing: 0) {
            mobileHeader
            Divider()

            if engine.pendingImportCount > 0 {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(l.pendingImports(engine.pendingImportCount)).font(.caption)
                    Spacer()
                    Button(l.clearImportQueue) { engine.cancelWaitingImports() }
                        .font(.caption)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
            }

            if engine.isNetworkBlocked {
                HStack(spacing: 6) {
                    Image(systemName: "wifi.exclamationmark")
                    Text(l.networkBlockedBanner)
                        .font(.caption.weight(.medium))
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Color.orange.opacity(0.16))
                .foregroundStyle(.orange)
            }

            if filteredTorrents.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 38))
                        .foregroundStyle(.secondary)
                    Text(l.emptyListTitle)
                        .font(.headline)
                    Text(l.emptyListHint)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(filteredTorrents) { item in
                            mobileTorrentCard(item)
                                .onTapGesture {
                                    detailTorrentId = item.id
                                }
                        }
                    }
                    .padding(12)
                }
            }

            Divider()
            mobileFooter
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .sheet(isPresented: Binding(
            get: { detailTorrent != nil },
            set: { if !$0 { detailTorrentId = nil } }
        )) {
            if let torrent = detailTorrent {
                NavigationStack {
                    TorrentInspectorView(torrent: torrent)
                        .environmentObject(settings)
                        .environmentObject(engine)
                        .navigationTitle(l.inspectorTitle)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button(l.done) { detailTorrentId = nil }
                            }
                        }
                }
                .preferredColorScheme(settings.theme.colorScheme)
                .presentationDetents([.medium, .large])
            }
        }
        .sheet(isPresented: $showAddSheet) {
            MobileAddTorrentSheet()
                .environmentObject(settings)
                .environmentObject(engine)
                .preferredColorScheme(settings.theme.colorScheme)
                .presentationDetents([.medium])
        }
        .sheet(isPresented: $showSettingsSheet) {
            MobileSettingsSheetView()
                .environmentObject(settings)
                .environmentObject(engine)
                .preferredColorScheme(settings.theme.colorScheme)
        }
        .alert("MyTorrent", isPresented: Binding(
            get: { engine.lastError != nil },
            set: { if !$0 { engine.lastError = nil } }
        )) {
            Button("OK", role: .cancel) { engine.lastError = nil }
        } message: {
            Text(engine.lastError ?? "")
        }
    }

    // MARK: - Header

    private var mobileHeader: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    BrandLogoView(size: 30)
                    Text(l.appName)
                        .font(.title3.weight(.bold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }

                Spacer(minLength: 8)

                HStack(spacing: 8) {
                    let hasActive = engine.torrents.contains { $0.status == .downloading || $0.status == .queued }
                    Button {
                        engine.pauseOrResumeAll()
                    } label: {
                        Image(systemName: hasActive ? "pause.fill" : "play.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 36, height: 36)
                            .background(Color(uiColor: .tertiarySystemFill))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button {
                        showSettingsSheet = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 36, height: 36)
                            .background(Color(uiColor: .tertiarySystemFill))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button {
                        showAddSheet = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background(Color.accentColor)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                TextField(l.searchPlaceholder, text: $searchText)
                    .font(.subheadline)
                    .textFieldStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(uiColor: .secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            HStack(spacing: 4) {
                mobileFilterPill(.all, title: l.tabAll, count: engine.torrents.count)
                mobileFilterPill(.active, title: l.tabActive, count: engine.torrents.filter { $0.status == .downloading || $0.status == .queued }.count)
                mobileFilterPill(.completed, title: l.tabCompleted, count: engine.torrents.filter { $0.status == .completed }.count)
                mobileFilterPill(.paused, title: l.tabPaused, count: engine.torrents.filter { $0.status == .paused || $0.status == .error }.count)
            }
            .padding(4)
            .background(Color(uiColor: .secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(Color(uiColor: .systemBackground))
    }

    private func mobileFilterPill(_ filter: TorrentFilter, title: String, count: Int) -> some View {
        let isSelected = selectedFilter == filter
        return Button {
            selectedFilter = filter
        } label: {
            Text("\(title) \(count)")
                .font(.caption.weight(isSelected ? .semibold : .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(isSelected ? Color.accentColor : Color.clear)
                .foregroundStyle(isSelected ? Color.white : Color.secondary)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Card

    private func mobileTorrentCard(_ item: TorrentItem) -> some View {
        let col = statusColor(item.status)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                    Text("\(formatBytes(item.progressBytes)) / \(formatBytes(item.totalBytes))")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    if item.status != .completed {
                        engine.togglePause(item)
                    }
                } label: {
                    Image(systemName: actionIcon(item.status))
                        .font(.caption.weight(.bold))
                        .frame(width: 34, height: 34)
                        .background(Color(uiColor: .secondarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.secondary.opacity(0.2))
                    Capsule().fill(col).frame(width: max(0, geo.size.width * item.progressFraction))
                }
            }
            .frame(height: 6)

            HStack {
                if item.status == .downloading {
                    Text(String(format: "↓ %.1f MB/s · %@", item.downloadSpeedMBps, item.etaText))
                        .foregroundStyle(col)
                } else {
                    Text(l.statusLabel(item.status))
                        .foregroundStyle(col)
                }
                Spacer()
                Text("\(item.progressPercent)%")
                    .fontWeight(.semibold)
                    .foregroundStyle(col)
            }
            .font(.caption)
            .monospacedDigit()
        }
        .padding(14)
        .background(Color(uiColor: .systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Footer

    private var mobileFooter: some View {
        HStack(spacing: 14) {
            Text(String(format: "↓ %.1f MB/s", engine.totalDownloadSpeedMBps))
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.accentColor)
            Text(String(format: "↑ %.1f MB/s", engine.totalUploadSpeedMBps))
                .font(.body)
                .foregroundStyle(.secondary)
            Spacer(minLength: 6)
            let maxStr = settings.maxConcurrentDownloads == 0 ? "∞" : "\(settings.maxConcurrentDownloads)"
            Text("\(engine.activeDownloadCount)/\(maxStr)")
                .font(.body)
                .foregroundStyle(.secondary)
            Text(engine.freeSpaceText)
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: 54, alignment: .center)
        .background(Color(uiColor: .systemBackground).ignoresSafeArea(edges: .bottom))
    }

    private func statusColor(_ status: TorrentStatus) -> Color {
        switch status {
        case .downloading: return .accentColor
        case .queued, .paused: return .orange
        case .completed: return .green
        case .error: return .red
        }
    }

    private func actionIcon(_ status: TorrentStatus) -> String {
        switch status {
        case .downloading, .queued: return "pause.fill"
        case .paused, .error: return "play.fill"
        case .completed: return "checkmark"
        }
    }

    private func formatBytes(_ bytes: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .file)
    }
}

// MARK: - Mobile Add Torrent Sheet

struct MobileAddTorrentSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var engine: TorrentEngine

    @State private var magnetText: String = ""
    @State private var showFileImporter: Bool = false

    private var l: L10n { L10n(lang: settings.language) }
    private var canDownload: Bool { !magnetText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $magnetText)
                        .font(.system(.subheadline, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .frame(height: 96)
                        .padding(8)
                        .background(Color(uiColor: .secondarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    if magnetText.isEmpty {
                        Text("magnet:?xt=urn:btih:...")
                            .font(.system(.subheadline, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 16)
                            .allowsHitTesting(false)
                    }
                }

                HStack(spacing: 10) {
                    Button {
                        if let clip = UIPasteboard.general.string { magnetText = clip }
                    } label: {
                        Label(l.pasteClipboard, systemImage: "doc.on.clipboard")
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color(uiColor: .secondarySystemGroupedBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button {
                        showFileImporter = true
                    } label: {
                        Label(l.chooseTorrentFile, systemImage: "doc.badge.plus")
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color(uiColor: .secondarySystemGroupedBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 8) {
                    Image(systemName: settings.autoStartAfterAdd ? "checkmark.circle.fill" : "pause.circle.fill")
                        .foregroundStyle(settings.autoStartAfterAdd ? .green : .orange)
                    Text(settings.autoStartAfterAdd ? l.autoStartOnHint : l.autoStartOffHint)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    engine.addMagnet(magnetText)
                    dismiss()
                } label: {
                    Text(l.downloadAction)
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(canDownload ? Color.accentColor : Color.secondary.opacity(0.25))
                        .foregroundStyle(canDownload ? .white : .secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!canDownload)
            }
            .padding(16)
            .navigationTitle(l.addTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(l.cancel) { dismiss() }
                }
            }
        }
        .onAppear {
            if let clip = UIPasteboard.general.string, clip.lowercased().hasPrefix("magnet:?") {
                magnetText = clip
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [UTType(filenameExtension: "torrent") ?? .data],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let first = urls.first {
                engine.addTorrentFile(at: first)
                dismiss()
            }
        }
    }
}

// MARK: - Mobile Settings Sheet (Single Scrollable Column)

struct MobileSettingsSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var engine: TorrentEngine

    @State private var pickingDownloadFolder: Bool = false
    @State private var pickingIncompleteFolder: Bool = false

    private var l: L10n { L10n(lang: settings.language) }
    private let concurrentOptions = SpeedOptions.concurrent
    private let downloadStepsKBps = SpeedOptions.download
    private let uploadStepsKBps = SpeedOptions.upload

    private var downloadSliderIndex: Double {
        Double(downloadStepsKBps.firstIndex(of: settings.downloadLimitKBps) ?? (downloadStepsKBps.count - 1))
    }

    private var uploadSliderIndex: Double {
        Double(uploadStepsKBps.firstIndex(of: settings.uploadLimitKBps) ?? 0)
    }

    private func formatSpeedLimit(_ kbps: Int) -> String {
        if kbps < 0 { return l.disabledLimit }
        if kbps == 0 { return l.unlimited }
        if kbps < 1024 { return "\(kbps) KB/s" }
        return "\(kbps / 1024) MB/s"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    // Concurrent
                    card {
                        HStack {
                            Text(l.concurrentDownloads).font(.subheadline.weight(.medium))
                            Spacer()
                            Text(settings.maxConcurrentDownloads == 0 ? l.unlimited : "\(settings.maxConcurrentDownloads)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                        }
                        HStack(spacing: 6) {
                            ForEach(concurrentOptions, id: \.self) { opt in
                                let sel = settings.maxConcurrentDownloads == opt
                                Button { settings.maxConcurrentDownloads = opt } label: {
                                    Text(opt == 0 ? "∞" : "\(opt)")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .background(sel ? Color.accentColor : Color(uiColor: .secondarySystemGroupedBackground))
                                        .foregroundStyle(sel ? .white : .primary)
                                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Speeds
                    card {
                        VStack(spacing: 4) {
                            HStack {
                                Text(l.downloadLimit).font(.subheadline.weight(.medium))
                                Spacer()
                                Text(formatSpeedLimit(settings.downloadLimitKBps))
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Slider(
                                value: Binding(
                                    get: { downloadSliderIndex },
                                    set: { settings.downloadLimitKBps = downloadStepsKBps[max(0, min(downloadStepsKBps.count - 1, Int($0.rounded())))] }
                                ),
                                in: 0...Double(downloadStepsKBps.count - 1),
                                step: 1
                            )
                        }
                        Divider()
                        VStack(spacing: 4) {
                            HStack {
                                Text(l.uploadLimit).font(.subheadline.weight(.medium))
                                Spacer()
                                Text(formatSpeedLimit(settings.uploadLimitKBps))
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Slider(
                                value: Binding(
                                    get: { uploadSliderIndex },
                                    set: { settings.uploadLimitKBps = uploadStepsKBps[max(0, min(uploadStepsKBps.count - 1, Int($0.rounded())))] }
                                ),
                                in: 0...Double(uploadStepsKBps.count - 1),
                                step: 1
                            )
                        }
                    }

                    // Network
                    card {
                        Text(l.networkTitle).font(.subheadline.weight(.medium))
                        HStack(spacing: 8) {
                            netBtn(.wifiOnly, icon: "wifi")
                            netBtn(.cellularOnly, icon: "antenna.radiowaves.left.and.right")
                            netBtn(.wifiAndCellular, icon: "globe")
                        }
                    }

                    // Toggles
                    card {
                        Toggle(l.autoStartToggle, isOn: $settings.autoStartAfterAdd).font(.subheadline)
                        Divider()
                        Toggle(l.keepAwakeToggle, isOn: $settings.keepScreenAwake).font(.subheadline)
                        Divider()
                        Toggle(l.stopSeedToggle, isOn: $settings.stopSeedingOnComplete).font(.subheadline)
                        Divider()
                        Toggle(l.notificationsTitle, isOn: $settings.notificationsEnabled).font(.subheadline)
                    }

                    // Folders
                    card {
                        folderRow(title: l.defaultFolderTitle, path: settings.downloadFolderLabel, onChoose: { pickingDownloadFolder = true }, onReset: {
                            settings.downloadFolderBookmark = nil
                            settings.downloadFolderLabel = "MyTorrent / Downloads"
                        })
                        Divider()
                        folderRow(title: l.incompleteFolderTitle, path: settings.incompleteFolderLabel, onChoose: { pickingIncompleteFolder = true }, onReset: {
                            settings.incompleteFolderBookmark = nil
                            settings.incompleteFolderLabel = "MyTorrent / Incomplete"
                        })
                    }

                    // Theme & Language
                    card {
                        Text(l.themeTitle).font(.subheadline.weight(.medium))
                        HStack(spacing: 8) {
                            themeBtn(.light, icon: "sun.max.fill")
                            themeBtn(.dark, icon: "moon.fill")
                            themeBtn(.system, icon: "circle.lefthalf.filled")
                        }
                        Divider()
                        Text(l.languageTitle).font(.subheadline.weight(.medium))
                        HStack(spacing: 8) {
                            ForEach(AppLanguage.allCases) { lang in
                                let sel = settings.language == lang
                                Button { settings.language = lang } label: {
                                    Text(lang.displayName)
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .background(sel ? Color.accentColor : Color(uiColor: .secondarySystemGroupedBackground))
                                        .foregroundStyle(sel ? .white : .primary)
                                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(14)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(l.settingsTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(l.done) { dismiss() }.fontWeight(.semibold)
                }
            }
        }
        .fileImporter(isPresented: $pickingDownloadFolder, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first {
                if !settings.selectStorageFolder(url, forIncomplete: false) {
                    engine.lastError = CocoaError(.fileReadNoPermission).localizedDescription
                }
            }
        }
        .fileImporter(isPresented: $pickingIncompleteFolder, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first {
                if !settings.selectStorageFolder(url, forIncomplete: true) {
                    engine.lastError = CocoaError(.fileReadNoPermission).localizedDescription
                }
            }
        }
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) { content() }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .systemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func netBtn(_ mode: NetworkMode, icon: String) -> some View {
        let sel = settings.networkMode == mode
        return Button { settings.networkMode = mode } label: {
            VStack(spacing: 4) {
                Image(systemName: icon)
                Text(l.networkLabel(mode)).font(.caption2.weight(.medium)).multilineTextAlignment(.center).lineLimit(2)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .padding(.horizontal, 4)
            .background(sel ? Color.accentColor : Color(uiColor: .secondarySystemGroupedBackground))
            .foregroundStyle(sel ? .white : .primary)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func themeBtn(_ theme: AppTheme, icon: String) -> some View {
        let sel = settings.theme == theme
        return Button { settings.theme = theme } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                Text(l.themeLabel(theme))
            }
            .font(.caption.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(sel ? Color.accentColor : Color(uiColor: .secondarySystemGroupedBackground))
            .foregroundStyle(sel ? .white : .primary)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func folderRow(title: String, path: String, onChoose: @escaping () -> Void, onReset: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.subheadline.weight(.medium))
                Spacer()
                Button(l.resetFolder, action: onReset).font(.caption).foregroundStyle(.secondary)
                Button(l.changeFolder, action: onChoose).font(.caption.weight(.semibold))
            }
            Text(path)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(uiColor: .secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }
}
