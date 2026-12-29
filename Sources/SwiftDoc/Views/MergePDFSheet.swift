import SwiftUI
import AppKit
import PDFKit
import UniformTypeIdentifiers
import SwiftDocCore

/// Full-canvas Merge PDFs workspace: continuous cover-page preview on the left, reorderable PDF list on the right.
struct MergePDFSheet: View {
    @Bindable var store: WorkspaceStore

    struct PDFEntry: Identifiable, Hashable {
        let id = UUID()
        let url: URL
        let name: String
        let pageCount: Int
    }

    @State private var entries: [PDFEntry] = []
    @State private var selectedEntryID: UUID?

    private var selectedEntry: PDFEntry? {
        if let id = selectedEntryID, let found = entries.first(where: { $0.id == id }) {
            return found
        }
        return entries.first
    }

    private var totalPages: Int {
        entries.reduce(0) { $0 + $1.pageCount }
    }

    var body: some View {
        HStack(spacing: 0) {
            // Left: Continuous scrollable preview of each PDF's first page in merge order
            ZStack {
                AppTheme.windowBg

                if entries.isEmpty {
                    Button {
                        pickPDFs()
                    } label: {
                        VStack(spacing: 8) {
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 26, weight: .ultraLight))
                                .foregroundStyle(AppTheme.tertiaryText)
                            Text(L10n.t("Click or drop PDF files here", "点击或拖入 PDF 文件"))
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
                } else {
                    GeometryReader { geo in
                        let maxW = max(240, min(geo.size.width - 72, 620))
                        let maxH = max(240, geo.size.height - 110)

                        ScrollViewReader { proxy in
                            ScrollView(.vertical) {
                                LazyVStack(spacing: 24) {
                                    ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                                        let isSelected = selectedEntry?.id == entry.id
                                        VStack(spacing: 8) {
                                            if let cover = pdfCoverImage(for: entry.url, maxPixelSize: 1200) {
                                                Image(nsImage: cover)
                                                    .resizable()
                                                    .aspectRatio(contentMode: .fit)
                                                    .frame(maxWidth: maxW, maxHeight: maxH)
                                                    .background(Color.white)
                                                    .shadow(color: .black.opacity(0.10), radius: 10, y: 3)
                                                    .overlay(
                                                        Rectangle()
                                                            .stroke(isSelected ? AppTheme.accent.opacity(0.45) : Color.clear, lineWidth: 1.5)
                                                    )
                                            }

                                            HStack(spacing: 6) {
                                                Text("\(index + 1).")
                                                    .font(.system(size: 11, design: .monospaced))
                                                    .foregroundStyle(AppTheme.tertiaryText)
                                                Text(entry.name)
                                                    .font(.system(size: 11.5, weight: isSelected ? .medium : .regular))
                                                    .foregroundStyle(isSelected ? AppTheme.primaryText : AppTheme.secondaryText)
                                                    .lineLimit(1)
                                                Text("(\(entry.pageCount)P)")
                                                    .font(.system(size: 10.5, design: .monospaced))
                                                    .foregroundStyle(AppTheme.tertiaryText)
                                            }
                                        }
                                        .id(entry.id)
                                        .contentShape(Rectangle())
                                        .onTapGesture {
                                            selectedEntryID = entry.id
                                        }
                                    }
                                }
                                .padding(.vertical, 28)
                                .frame(maxWidth: .infinity)
                            }
                            .onChange(of: selectedEntryID) { _, newID in
                                if let newID {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        proxy.scrollTo(newID, anchor: .center)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HairlineDivider(vertical: true)

            // Right: Clean Inspector Panel
            VStack(spacing: 0) {
                HStack {
                    Text(L10n.t("Merge Order", "合并顺序"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                    Text("\(entries.count)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(AppTheme.secondaryText)
                    Spacer()
                    EditorBarButton(L10n.t("Add", "添加"), systemImage: "plus") {
                        pickPDFs()
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(AppTheme.sidebarBg)

                HairlineDivider()

                if entries.isEmpty {
                    VStack {
                        Text(L10n.t("Add at least 2 PDFs", "请添加至少 2 个 PDF"))
                            .font(.system(size: 12))
                            .foregroundStyle(AppTheme.tertiaryText)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(AppTheme.windowBg)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(entries.enumerated()), id: \.element.id) { index, item in
                                let isSelected = selectedEntry?.id == item.id
                                HStack(spacing: 8) {
                                    Text("\(index + 1)")
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(AppTheme.tertiaryText)
                                        .frame(width: 16, alignment: .trailing)

                                    if let thumb = pdfCoverImage(for: item.url, maxPixelSize: 96) {
                                        Image(nsImage: thumb)
                                            .resizable()
                                            .aspectRatio(contentMode: .fill)
                                            .frame(width: 34, height: 44)
                                            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                                    .stroke(AppTheme.border, lineWidth: 0.8)
                                            )
                                    }

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.name)
                                            .font(.system(size: 11.5, weight: isSelected ? .medium : .regular))
                                            .foregroundStyle(AppTheme.primaryText)
                                            .lineLimit(1)
                                        Text(L10n.t("\(item.pageCount) pages", "\(item.pageCount) 页"))
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(AppTheme.tertiaryText)
                                    }

                                    Spacer(minLength: 2)

                                    HStack(spacing: 1) {
                                        Button {
                                            moveItem(from: index, offset: -1)
                                        } label: {
                                            Image(systemName: "chevron.up")
                                                .font(.system(size: 9.5))
                                                .foregroundStyle(index == 0 ? AppTheme.tertiaryText.opacity(0.35) : AppTheme.secondaryText)
                                                .frame(width: 18, height: 18)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(index == 0)

                                        Button {
                                            moveItem(from: index, offset: 1)
                                        } label: {
                                            Image(systemName: "chevron.down")
                                                .font(.system(size: 9.5))
                                                .foregroundStyle(index == entries.count - 1 ? AppTheme.tertiaryText.opacity(0.35) : AppTheme.secondaryText)
                                                .frame(width: 18, height: 18)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(index == entries.count - 1)

                                        Button {
                                            entries.remove(at: index)
                                        } label: {
                                            Image(systemName: "xmark")
                                                .font(.system(size: 9.5))
                                                .foregroundStyle(AppTheme.tertiaryText)
                                                .frame(width: 18, height: 18)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(
                                    isSelected ? AppTheme.activeSelection : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                                )
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    selectedEntryID = item.id
                                }
                            }
                        }
                        .padding(8)
                    }
                    .background(AppTheme.windowBg)
                }

                HairlineDivider()

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(L10n.t("Total Pages", "合并后总页数"))
                            .font(.system(size: 11))
                            .foregroundStyle(AppTheme.secondaryText)
                        Spacer()
                        Text("\(totalPages)")
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(AppTheme.primaryText)
                    }

                    Button {
                        exportMergedPDF()
                    } label: {
                        Text(L10n.t("Merge & Export", "合并导出"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(AppTheme.paperBg)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(entries.count < 2)
                    .opacity(entries.count < 2 ? 0.4 : 1.0)
                }
                .padding(12)
                .background(AppTheme.sidebarBg)
            }
            .frame(width: 288)
        }
        .onAppear {
            entries = store.pdfDocuments.map { doc in
                let count = store.pdfDocument(for: doc.id)?.pageCount ?? (PDFDocument(url: doc.url)?.pageCount ?? 0)
                return PDFEntry(url: doc.url, name: doc.name, pageCount: count)
            }
            selectedEntryID = entries.first?.id
        }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            handleDrop(providers: providers)
        }
        .onKeyPress(.upArrow) {
            stepSelection(delta: -1)
            return .handled
        }
        .onKeyPress(.downArrow) {
            stepSelection(delta: 1)
            return .handled
        }
    }

    private func pdfCoverImage(for url: URL, maxPixelSize: Int) -> NSImage? {
        ThumbnailCache.shared.pdfCoverThumbnail(for: url, maxPixelSize: maxPixelSize)
    }

    private func pickPDFs() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.pdf]
        if panel.runModal() == .OK {
            for url in panel.urls {
                let count = PDFDocument(url: url)?.pageCount ?? 0
                let entry = PDFEntry(url: url, name: url.lastPathComponent, pageCount: count)
                entries.append(entry)
                if selectedEntryID == nil { selectedEntryID = entry.id }
            }
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        var matched = false
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            matched = true
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let url: URL?
                if let data = item as? Data {
                    url = URL(dataRepresentation: data, relativeTo: nil)
                } else {
                    url = item as? URL
                }
                guard let url, WorkspaceDocument.detectKind(for: url) == .pdf else { return }
                let count = PDFDocument(url: url)?.pageCount ?? 0
                Task { @MainActor in
                    let entry = PDFEntry(url: url, name: url.lastPathComponent, pageCount: count)
                    entries.append(entry)
                    if selectedEntryID == nil { selectedEntryID = entry.id }
                }
            }
        }
        return matched
    }

    private func stepSelection(delta: Int) {
        guard !entries.isEmpty else { return }
        let currentIdx = entries.firstIndex(where: { $0.id == selectedEntry?.id }) ?? 0
        let nextIdx = min(max(0, currentIdx + delta), entries.count - 1)
        selectedEntryID = entries[nextIdx].id
    }

    private func moveItem(from index: Int, offset: Int) {
        let target = index + offset
        guard target >= 0 && target < entries.count else { return }
        entries.swapAt(index, target)
    }

    private func exportMergedPDF() {
        guard entries.count >= 2 else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = L10n.t("Merged_\(entries.count).pdf", "合并文档_\(entries.count)份.pdf")
        guard panel.runModal() == .OK, let outputURL = panel.url else { return }

        do {
            try PDFAndImageService.mergePDFs(urls: entries.map(\.url), outputURL: outputURL)
            store.activeTool = nil
            store.addFiles(urls: [outputURL])
            store.statusMessage = L10n.t("Merged \(entries.count) PDFs (\(totalPages) pages)", "已合并 \(entries.count) 个 PDF（共 \(totalPages) 页）")
        } catch {
            store.statusMessage = L10n.t("Merge failed: \(error.localizedDescription)", "合并失败：\(error.localizedDescription)")
        }
    }
}
