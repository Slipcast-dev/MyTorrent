import SwiftUI
import UniformTypeIdentifiers

struct AddTorrentSheet: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var engine: TorrentEngine

    let onClose: () -> Void

    @State private var magnetText: String = ""
    @State private var showFileImporter: Bool = false

    private var l: L10n { L10n(lang: settings.language) }
    private var canDownload: Bool { !magnetText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Header
            HStack {
                Text(l.addTitle)
                    .font(.title3.weight(.semibold))
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .background(Color(uiColor: .secondarySystemGroupedBackground))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }

            // Magnet Input Field
            VStack(alignment: .leading, spacing: 8) {
                Text(l.addMagnetLabel)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)

                ZStack(alignment: .topLeading) {
                    TextEditor(text: $magnetText)
                        .font(.system(.subheadline, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .frame(height: 92)
                        .padding(8)
                        .background(Color(uiColor: .secondarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color.primary.opacity(0.1), lineWidth: 1)
                        )

                    if magnetText.isEmpty {
                        Text("magnet:?xt=urn:btih:...")
                            .font(.system(.subheadline, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 16)
                            .allowsHitTesting(false)
                    }
                }
            }

            // Quick Action Buttons (Paste + Choose .torrent)
            HStack(spacing: 10) {
                Button {
                    if let clip = UIPasteboard.general.string {
                        magnetText = clip
                    }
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

            // Auto-start Hint
            HStack(spacing: 8) {
                Image(systemName: settings.autoStartAfterAdd ? "checkmark.circle.fill" : "pause.circle.fill")
                    .foregroundStyle(settings.autoStartAfterAdd ? .green : .orange)
                Text(settings.autoStartAfterAdd ? l.autoStartOnHint : l.autoStartOffHint)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Divider()

            // Primary Action Row (single Cancel + Download)
            HStack(spacing: 10) {
                Button(action: onClose) {
                    Text(l.cancel)
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Color(uiColor: .secondarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    engine.addMagnet(magnetText)
                    onClose()
                } label: {
                    Text(l.downloadAction)
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(canDownload ? Color.accentColor : Color.secondary.opacity(0.25))
                        .foregroundStyle(canDownload ? .white : .secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!canDownload)
            }
        }
        .padding(22)
        .frame(width: 500)
        .background(Color(uiColor: .systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.22), radius: 28, y: 12)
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
                onClose()
            }
        }
    }
}
