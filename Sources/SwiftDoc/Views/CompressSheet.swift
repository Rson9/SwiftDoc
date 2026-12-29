import SwiftUI
import AppKit
import PDFKit
import UniformTypeIdentifiers
import SwiftDocCore

/// Full-canvas Compress workspace: live image/PDF preview on the left, clean compression ratio control on the right.
struct CompressSheet: View {
    @Bindable var store: WorkspaceStore

    @State private var targetURL: URL?
    @State private var targetKind: DocumentKind?
    @State private var qualityPercent: Double = 65
    @State private var isRunning: Bool = false

    var body: some View {
        HStack(spacing: 0) {
            // Left: Full-canvas preview
            ZStack {
                AppTheme.windowBg

                if let url = targetURL, let kind = targetKind {
                    if kind == .image, let img = ThumbnailCache.shared.thumbnail(for: url, maxPixelSize: 1600) {
                        Image(nsImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .padding(36)
                            .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
                    } else if kind == .pdf, let pdfDoc = PDFDocument(url: url), let page = pdfDoc.page(at: 0) {
                        let thumb = page.thumbnail(of: CGSize(width: 900, height: 1200), for: .mediaBox)
                        Image(nsImage: thumb)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .padding(36)
                            .shadow(color: .black.opacity(0.10), radius: 10, y: 3)
                    }
                } else {
                    Button {
                        pickFile()
                    } label: {
                        VStack(spacing: 8) {
                            Image(systemName: "arrow.down.right.and.arrow.up.left")
                                .font(.system(size: 24, weight: .ultraLight))
                                .foregroundStyle(AppTheme.tertiaryText)
                            Text(L10n.t("Click or drop PDF / Image here", "点击或拖入 PDF / 图片"))
                                .font(.system(size: 13))
                                .foregroundStyle(AppTheme.secondaryText)
                        }
                        .frame(width: 280, height: 180)
                        .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(AppTheme.border, style: StrokeStyle(lineWidth: 1, dash: [6]))
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HairlineDivider(vertical: true)

            // Right: Clean Inspector Panel
            VStack(spacing: 0) {
                HStack {
                    Text(L10n.t("Compress", "文件压缩"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                    Spacer()
                    EditorBarButton(L10n.t("Choose", "选择文件"), systemImage: "folder") {
                        pickFile()
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(AppTheme.sidebarBg)

                HairlineDivider()

                VStack(alignment: .leading, spacing: 16) {
                    if let url = targetURL, let kind = targetKind {
                        Button {
                            pickFile()
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: AppTheme.iconName(for: kind))
                                    .font(.system(size: 14))
                                    .foregroundStyle(AppTheme.secondaryText)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(url.lastPathComponent)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(AppTheme.primaryText)
                                        .lineLimit(1)
                                    Text("\(AppTheme.shortTag(for: kind)) · \(AppTheme.formattedFileSize(url: url))")
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(AppTheme.secondaryText)
                                }
                                Spacer()
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity)
                            .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .stroke(AppTheme.border, lineWidth: 1)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(L10n.t("Compression Ratio", "压缩比"))
                                .font(.system(size: 11.5))
                                .foregroundStyle(AppTheme.secondaryText)
                            Spacer()
                            Text("\(Int(qualityPercent))%")
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(AppTheme.primaryText)
                        }
                        Slider(value: $qualityPercent, in: 10...95, step: 5)
                            .tint(AppTheme.accent)
                    }

                    Spacer()

                    Button {
                        runCompression()
                    } label: {
                        HStack(spacing: 6) {
                            if isRunning {
                                ProgressView().controlSize(.small)
                            }
                            Text(L10n.t("Export", "导出"))
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundStyle(AppTheme.paperBg)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(targetURL == nil || isRunning)
                    .opacity((targetURL == nil || isRunning) ? 0.4 : 1.0)
                }
                .padding(12)
                .background(AppTheme.sidebarBg)
            }
            .frame(width: 288)
        }
        .onAppear {
            if let doc = store.selectedDocument, (doc.kind == .pdf || doc.kind == .image) {
                targetURL = doc.url
                targetKind = doc.kind
            }
        }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            handleDrop(providers: providers)
        }
    }

    private func pickFile() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.pdf, .image]
        if panel.runModal() == .OK, let url = panel.url,
           let kind = WorkspaceDocument.detectKind(for: url),
           (kind == .pdf || kind == .image) {
            targetURL = url
            targetKind = kind
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            let url: URL?
            if let data = item as? Data {
                url = URL(dataRepresentation: data, relativeTo: nil)
            } else {
                url = item as? URL
            }
            guard let url, let kind = WorkspaceDocument.detectKind(for: url),
                  (kind == .pdf || kind == .image) else { return }
            Task { @MainActor in
                targetURL = url
                targetKind = kind
            }
        }
        return true
    }

    private func runCompression() {
        guard let srcURL = targetURL, let kind = targetKind else { return }

        let savePanel = NSSavePanel()
        let base = (srcURL.lastPathComponent as NSString).deletingPathExtension
        if kind == .pdf {
            savePanel.allowedContentTypes = [.pdf]
            savePanel.nameFieldStringValue = "\(base)_compressed.pdf"
        } else {
            savePanel.allowedContentTypes = [.jpeg]
            savePanel.nameFieldStringValue = "\(base)_compressed.jpg"
        }
        guard savePanel.runModal() == .OK, let outURL = savePanel.url else { return }

        isRunning = true
        let q = CGFloat(qualityPercent / 100.0)
        let pdfScale: CGFloat = 1.0 + q

        Task {
            defer { isRunning = false }
            do {
                let (before, after): (Int64, Int64) = try await Task.detached(priority: .userInitiated) {
                    if kind == .pdf {
                        return try PDFAndImageService.compressPDF(
                            sourceURL: srcURL,
                            outputURL: outURL,
                            scale: pdfScale,
                            jpegQuality: q
                        )
                    } else {
                        return try PDFAndImageService.compressImage(
                            sourceURL: srcURL,
                            outputURL: outURL,
                            maxWidth: nil,
                            jpegQuality: q
                        )
                    }
                }.value

                let beforeStr = ByteCountFormatter.string(fromByteCount: before, countStyle: .file)
                let afterStr = ByteCountFormatter.string(fromByteCount: after, countStyle: .file)
                let pct = before > 0 ? Int(((Double(before - after) / Double(before)) * 100).rounded()) : 0
                let deltaStr = pct >= 0 ? "-\(pct)%" : "+\(-pct)%"

                store.activeTool = nil
                store.addFiles(urls: [outURL])
                store.statusMessage = "\(beforeStr) → \(afterStr) (\(deltaStr))"
            } catch {
                store.statusMessage = L10n.t("Compress failed: \(error.localizedDescription)", "压缩失败：\(error.localizedDescription)")
            }
        }
    }
}
