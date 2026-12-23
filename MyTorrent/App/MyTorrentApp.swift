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
        if url.scheme?.lowercased() == "magnet" {
            engine.addMagnet(url.absoluteString)
        } else if url.isFileURL || url.pathExtension.lowercased() == "torrent" {
            engine.addTorrentFile(at: url)
        }
    }
}
