import SwiftUI

struct RootAdaptiveView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        if horizontalSizeClass == .compact {
            MainMobileView()
        } else {
            MainHorizontalView()
        }
    }
}

@main
struct MyTorrentApp: App {
    @StateObject private var settings: AppSettings
    @StateObject private var networkMonitor: NetworkMonitor
    @StateObject private var engine: TorrentEngine
    @Environment(\.scenePhase) private var scenePhase
    @State private var externalImport: FolderAccess?

    init() {
        let s = AppSettings()
        let nm = NetworkMonitor()
        let eng = TorrentEngine(settings: s, networkMonitor: nm)
        _settings = StateObject(wrappedValue: s)
        _networkMonitor = StateObject(wrappedValue: nm)
        _engine = StateObject(wrappedValue: eng)
    }

    var body: some Scene {
        WindowGroup {
            RootAdaptiveView()
                .environmentObject(settings)
                .environmentObject(networkMonitor)
                .environmentObject(engine)
                .preferredColorScheme(settings.theme.colorScheme)
                .onAppear { applyWindowTheme(settings.theme) }
                .onChange(of: settings.theme) { _, newTheme in
                    applyWindowTheme(newTheme)
                }
                .onOpenURL { url in
                    handleIncomingURL(url)
                }
                .alert(settings.language == .ru ? "Добавить внешний торрент?" : "Import external torrent?",
                       isPresented: Binding(get: { externalImport != nil },
                                            set: { if !$0 { externalImport = nil } }),
                       presenting: externalImport) { access in
                    Button(settings.language == .ru ? "Добавить" : "Add") {
                        if access.url.scheme?.lowercased() == "magnet" {
                            engine.addMagnet(access.url.absoluteString)
                        } else {
                            engine.addTorrentFile(at: access.url)
                        }
                        externalImport = nil
                    }
                    Button(settings.language == .ru ? "Отмена" : "Cancel", role: .cancel) { externalImport = nil }
                } message: { _ in
                    Text(settings.language == .ru
                         ? "Приложение получит метаданные и может начать загрузку согласно настройкам."
                         : "The app will retrieve metadata and may start downloading according to your settings.")
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        engine.refreshFreeSpace()
                        engine.pollOnce()
                    }
                }
        }
    }

    private func applyWindowTheme(_ theme: AppTheme) {
        let style: UIUserInterfaceStyle
        switch theme {
        case .light: style = .light
        case .dark: style = .dark
        case .system: style = .unspecified
        }
        for scene in UIApplication.shared.connectedScenes {
            if let windowScene = scene as? UIWindowScene {
                for window in windowScene.windows {
                    window.overrideUserInterfaceStyle = style
                }
            }
        }
    }

    private func handleIncomingURL(_ url: URL) {
        guard externalImport == nil else { return }
        if url.scheme?.lowercased() == "magnet" {
            externalImport = FolderAccess(url: url)
        } else if url.isFileURL && url.pathExtension.lowercased() == "torrent" {
            externalImport = FolderAccess(url: url, scoped: url.startAccessingSecurityScopedResource())
        }
    }
}
