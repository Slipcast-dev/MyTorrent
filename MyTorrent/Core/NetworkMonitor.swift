import Foundation
import Network
import Combine

@MainActor
final class NetworkMonitor: ObservableObject {
    @Published private(set) var isWifi: Bool = true
    @Published private(set) var isCellular: Bool = false
    @Published private(set) var isConnected: Bool = true

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.mytorrent.networkmonitor")

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let wifi = path.usesInterfaceType(.wifi) || path.usesInterfaceType(.wiredEthernet)
            let cellular = path.usesInterfaceType(.cellular)
            let connected = path.status == .satisfied
            Task { @MainActor [weak self] in
                self?.isWifi = wifi
                self?.isCellular = cellular
                self?.isConnected = connected
            }
        }
        monitor.start(queue: queue)
    }

    deinit {
        monitor.cancel()
    }

    func isAllowed(for mode: NetworkMode) -> Bool {
        guard isConnected else { return false }
        switch mode {
        case .wifiOnly:
            return isWifi
        case .cellularOnly:
            return isCellular && !isWifi
        case .wifiAndCellular:
            return isWifi || isCellular
        }
    }
}
