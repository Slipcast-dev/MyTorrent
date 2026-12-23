import SwiftUI
import UniformTypeIdentifiers

struct SettingsSheetView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var engine: TorrentEngine

    let onClose: () -> Void

    @State private var pickingDownloadFolder: Bool = false
    @State private var pickingIncompleteFolder: Bool = false

    private var l: L10n { L10n(lang: settings.language) }
    private let concurrentOptions = [1, 2, 3, 5, 0]
    // Leftmost = Off (-1), Rightmost = Unlimited (0)
    private let downloadStepsKBps = [-1, 256, 512, 1024, 2048, 4096, 8192, 10240, 20480, 0]
    // Leftmost = Off (-1), Rightmost = 10 MB/s (10240)
    private let uploadStepsKBps = [-1, 32, 64, 128, 256, 512, 1024, 2048, 4096, 8192, 10240]

    private var downloadSliderIndex: Double {
        if let idx = downloadStepsKBps.firstIndex(of: settings.downloadLimitKBps) {
            return Double(idx)
        }
        return Double(downloadStepsKBps.count - 1)
    }

    private var uploadSliderIndex: Double {
        if let idx = uploadStepsKBps.firstIndex(of: settings.uploadLimitKBps) {
            return Double(idx)
        }
        return 0
    }

    private func formatSpeedLimit(_ kbps: Int) -> String {
        if kbps < 0 { return l.disabledLimit }
        if kbps == 0 { return l.unlimited }
        if kbps < 1024 { return "\(kbps) KB/s" }
        return "\(kbps / 1024) MB/s"
    }

    var body: some View {
        VStack(spacing: 16) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l.settingsTitle)
                        .font(.title3.weight(.semibold))
                    Text(l.settingsSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: onClose) {
                    Text(l.done)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.accentColor)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            Divider()

            // Compact 2-Column Horizontal Settings Grid (no wasted vertical space)
            HStack(alignment: .top, spacing: 16) {
                leftColumn
                rightColumn
            }
        }
        .padding(22)
        .frame(width: 780)
        .background(Color(uiColor: .systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.22), radius: 28, y: 12)
        .fileImporter(
            isPresented: $pickingDownloadFolder,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                settings.downloadFolderBookmark = StorageManager.shared.createBookmark(for: url)
                settings.downloadFolderLabel = url.lastPathComponent
            }
        }
        .fileImporter(
            isPresented: $pickingIncompleteFolder,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                settings.incompleteFolderBookmark = StorageManager.shared.createBookmark(for: url)
                settings.incompleteFolderLabel = url.lastPathComponent
            }
        }
    }

    // MARK: - Left Column

    private var leftColumn: some View {
        VStack(spacing: 12) {
            // Concurrent Downloads
            settingsCard {
                HStack {
                    Text(l.concurrentDownloads).font(.subheadline.weight(.medium))
                    Spacer()
                    Text(settings.maxConcurrentDownloads == 0 ? l.unlimited : "\(settings.maxConcurrentDownloads)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
                HStack(spacing: 6) {
                    ForEach(concurrentOptions, id: \.self) { opt in
                        let selected = settings.maxConcurrentDownloads == opt
                        Button {
                            settings.maxConcurrentDownloads = opt
                        } label: {
                            Text(opt == 0 ? "∞" : "\(opt)")
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .background(selected ? Color.accentColor : Color(uiColor: .systemBackground))
                                .foregroundStyle(selected ? .white : .primary)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Speed Limits
            settingsCard {
                VStack(spacing: 4) {
                    HStack {
                        Text(l.downloadLimit).font(.subheadline.weight(.medium))
                        Spacer()
                        Text(formatSpeedLimit(settings.downloadLimitKBps))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(
                        value: Binding(
                            get: { downloadSliderIndex },
                            set: { newIdx in
                                let i = max(0, min(downloadStepsKBps.count - 1, Int(newIdx.rounded())))
                                settings.downloadLimitKBps = downloadStepsKBps[i]
                            }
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
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(
                        value: Binding(
                            get: { uploadSliderIndex },
                            set: { newIdx in
                                let i = max(0, min(uploadStepsKBps.count - 1, Int(newIdx.rounded())))
                                settings.uploadLimitKBps = uploadStepsKBps[i]
                            }
                        ),
                        in: 0...Double(uploadStepsKBps.count - 1),
                        step: 1
                    )
                }
            }

            // Network Mode
            settingsCard {
                Text(l.networkTitle).font(.subheadline.weight(.medium))
                HStack(spacing: 8) {
                    networkCard(.wifiOnly, icon: "wifi")
                    networkCard(.cellularOnly, icon: "antenna.radiowaves.left.and.right")
                    networkCard(.wifiAndCellular, icon: "globe")
                }
            }

            // Behavior Toggles
            settingsCard {
                Toggle(l.autoStartToggle, isOn: $settings.autoStartAfterAdd)
                    .font(.subheadline)
                Divider()
                Toggle(l.keepAwakeToggle, isOn: $settings.keepScreenAwake)
                    .font(.subheadline)
                Divider()
                Toggle(l.stopSeedToggle, isOn: $settings.stopSeedingOnComplete)
                    .font(.subheadline)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Right Column

    private var rightColumn: some View {
        VStack(spacing: 12) {
            // Folders
            settingsCard {
                folderRow(
                    title: l.defaultFolderTitle,
                    path: settings.downloadFolderLabel,
                    onChoose: { pickingDownloadFolder = true },
                    onReset: {
                        settings.downloadFolderBookmark = nil
                        settings.downloadFolderLabel = "MyTorrent / Downloads"
                    }
                )
                Divider()
                folderRow(
                    title: l.incompleteFolderTitle,
                    path: settings.incompleteFolderLabel,
                    onChoose: { pickingIncompleteFolder = true },
                    onReset: {
                        settings.incompleteFolderBookmark = nil
                        settings.incompleteFolderLabel = "MyTorrent / Incomplete"
                    }
                )
            }

            // Theme & Language
            settingsCard {
                Text(l.themeTitle).font(.subheadline.weight(.medium))
                HStack(spacing: 8) {
                    themeButton(.light, icon: "sun.max.fill")
                    themeButton(.dark, icon: "moon.fill")
                    themeButton(.system, icon: "circle.lefthalf.filled")
                }

                Divider()

                Text(l.languageTitle).font(.subheadline.weight(.medium))
                HStack(spacing: 8) {
                    ForEach(AppLanguage.allCases) { lang in
                        let selected = settings.language == lang
                        Button {
                            settings.language = lang
                        } label: {
                            Text(lang.displayName)
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(selected ? Color.accentColor : Color(uiColor: .systemBackground))
                                .foregroundStyle(selected ? .white : .primary)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Notifications (clean toggle only, no Test button, no crash-recovery badge)
            settingsCard {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l.notificationsTitle).font(.subheadline.weight(.medium))
                        Text(l.notificationsSub).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: $settings.notificationsEnabled)
                        .labelsHidden()
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Helpers

    private func settingsCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func networkCard(_ mode: NetworkMode, icon: String) -> some View {
        let selected = settings.networkMode == mode
        return Button {
            settings.networkMode = mode
        } label: {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.subheadline)
                Text(l.networkLabel(mode))
                    .font(.caption2.weight(.medium))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .padding(.horizontal, 4)
            .background(selected ? Color.accentColor : Color(uiColor: .systemBackground))
            .foregroundStyle(selected ? .white : .primary)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func themeButton(_ theme: AppTheme, icon: String) -> some View {
        let selected = settings.theme == theme
        return Button {
            settings.theme = theme
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                Text(l.themeLabel(theme))
            }
            .font(.caption.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(selected ? Color.accentColor : Color(uiColor: .systemBackground))
            .foregroundStyle(selected ? .white : .primary)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func folderRow(title: String, path: String, onChoose: @escaping () -> Void, onReset: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title).font(.subheadline.weight(.medium))
                Spacer()
                Button(l.resetFolder, action: onReset)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button(l.changeFolder, action: onChoose)
                    .font(.caption.weight(.semibold))
            }
            Text(path)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(uiColor: .systemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
    }
}
