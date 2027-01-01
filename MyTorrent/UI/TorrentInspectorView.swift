import SwiftUI

struct TorrentInspectorView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var engine: TorrentEngine

    let torrent: TorrentItem?
    @State private var showDeleteConfirm: Bool = false

    private var l: L10n { L10n(lang: settings.language) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let torrent {
                let canDeselectFile = engine.inspectedFiles.lazy.filter(\.included).prefix(2).count > 1
                // Header
                VStack(alignment: .leading, spacing: 4) {
                    Text(l.inspectorTitle.uppercased())
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(torrent.name)
                        .font(.headline)
                        .lineLimit(2)
                    if let err = torrent.errorMessage, !err.isEmpty {
                        Text(err)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                // 4 Horizontal Metrics in 1 Row
                HStack(spacing: 8) {
                    metricCard(title: l.metricProgress, value: "\(torrent.progressPercent)%", tint: statusColor(torrent.status))
                    metricCard(title: l.metricSpeed, value: torrent.status == .downloading ? String(format: "%.1f M/s", torrent.downloadSpeedMBps) : "0")
                    metricCard(title: l.metricPeers, value: "\(torrent.livePeers)/\(torrent.seenPeers)")
                    metricCard(title: l.metricEta, value: torrent.etaText)
                }

                // Files Checklist
                VStack(alignment: .leading, spacing: 6) {
                    Text(l.filesHeader(engine.inspectedFiles.count))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(engine.inspectedFiles) { file in
                                HStack(spacing: 8) {
                                    Button {
                                        engine.setFileIncluded(torrent: torrent, fileId: file.id, included: !file.included)
                                    } label: {
                                        Image(systemName: file.included ? "checkmark.square.fill" : "square")
                                            .foregroundStyle(file.included ? Color.accentColor : .secondary)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(engine.isUpdatingFiles || engine.exportingHashes.contains(torrent.infoHash) || (file.included && !canDeselectFile))

                                    Text(file.name)
                                        .font(.caption)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(ByteCountFormatter.string(fromByteCount: Int64(clamping: file.length), countStyle: .file))
                                        .font(.caption2)
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(Color(uiColor: .secondarySystemGroupedBackground))
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                        }
                    }
                }
                .frame(maxHeight: .infinity)

                Divider()

                // Bottom Action Row
                HStack(spacing: 10) {
                    if torrent.status != .completed {
                        Button {
                            engine.togglePause(torrent)
                        } label: {
                            Text((torrent.status == .downloading || torrent.status == .queued) ? l.pause : l.resume)
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(Color.accentColor)
                                .foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            engine.openCompletedFolder(for: torrent)
                        } label: {
                            Text(engine.exportingHashes.contains(torrent.infoHash)
                                 ? l.exporting : (engine.needsExportRetry(torrent) ? l.retryExport : l.openInFiles))
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(Color.accentColor)
                                .foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(engine.exportingHashes.contains(torrent.infoHash))
                    }

                    Button {
                        showDeleteConfirm = true
                    } label: {
                        Text(l.delete)
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(Color.red.opacity(0.12))
                            .foregroundStyle(.red)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(engine.exportingHashes.contains(torrent.infoHash))
                    .confirmationDialog(l.deleteConfirmTitle, isPresented: $showDeleteConfirm, titleVisibility: .visible) {
                        Button(l.deleteOnlyList) {
                            engine.deleteTorrent(torrent, deleteFiles: false)
                        }
                        if engine.canDeleteFiles(torrent) {
                            Button(l.deleteWithFiles, role: .destructive) {
                                engine.deleteTorrent(torrent, deleteFiles: true)
                            }
                        }
                        Button(l.cancel, role: .cancel) {}
                    }
                }
            } else {
                Spacer()
                Text(l.selectTorrentPrompt)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                Spacer()
            }
        }
        .task(id: torrent?.id) { engine.inspectFiles(for: torrent?.id) }
        .onDisappear { engine.inspectFiles(for: nil) }
        .padding(16)
        .background(Color(uiColor: .systemBackground))
    }

    private func metricCard(title: String, value: String, tint: Color = .primary) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func statusColor(_ status: TorrentStatus) -> Color {
        switch status {
        case .downloading: return .accentColor
        case .queued, .paused: return .orange
        case .completed: return .green
        case .error: return .red
        }
    }

}
