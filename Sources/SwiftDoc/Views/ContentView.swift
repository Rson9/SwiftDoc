import SwiftUI
import AppKit
import UniformTypeIdentifiers
import SwiftDocCore

struct ContentView: View {
    @Bindable var store: WorkspaceStore
    @State private var isDropTargeted = false
    @State private var showDocumentSwitcher = false
    @State private var switcherSearchText: String = ""
    @State private var hoveredToolID: String?
    @State private var hoveredRecentPath: String?

    private var currentDocumentIndex: Int? {
        guard let id = store.selectedDocumentID else { return nil }
        return store.documents.firstIndex(where: { $0.id == id })
    }

    private var switcherFilteredDocuments: [WorkspaceDocument] {
        let q = switcherSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return store.documents }
        return store.documents.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        VStack(spacing: 0) {
            topWindowBar
                .zIndex(20)
            HairlineDivider()

            // Focused Single-Document or Full-Canvas Tool Workspace
            Group {
                if let tool = store.activeTool {
                    switch tool {
                    case .imageToPDF:
                        ImageToPDFSheet(store: store)
                    case .mergePDF:
                        MergePDFSheet(store: store)
                    case .compress:
                        CompressSheet(store: store)
                    }
                } else if let doc = store.selectedDocument {
                    switch doc.kind {
                    case .image:
                        ImageViewerView(store: store, document: doc)
                    case .pdf:
                        PDFViewerView(store: store, document: doc)
                    case .docx:
                        DocxEditorView(store: store, document: doc)
                    }
                } else {
                    emptyEditorView
                }
            }
            .frame(minWidth: 460, maxWidth: .infinity, maxHeight: .infinity)
            .background(AppTheme.windowBg)

            HairlineDivider()

            // Minimal Document Metadata Status Bar (pure factual info, no transient notifications)
            HStack(spacing: 10) {
                if let tool = store.activeTool {
                    Text(toolTitle(for: tool))
                        .font(.system(size: 11))
                        .foregroundStyle(AppTheme.secondaryText)
                    Spacer()
                } else {
                    if let doc = store.selectedDocument {
                        Text(bottomLeftMetadata(for: doc))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(AppTheme.secondaryText)
                            .lineLimit(1)
                    }

                    Spacer()

                    if let doc = store.selectedDocument {
                        Text(AppTheme.shortTag(for: doc.kind))
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(AppTheme.secondaryText)
                        Text(doc.url.lastPathComponent)
                            .font(.system(size: 10.5))
                            .foregroundStyle(AppTheme.tertiaryText)
                            .lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 22)
            .background(AppTheme.sidebarBg)
        }
        .background(AppTheme.windowBg)
        .foregroundStyle(AppTheme.primaryText)
        .overlay(alignment: .top) {
            if !store.statusMessage.isEmpty {
                HStack(spacing: 6) {
                    if store.isOCRWorking {
                        ProgressView()
                            .controlSize(.mini)
                    }
                    Text(store.statusMessage)
                        .font(.system(size: 11.5))
                        .foregroundStyle(AppTheme.paperBg)
                        .lineLimit(1)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(AppTheme.accent.opacity(0.94), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                .shadow(color: .black.opacity(0.14), radius: 6, y: 2)
                .padding(.top, 44)
                .allowsHitTesting(false)
                .transition(.opacity)
                .animation(.easeInOut(duration: 0.16), value: store.statusMessage)
            }
        }
        .overlay {
            if isDropTargeted {
                ZStack {
                    AppTheme.windowBg.opacity(0.8)
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(AppTheme.accent, style: StrokeStyle(lineWidth: 1.5, dash: [6]))
                        .padding(12)
                    Image(systemName: "arrow.down.doc")
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(AppTheme.primaryText)
                }
                .allowsHitTesting(false)
            }
        }
        .overlay {
            if store.showCommandPalette {
                CommandPaletteView(store: store, isPresented: $store.showCommandPalette)
                    .zIndex(50)
            }
        }
        .overlay {
            if store.showOCRResultSheet {
                OCRResultSheet(
                    title: store.ocrResultTitle,
                    text: store.ocrResultText,
                    onInsertDocx: { text in
                        store.insertTextIntoDocx(text)
                    },
                    onDismiss: {
                        store.showOCRResultSheet = false
                    }
                )
                .zIndex(45)
            }
        }
        .onKeyPress(.escape) {
            if store.activeTool != nil {
                store.activeTool = nil
                return .handled
            }
            return .ignored
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
    }

    private func toolTitle(for tool: ActiveToolMode) -> String {
        switch tool {
        case .imageToPDF: return L10n.t("Images to PDF", "图片转 PDF")
        case .mergePDF: return L10n.t("Merge PDFs", "合并 PDF")
        case .compress: return L10n.t("Compress", "文件压缩")
        }
    }

    private func bottomLeftMetadata(for doc: WorkspaceDocument) -> String {
        switch doc.kind {
        case .pdf:
            let total = max(store.activePDFTotalPages, store.pdfDocument(for: doc.id)?.pageCount ?? 0)
            let current = max(1, min(store.activePDFCurrentPage, max(total, 1)))
            return L10n.t("Page \(current) / \(total)", "第 \(current) / \(total) 页")
        case .image:
            _ = store.imageEditToken
            if let img = store.currentNSImage(for: doc) {
                return "\(Int(img.size.width)) × \(Int(img.size.height)) px"
            }
            return ""
        case .docx:
            let count = store.docxBuffers[doc.id]?.string.count ?? 0
            return L10n.t("\(count) chars", "\(count) 字")
        }
    }

    // MARK: - Top Window Bar

    private var topWindowBar: some View {
        ZStack {
            // Left & right button groups
            HStack(spacing: 4) {
                Color.clear.frame(width: 72, height: 1)

                EditorBarButton(L10n.t("Open", "打开"), systemImage: "folder", tooltip: L10n.t("Open File (⌘O)", "打开文件 (⌘O)")) {
                    store.openFilePanel()
                }

                EditorBarButton(L10n.t("New", "新建"), systemImage: "doc.badge.plus", tooltip: L10n.t("New Word Document (⌘N)", "新建 Word 文档 (⌘N)")) {
                    _ = store.createNewDocx()
                }

                // Clean flat Tools Menu (matches Open & New visually, zero box clutter)
                Menu {
                    Section(L10n.t("Convert", "格式转换")) {
                        Button(L10n.t("Images to PDF...", "图片转 PDF...")) {
                            store.showImageToPDFSheet = true
                        }
                        Button(L10n.t("PDF to Word...", "PDF 转 Word...")) {
                            store.runPDFToWordTool()
                        }
                        Button(L10n.t("Word to PDF...", "Word 转 PDF...")) {
                            store.runWordToPDFTool()
                        }
                    }

                    Section(L10n.t("Organize & Optimize", "整理与压缩")) {
                        Button(L10n.t("Merge PDFs...", "合并 PDF...")) {
                            store.mergeAllPDFsWithSavePanel()
                        }
                        Button(L10n.t("Compress...", "文件压缩...")) {
                            store.showCompressSheet = true
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "square.grid.2x2")
                            .font(.system(size: 11))
                        Text(L10n.t("Tools", "工具"))
                            .font(.system(size: 11.5))
                    }
                    .foregroundStyle(AppTheme.primaryText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help(L10n.t("Tools", "常用工具"))

                Spacer(minLength: 16)

                if store.activeTool != nil {
                    EditorBarButton(systemImage: "xmark", tooltip: L10n.t("Exit Tool (Esc)", "退出工具 (Esc)")) {
                        store.activeTool = nil
                    }
                    .padding(.trailing, 8)
                } else if let doc = store.selectedDocument {
                    NativeShareButton {
                        if let url = store.shareableURL(for: doc) {
                            return [url]
                        }
                        return []
                    }
                    .frame(width: 26, height: 24)

                    EditorBarButton(
                        systemImage: "square.and.arrow.down",
                        tooltip: L10n.t("Save (⌘S)", "保存 (⌘S)"),
                        isPrimary: doc.isDirty || doc.isUntitled
                    ) {
                        _ = store.saveCurrentDocument()
                    }

                    EditorBarButton(
                        systemImage: "square.and.arrow.down.on.square",
                        tooltip: L10n.t("Save As (⇧⌘S)", "另存为 (⇧⌘S)")
                    ) {
                        _ = store.saveCurrentDocumentAs()
                    }

                    EditorBarButton(systemImage: "xmark", tooltip: L10n.t("Close Document (⌘W)", "关闭文档 (⌘W)")) {
                        store.closeSelectedDocument()
                    }
                    .padding(.trailing, 8)
                }
            }

            // Strictly centered Multi-File Navigator or Active Tool Title
            Group {
                if let tool = store.activeTool {
                    Text(toolTitle(for: tool))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(AppTheme.primaryText)
                } else if let doc = store.selectedDocument {
                    HStack(spacing: 2) {
                        if store.documents.count > 1 {
                            EditorBarButton(systemImage: "chevron.left", tooltip: L10n.t("Previous Document (⌘[)", "上一份文档 (⌘[)")) {
                                store.selectNextDocument(offset: -1)
                            }
                        }

                        Button {
                            showDocumentSwitcher.toggle()
                        } label: {
                            HStack(spacing: 5) {
                                if doc.isDirty {
                                    Circle()
                                        .fill(AppTheme.accent)
                                        .frame(width: 6, height: 6)
                                }
                                Text(doc.name)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(AppTheme.primaryText)
                                    .lineLimit(1)
                                    .frame(maxWidth: 200)

                                if store.documents.count > 1, let idx = currentDocumentIndex {
                                    Text("\(idx + 1)/\(store.documents.count)")
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(AppTheme.secondaryText)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(AppTheme.windowBg, in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                                .stroke(AppTheme.border, lineWidth: 0.8)
                                        )
                                }

                                if store.documents.count > 1 {
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 9))
                                        .foregroundStyle(AppTheme.secondaryText)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                showDocumentSwitcher ? AppTheme.activeSelection : (store.documents.count > 1 ? AppTheme.surfaceHover.opacity(0.45) : Color.clear),
                                in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                            )
                        }
                        .buttonStyle(.plain)
                        .popover(isPresented: $showDocumentSwitcher, arrowEdge: .bottom) {
                            documentSwitcherPopover
                        }

                        if store.documents.count > 1 {
                            EditorBarButton(systemImage: "chevron.right", tooltip: L10n.t("Next Document (⌘])", "下一份文档 (⌘])")) {
                                store.selectNextDocument(offset: 1)
                            }
                        }
                    }
                } else {
                    Text("SwiftDoc")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(AppTheme.secondaryText)
                }
            }
            .frame(maxWidth: 320)
        }
        .frame(height: 36)
        .background(AppTheme.sidebarBg)
    }

    // MARK: - Multi-File Switcher Popover

    private var documentSwitcherPopover: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 6) {
                Text(L10n.t("Open Files", "已打开"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppTheme.primaryText)
                Text("\(store.documents.count)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(AppTheme.secondaryText)
                Spacer()
                EditorBarButton(systemImage: "plus", tooltip: L10n.t("Open More", "打开更多文件")) {
                    showDocumentSwitcher = false
                    store.openFilePanel()
                }

                if !store.documents.isEmpty {
                    EditorBarButton(L10n.t("Close All", "全部关闭")) {
                        showDocumentSwitcher = false
                        store.closeAllDocuments()
                    }
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(AppTheme.sidebarBg)

            HairlineDivider()

            // Search box when >= 5 files open
            if store.documents.count >= 5 {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(AppTheme.tertiaryText)
                    TextField(L10n.t("Search open files...", "搜索已打开文件..."), text: $switcherSearchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(AppTheme.border, lineWidth: 1)
                )
                .padding(8)
                HairlineDivider()
            }

            // Document List with thumbnails & per-row close
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(switcherFilteredDocuments.enumerated()), id: \.element.id) { index, doc in
                        let isSelected = store.selectedDocumentID == doc.id
                        HStack(spacing: 8) {
                            Text("\(index + 1)")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(AppTheme.tertiaryText)
                                .frame(width: 16, alignment: .trailing)

                            if doc.kind == .image, let thumb = ThumbnailCache.shared.thumbnail(for: doc.url, rotationDegrees: doc.rotationDegrees, maxPixelSize: 64) {
                                Image(nsImage: thumb)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: 26, height: 26)
                                    .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                                            .stroke(AppTheme.border, lineWidth: 0.5)
                                    )
                            } else {
                                Image(systemName: AppTheme.iconName(for: doc.kind))
                                    .font(.system(size: 12))
                                    .foregroundStyle(AppTheme.secondaryText)
                                    .frame(width: 26, height: 26)
                            }

                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 4) {
                                    if doc.isDirty {
                                        Circle()
                                            .fill(AppTheme.accent)
                                            .frame(width: 5, height: 5)
                                    }
                                    Text(doc.name)
                                        .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                                        .foregroundStyle(AppTheme.primaryText)
                                        .lineLimit(1)
                                }
                                Text("\(AppTheme.shortTag(for: doc.kind)) · \(doc.isUntitled ? L10n.t("Draft", "草稿") : AppTheme.formattedFileSize(url: doc.url))")
                                    .font(.system(size: 10))
                                    .foregroundStyle(AppTheme.tertiaryText)
                            }

                            Spacer(minLength: 4)

                            Button {
                                store.requestCloseDocument(doc.id)
                                if store.documents.isEmpty {
                                    showDocumentSwitcher = false
                                }
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundStyle(AppTheme.tertiaryText)
                                    .frame(width: 20, height: 20)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help(L10n.t("Close", "关闭"))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            isSelected ? AppTheme.activeSelection : Color.clear,
                            in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            store.selectedDocumentID = doc.id
                            store.imageZoom = 1.0
                            showDocumentSwitcher = false
                        }
                    }
                }
                .padding(6)
            }
            .frame(maxHeight: 320)
        }
        .frame(width: 310)
        .background(AppTheme.windowBg)
    }

    // MARK: - Minimal Home View (Aligned macOS Native Layout)

    private var emptyEditorView: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Brand Mark using our real AppIcon
                VStack(spacing: 10) {
                    if let appIcon = NSApp.applicationIconImage {
                        Image(nsImage: appIcon)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 56, height: 56)
                    }
                    Text("SwiftDoc")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                }
                .padding(.top, 36)

                // Primary Actions (strictly 380px width, clear Primary vs Secondary hierarchy)
                HStack(spacing: 10) {
                    Button {
                        store.openFilePanel()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "folder")
                                .font(.system(size: 12))
                            Text(L10n.t("Open File", "打开文件"))
                                .font(.system(size: 12.5, weight: .medium))
                            Spacer()
                            Text("⌘O")
                                .font(.system(size: 10.5, design: .monospaced))
                                .opacity(0.65)
                        }
                        .foregroundStyle(AppTheme.paperBg)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity)
                        .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        _ = store.createNewDocx()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "doc.badge.plus")
                                .font(.system(size: 12))
                                .foregroundStyle(AppTheme.secondaryText)
                            Text(L10n.t("New Word", "新建文档"))
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(AppTheme.primaryText)
                            Spacer()
                            Text("⌘N")
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(AppTheme.tertiaryText)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity)
                        .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(AppTheme.border, lineWidth: 1)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .frame(width: 380)

                // Grouped Tools Panel (same 380px width, clean aligned rows)
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.t("Tools", "工具"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(AppTheme.tertiaryText)
                        .padding(.horizontal, 4)

                    VStack(spacing: 0) {
                        homeToolRow(id: "img2pdf", icon: "doc.richtext", title: L10n.t("Images to PDF", "图片转 PDF")) {
                            store.showImageToPDFSheet = true
                        }
                        HairlineDivider().padding(.leading, 36)
                        homeToolRow(id: "merge", icon: "doc.on.doc", title: L10n.t("Merge PDFs", "合并 PDF")) {
                            store.mergeAllPDFsWithSavePanel()
                        }
                        HairlineDivider().padding(.leading, 36)
                        homeToolRow(id: "pdf2word", icon: "doc.text", title: L10n.t("PDF to Word", "PDF 转 Word")) {
                            store.runPDFToWordTool()
                        }
                        HairlineDivider().padding(.leading, 36)
                        homeToolRow(id: "word2pdf", icon: "arrow.right.doc.on.clipboard", title: L10n.t("Word to PDF", "Word 转 PDF")) {
                            store.runWordToPDFTool()
                        }
                        HairlineDivider().padding(.leading, 36)
                        homeToolRow(id: "compress", icon: "arrow.down.right.and.arrow.up.left", title: L10n.t("Compress PDF / Image", "压缩 PDF / 图片")) {
                            store.showCompressSheet = true
                        }
                    }
                    .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(AppTheme.border, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .frame(width: 380)

                // Grouped Recent Files Panel (same 380px width)
                if !store.recentDocuments.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(L10n.t("Recent", "最近"))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(AppTheme.tertiaryText)
                            Spacer()
                            Button(L10n.t("Clear", "清空")) {
                                store.clearRecentDocuments()
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 11))
                            .foregroundStyle(AppTheme.tertiaryText)
                        }
                        .padding(.horizontal, 4)

                        VStack(spacing: 0) {
                            let recentSlice = Array(store.recentDocuments.prefix(6))
                            ForEach(Array(recentSlice.enumerated()), id: \.element.id) { idx, recent in
                                recentDocumentRow(recent)
                                if idx < recentSlice.count - 1 {
                                    HairlineDivider().padding(.leading, 36)
                                }
                            }
                        }
                        .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(AppTheme.border, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .frame(width: 380)
                }
            }
            .padding(.bottom, 36)
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppTheme.windowBg)
    }

    private func homeToolRow(id: String, icon: String, title: String, action: @escaping () -> Void) -> some View {
        let isHovered = hoveredToolID == id
        return Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundStyle(AppTheme.secondaryText)
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 12.5))
                    .foregroundStyle(AppTheme.primaryText)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(AppTheme.tertiaryText)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(isHovered ? AppTheme.surfaceHover.opacity(0.55) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredToolID = hovering ? id : (hoveredToolID == id ? nil : hoveredToolID)
        }
    }

    private func recentDocumentRow(_ recent: RecentDocument) -> some View {
        let isHovered = hoveredRecentPath == recent.path
        return Button {
            store.openRecent(recent)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: AppTheme.iconName(for: recent.kind))
                    .font(.system(size: 12))
                    .foregroundStyle(AppTheme.secondaryText)
                    .frame(width: 16)
                Text(recent.name)
                    .font(.system(size: 12.5))
                    .foregroundStyle(AppTheme.primaryText)
                    .lineLimit(1)
                Spacer()
                Text(AppTheme.shortTag(for: recent.kind))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(AppTheme.tertiaryText)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(isHovered ? AppTheme.surfaceHover.opacity(0.55) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredRecentPath = hovering ? recent.path : (hoveredRecentPath == recent.path ? nil : hoveredRecentPath)
        }
        .contextMenu {
            Button(L10n.t("Reveal in Finder", "在访达中显示")) {
                NSWorkspace.shared.activateFileViewerSelecting([recent.url])
            }
            Button(L10n.t("Remove from Recent", "从历史移除"), role: .destructive) {
                store.removeRecent(recent)
            }
        }
    }

    // MARK: - Drag & Drop

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        var matched = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                matched = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    if let data = item as? Data,
                       let url = URL(dataRepresentation: data, relativeTo: nil) {
                        Task { @MainActor in
                            store.addFiles(urls: [url])
                        }
                    } else if let url = item as? URL {
                        Task { @MainActor in
                            store.addFiles(urls: [url])
                        }
                    }
                }
            }
        }
        return matched
    }
}
