import SwiftUI

struct TorrentRowView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var engine: TorrentEngine

    let item: TorrentItem
    let isSelected: Bool

    private var l: L10n { L10n(lang: settings.language) }

    private var accentColor: Color {
        switch item.status {
        case .downloading: return .accentColor
        case .queued, .paused: return .orange
        case .completed: return .green
        case .error: return .red
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(item.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Spacer()
                    Text("\(item.progressPercent)%")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(accentColor)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.secondary.opacity(0.2))
                        Capsule()
                            .fill(accentColor)
                            .frame(width: max(0, geo.size.width * item.progressFraction))
                    }
                }
                .frame(height: 5)

                HStack {
                    Text("\(formatBytes(item.progressBytes)) / \(formatBytes(item.totalBytes))")
                    Spacer()
                    if item.status == .downloading {
                        Text(String(format: "↓ %.1f MB/s · %@", item.downloadSpeedMBps, item.etaText))
                    } else {
                        Text(l.statusLabel(item.status))
                            .foregroundStyle(accentColor)
                    }
                }
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
            }

            Button {
                if item.status != .completed {
                    engine.togglePause(item)
                }
            } label: {
                Image(systemName: actionIcon)
                    .font(.caption.weight(.bold))
                    .frame(width: 30, height: 30)
                    .background(Color(uiColor: .secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(isSelected ? Color(uiColor: .systemBackground) : Color.clear)
        .overlay(alignment: .leading) {
            if isSelected {
                Rectangle()
                    .fill(Color.accentColor)
                    .frame(width: 3)
            }
        }
    }

    private var actionIcon: String {
        switch item.status {
        case .downloading, .queued: return "pause.fill"
        case .paused, .error: return "play.fill"
        case .completed: return "checkmark"
        }
    }

    private func formatBytes(_ bytes: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .file)
    }
}
