import SwiftUI
import AppKit
import UniformTypeIdentifiers
import SwiftDocCore

/// Full-canvas Images-to-PDF workspace: large live page preview on the left, clean controls on the right.
struct ImageToPDFSheet: View {
    @Bindable var store: WorkspaceStore

    struct ImageEntry: Identifiable, Hashable {
        let id = UUID()
        let url: URL
        let name: String
        let rotationDegrees: Int
    }

    @State private var entries: [ImageEntry] = []
    @State private var selectedEntryID: UUID?

    private var selectedEntry: ImageEntry? {
        if let id = selectedEntryID, let found = entries.first(where: { $0.id == id }) {
            return found
        }
        return entries.first
    }

    var body: some View {
        HStack(spacing: 0) {
            // Left: Continuous multi-page scrollable PDF preview canvas
            ZStack {
                AppTheme.windowBg

                if entries.isEmpty {
                    Button {
                        pickImages()
                    } label: {
                        VStack(spacing: 8) {
                            Image(systemName: "photo.on.rectangle")
                                .font(.system(size: 28, weight: .ultraLight))
                                .foregroundStyle(AppTheme.tertiaryText)
                            Text(L10n.t("Click or drop images here", "点击或拖入图片"))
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
                        let availW = max(240, min(geo.size.width - 72, 680))
                        let availH = max(240, geo.size.height - 96)

                        ScrollViewReader { proxy in
                            ScrollView(.vertical) {
                                LazyVStack(spacing: 24) {
                                    ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                                        let isSelected = selectedEntry?.id == entry.id
                                        VStack(spacing: 8) {
                                            if let img = ThumbnailCache.shared.thumbnail(
                                                for: entry.url,
                                                rotationDegrees: entry.rotationDegrees,
                                                maxPixelSize: 1600
                                            ) {
                                                let pageAspect = previewPageAspect(for: img.size)
                                                let boxSize = fittedSize(
                                                    aspect: pageAspect,
                                                    within: CGSize(width: availW, height: availH)
                                                )
                                                let marginRatio = store.imageToPDFOptions.preset == .fitImage
                                                    ? 0
                                                    : (store.imageToPDFOptions.marginPoints / 595.0)
                                                let pad = boxSize.width * marginRatio

                                                ZStack {
                                                    Color.white
                                                        .shadow(color: .black.opacity(0.10), radius: 10, y: 3)

                                                    Image(nsImage: img)
                                                        .resizable()
                                                        .aspectRatio(contentMode: .fit)
                                                        .padding(pad)
                                                }
                                                .frame(width: boxSize.width, height: boxSize.height)
                                                .overlay(
                                                    Rectangle()
                                                        .stroke(isSelected ? AppTheme.accent.opacity(0.45) : Color.clear, lineWidth: 1.5)
                                                )
                                            }

                                            Text("\(index + 1) / \(entries.count)")
                                                .font(.system(size: 11, design: .monospaced))
                                                .foregroundStyle(isSelected ? AppTheme.primaryText : AppTheme.tertiaryText)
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
                    Text(L10n.t("Pages", "页面顺序"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                    Text("\(entries.count)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(AppTheme.secondaryText)
                    Spacer()
                    EditorBarButton(L10n.t("Add", "添加"), systemImage: "plus") {
                        pickImages()
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(AppTheme.sidebarBg)

                HairlineDivider()

                // Image list with thumbnails (click to preview large on left)
                if entries.isEmpty {
                    VStack {
                        Text(L10n.t("No images added", "暂未添加图片"))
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

                                    if let thumb = ThumbnailCache.shared.thumbnail(for: item.url, rotationDegrees: item.rotationDegrees) {
                                        Image(nsImage: thumb)
                                            .resizable()
                                            .aspectRatio(contentMode: .fill)
                                            .frame(width: 44, height: 34)
                                            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                                    .stroke(AppTheme.border, lineWidth: 0.8)
                                            )
                                    }

                                    Text(item.name)
                                        .font(.system(size: 11.5, weight: isSelected ? .medium : .regular))
                                        .foregroundStyle(AppTheme.primaryText)
                                        .lineLimit(1)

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

                // Export Settings
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(L10n.t("Paper Size", "纸张"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(AppTheme.secondaryText)
                        HStack(spacing: 2) {
                            ForEach(PDFPagePreset.allCases) { preset in
                                let active = store.imageToPDFOptions.preset == preset
                                Button {
                                    store.imageToPDFOptions.preset = preset
                                } label: {
                                    Text(preset.displayName)
                                        .font(.system(size: 11, weight: active ? .medium : .regular))
                                        .foregroundStyle(active ? AppTheme.primaryText : AppTheme.secondaryText)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 6)
                                        .background(
                                            active ? AppTheme.activeSelection : Color.clear,
                                            in: RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        )
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(2)
                        .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .stroke(AppTheme.border, lineWidth: 1)
                        )
                    }

                    if store.imageToPDFOptions.preset != .fitImage {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(L10n.t("Orientation", "方向"))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(AppTheme.secondaryText)
                            HStack(spacing: 2) {
                                ForEach(PDFOrientation.allCases) { orient in
                                    let active = store.imageToPDFOptions.orientation == orient
                                    Button {
                                        store.imageToPDFOptions.orientation = orient
                                    } label: {
                                        Text(orient.displayName)
                                            .font(.system(size: 11, weight: active ? .medium : .regular))
                                            .foregroundStyle(active ? AppTheme.primaryText : AppTheme.secondaryText)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 6)
                                            .background(
                                                active ? AppTheme.activeSelection : Color.clear,
                                                in: RoundedRectangle(cornerRadius: 3, style: .continuous)
                                            )
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(2)
                            .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .stroke(AppTheme.border, lineWidth: 1)
                            )
                        }

                        HStack {
                            Text(L10n.t("Margin", "边距"))
                                .font(.system(size: 11))
                                .foregroundStyle(AppTheme.secondaryText)
                            Slider(value: $store.imageToPDFOptions.marginPoints, in: 0...72, step: 4)
                                .tint(AppTheme.accent)
                            Text("\(Int(store.imageToPDFOptions.marginPoints))pt")
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(AppTheme.secondaryText)
                                .frame(width: 32, alignment: .trailing)
                        }
                    }

                    HStack {
                        Text(L10n.t("Quality", "质量"))
                            .font(.system(size: 11))
                            .foregroundStyle(AppTheme.secondaryText)
                        Slider(value: $store.imageToPDFOptions.jpegQuality, in: 0.4...1.0, step: 0.05)
                            .tint(AppTheme.accent)
                        Text("\(Int(store.imageToPDFOptions.jpegQuality * 100))%")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(AppTheme.secondaryText)
                            .frame(width: 32, alignment: .trailing)
                    }

                    Button {
                        exportPDF()
                    } label: {
                        Text(L10n.t("Export PDF", "导出 PDF"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(AppTheme.paperBg)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(entries.isEmpty)
                    .opacity(entries.isEmpty ? 0.4 : 1.0)
                    .padding(.top, 4)
                }
                .padding(12)
                .background(AppTheme.sidebarBg)
            }
            .frame(width: 288)
        }
        .onAppear {
            entries = store.imageDocuments.map {
                ImageEntry(url: $0.url, name: $0.name, rotationDegrees: $0.rotationDegrees)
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

    private func stepSelection(delta: Int) {
        guard !entries.isEmpty else { return }
        let currentIdx = entries.firstIndex(where: { $0.id == selectedEntry?.id }) ?? 0
        let nextIdx = min(max(0, currentIdx + delta), entries.count - 1)
        selectedEntryID = entries[nextIdx].id
    }

    private func previewPageAspect(for imgSize: CGSize) -> CGFloat {
        guard let base = store.imageToPDFOptions.preset.pointSize else {
            return max(imgSize.width, 1) / max(imgSize.height, 1)
        }
        let isLandscapeImg = imgSize.width > imgSize.height
        switch store.imageToPDFOptions.orientation {
        case .auto:
            return isLandscapeImg ? (max(base.width, base.height) / min(base.width, base.height))
                                  : (min(base.width, base.height) / max(base.width, base.height))
        case .portrait:
            return min(base.width, base.height) / max(base.width, base.height)
        case .landscape:
            return max(base.width, base.height) / min(base.width, base.height)
        }
    }

    private func fittedSize(aspect: CGFloat, within container: CGSize) -> CGSize {
        let containerAspect = container.width / max(container.height, 1)
        if aspect > containerAspect {
            return CGSize(width: container.width, height: container.width / max(aspect, 0.01))
        } else {
            return CGSize(width: container.height * aspect, height: container.height)
        }
    }

    private func pickImages() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image]
        if panel.runModal() == .OK {
            for url in panel.urls {
                let entry = ImageEntry(url: url, name: url.lastPathComponent, rotationDegrees: 0)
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
                guard let url, WorkspaceDocument.detectKind(for: url) == .image else { return }
                Task { @MainActor in
                    let entry = ImageEntry(url: url, name: url.lastPathComponent, rotationDegrees: 0)
                    entries.append(entry)
                    if selectedEntryID == nil { selectedEntryID = entry.id }
                }
            }
        }
        return matched
    }

    private func moveItem(from index: Int, offset: Int) {
        let target = index + offset
        guard target >= 0 && target < entries.count else { return }
        entries.swapAt(index, target)
    }

    private func exportPDF() {
        guard !entries.isEmpty else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        let defaultName = entries.count == 1
            ? "\((entries[0].name as NSString).deletingPathExtension).pdf"
            : L10n.t("Images_\(entries.count).pdf", "合并图片_\(entries.count)页.pdf")
        panel.nameFieldStringValue = defaultName
        guard panel.runModal() == .OK, let outputURL = panel.url else { return }

        do {
            let rotations = Dictionary(entries.map { ($0.url, $0.rotationDegrees) }, uniquingKeysWith: { first, _ in first })
            try PDFAndImageService.convertImagesToPDF(
                imageURLs: entries.map(\.url),
                rotations: rotations,
                options: store.imageToPDFOptions,
                outputURL: outputURL
            )
            store.activeTool = nil
            store.addFiles(urls: [outputURL])
            store.statusMessage = L10n.t("Exported PDF (\(entries.count) pages)", "已导出 PDF（\(entries.count) 页）")
        } catch {
            store.statusMessage = L10n.t("Export failed: \(error.localizedDescription)", "导出失败：\(error.localizedDescription)")
        }
    }
}
