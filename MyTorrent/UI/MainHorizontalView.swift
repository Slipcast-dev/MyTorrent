import SwiftUI

struct MainHorizontalView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var engine: TorrentEngine

    @State private var selectedFilter: TorrentFilter = .all
    @State private var searchText: String = ""
    @State private var selectedTorrentId: Int?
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

    private var selectedTorrent: TorrentItem? {
        if let id = selectedTorrentId, let found = engine.torrents.first(where: { $0.id == id }) {
            return found
        }
        return filteredTorrents.first
    }

    var body: some View {
        VStack(spacing: 0) {
            topAppBar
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
                HStack(spacing: 8) {
                    Image(systemName: "wifi.exclamationmark")
                    Text(l.networkBlockedBanner)
                        .font(.caption.weight(.medium))
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(Color.orange.opacity(0.16))
                .foregroundStyle(.orange)
            }

            // Strict 2-Column Horizontal Workspace (Left 58% | Right 42%)
            GeometryReader { geo in
                HStack(spacing: 0) {
                    torrentListColumn
                        .frame(width: max(0, geo.size.width - 1) * 0.58)
                    Divider()
                    TorrentInspectorView(torrent: selectedTorrent)
                        .frame(width: max(0, geo.size.width - 1) * 0.42)
                }
            }

            Divider()
            bottomFooterBar
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .overlay {
            if showAddSheet || showSettingsSheet {
                ZStack {
                    Color.black.opacity(0.35)
                        .ignoresSafeArea()
                        .onTapGesture {
                            withAnimation(.easeOut(duration: 0.18)) {
                                showAddSheet = false
                                showSettingsSheet = false
                            }
                        }

                    if showAddSheet {
                        AddTorrentSheet {
                            withAnimation(.easeOut(duration: 0.18)) {
                                showAddSheet = false
                            }
                        }
                        .environmentObject(settings)
                        .environmentObject(engine)
                        .transition(.scale(scale: 0.96).combined(with: .opacity))
                    } else if showSettingsSheet {
                        SettingsSheetView {
                            withAnimation(.easeOut(duration: 0.18)) {
                                showSettingsSheet = false
                            }
                        }
                        .environmentObject(settings)
                        .environmentObject(engine)
                        .transition(.scale(scale: 0.96).combined(with: .opacity))
                    }
                }
                .animation(.easeOut(duration: 0.18), value: showAddSheet)
                .animation(.easeOut(duration: 0.18), value: showSettingsSheet)
            }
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

    // MARK: - Top Bar

    private var topAppBar: some View {
        HStack(spacing: 14) {
            HStack(spacing: 9) {
                BrandLogoView(size: 30)
                Text(l.appName)
                    .font(.headline.weight(.semibold))
            }

            // Horizontal Segmented Filter Bar
            HStack(spacing: 4) {
                filterPill(.all, title: l.tabAll, count: engine.torrents.count)
                filterPill(.active, title: l.tabActive, count: engine.torrents.filter { $0.status == .downloading || $0.status == .queued }.count)
                filterPill(.completed, title: l.tabCompleted, count: engine.torrents.filter { $0.status == .completed }.count)
                filterPill(.paused, title: l.tabPaused, count: engine.torrents.filter { $0.status == .paused || $0.status == .error }.count)
            }
            .padding(4)
            .background(Color(uiColor: .secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            Spacer(minLength: 8)

            // Search Field
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField(l.searchPlaceholder, text: $searchText)
                    .font(.subheadline)
                    .textFieldStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(width: 170)
            .background(Color(uiColor: .secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            let hasActive = engine.torrents.contains { $0.status == .downloading || $0.status == .queued }
            Button {
                engine.pauseOrResumeAll()
            } label: {
                Text(hasActive ? l.pauseAll : l.resumeAll)
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color(uiColor: .secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)

            Button {
                showAddSheet = true
            } label: {
                Label(l.addButton, systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.accentColor)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)

            Button {
                showSettingsSheet = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.subheadline)
                    .frame(width: 32, height: 32)
                    .background(Color(uiColor: .secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(uiColor: .systemBackground))
    }

    private func filterPill(_ filter: TorrentFilter, title: String, count: Int) -> some View {
        let isSelected = selectedFilter == filter
        return Button {
            selectedFilter = filter
        } label: {
            HStack(spacing: 5) {
                Text(title)
                Text("\(count)")
                    .monospacedDigit()
                    .opacity(0.8)
            }
            .font(.caption.weight(isSelected ? .semibold : .regular))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(isSelected ? Color.accentColor : Color.clear)
            .foregroundStyle(isSelected ? Color.white : Color.secondary)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Left Column (Torrent List)

    private var torrentListColumn: some View {
        VStack(spacing: 0) {
            HStack {
                Text(l.torrentsHeader)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(l.itemsCount(filteredTorrents.count))
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(Color(uiColor: .secondarySystemGroupedBackground).opacity(0.6))

            Divider()

            if filteredTorrents.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 36))
                        .foregroundStyle(.secondary)
                    Text(l.emptyListTitle)
                        .font(.headline)
                    Text(l.emptyListHint)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 320)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(filteredTorrents) { item in
                            TorrentRowView(
                                item: item,
                                isSelected: selectedTorrent?.id == item.id
                            )
                            .contentShape(Rectangle())
                            .onTapGesture {
                                selectedTorrentId = item.id
                            }
                            Divider()
                        }
                    }
                }
            }
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }

    // MARK: - Bottom Status Footer

    private var bottomFooterBar: some View {
        HStack(spacing: 20) {
            HStack(spacing: 18) {
                Text(String(format: "↓ %.1f MB/s", engine.totalDownloadSpeedMBps))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                Text(String(format: "↑ %.1f MB/s", engine.totalUploadSpeedMBps))
                    .font(.body)
                    .foregroundStyle(.secondary)
                Text(l.activeCounter(engine.activeDownloadCount, max: settings.maxConcurrentDownloads))
                    .font(.body)
                    .foregroundStyle(.secondary)
                if settings.keepScreenAwake && engine.activeDownloadCount > 0 {
                    Label(l.screenAwakeBadge, systemImage: "sun.max.fill")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.blue)
                }
            }
            .monospacedDigit()

            Spacer()

            HStack(spacing: 18) {
                Text(settings.downloadFolderLabel)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(l.freeSpace(engine.freeSpaceText))
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            }
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, minHeight: 50, alignment: .center)
        .background(Color(uiColor: .systemBackground).ignoresSafeArea(edges: .bottom))
    }
}
