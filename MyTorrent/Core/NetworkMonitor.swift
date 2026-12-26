import Foundation
import Network
import Combine

struct NetworkInterfaces: Equatable {
    var wifi: String?
    var cellular: String?
    var preferred: String?

    func allowed(for mode: NetworkMode) -> String? {
        switch mode {
        case .wifiOnly: wifi
        case .cellularOnly: cellular
        case .wifiAndCellular: preferred
        }
    }
}

@MainActor
final class NetworkMonitor: ObservableObject {
    @Published private(set) var interfaces = NetworkInterfaces()

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.mytorrent.networkmonitor")

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            var interfaces = NetworkInterfaces()
            if path.status == .satisfied {
                for interface in path.availableInterfaces where path.usesInterfaceType(interface.type) {
                    switch interface.type {
                    case .wifi, .wiredEthernet:
                        if interfaces.wifi == nil { interfaces.wifi = interface.name }
                    case .cellular:
                        if interfaces.cellular == nil { interfaces.cellular = interface.name }
                    default: continue
                    }
                    if interfaces.preferred == nil { interfaces.preferred = interface.name }
                }
            }
            let snapshot = interfaces
            Task { @MainActor [weak self] in self?.interfaces = snapshot }
        }
        monitor.start(queue: queue)
    }

    deinit {
        monitor.cancel()
    }

    func isAllowed(for mode: NetworkMode) -> Bool {
        interfaces.allowed(for: mode) != nil
    }
}
