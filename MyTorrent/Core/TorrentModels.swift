import Foundation

enum TorrentStatus: String, Codable, Equatable {
    case downloading
    case queued
    case paused
    case completed
    case error
}

enum TorrentFilter: String, CaseIterable, Identifiable {
    case all
    case active
    case completed
    case paused
    var id: String { rawValue }
}

struct TorrentFileItem: Identifiable, Equatable {
    let id: Int
    let name: String
    let length: UInt64
    let progressBytes: UInt64
    var included: Bool

    var progressFraction: Double {
        guard length > 0 else { return included ? 1.0 : 0.0 }
        return min(1.0, Double(progressBytes) / Double(length))
    }
}

struct TorrentItem: Identifiable, Equatable {
    let id: Int
    let infoHash: String
    let name: String
    let status: TorrentStatus
    let progressBytes: UInt64
    let totalBytes: UInt64
    let downloadSpeedMBps: Double
    let uploadSpeedMBps: Double
    let livePeers: Int
    let seenPeers: Int
    let etaText: String
    let outputFolder: String
    let errorMessage: String?
    let files: [TorrentFileItem]

    var progressFraction: Double {
        guard totalBytes > 0 else { return status == .completed ? 1.0 : 0.0 }
        return min(1.0, Double(progressBytes) / Double(totalBytes))
    }

    var progressPercent: Int {
        Int((progressFraction * 100.0).rounded())
    }
}
