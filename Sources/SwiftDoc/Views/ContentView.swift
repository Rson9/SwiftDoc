import SwiftUI
import AppKit
import UniformTypeIdentifiers

enum SidebarFilter: String, CaseIterable, Identifiable {
    case all = "all"
    case image = "image"
    case pdf = "pdf"
    case docx = "docx"

    var id: String { rawValue }

    @MainActor
    var displayName: String {
        switch self {
        case .all: return L10n.t("All", "全部")
        case .image: return L10n.t("Images", "图片")
        case .pdf: return "PDF"
        case .docx: return "DOCX"
        }
    }
}

struct ContentView: View {
    @Bindable var store: WorkspaceStore
    @State private var isDropTargeted = false
    @State private var showLeftSidebar = false
    @State private var showRightAISidebar = true
    @State private var showDocumentSwitcher = false
    @State private var switcherSearchText: String = ""
    @State private var sidebarFilter: SidebarFilter = .all
    @State private var searchText: String = ""
    @State private var hoveredRowID: UUID?

    private var currentDocumentIndex: Int? {
        guard let id = store.selectedDocumentID else { return nil }
        return store.documents.firstIndex(where: { $0.id == id })
    }

    private var switcherFilteredDocuments: [WorkspaceDocument] {
        let q = switcherSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return store.documents }
        return store.documents.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    private var filteredDocuments: [WorkspaceDocument] {
        store.documents.filter { doc in
            let matchesFilter: Bool
            switch sidebarFilter {
            case .all: matchesFilter = true
            case .image: matchesFilter = doc.kind == .image
            case .pdf: matchesFilter = doc.kind == .pdf
            case .docx: matchesFilter = doc.kind == .docx
            }
            let matchesSearch = searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || doc.name.localizedCaseInsensitiveContains(searchText)
            return matchesFilter && matchesSearch
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            topWindowBar
                .zIndex(20)
            HairlineDivider()

            HSplitView {
                if showLeftSidebar {
                    leftExplorerSidebar
                        .frame(minWidth: 196, idealWidth: 224, maxWidth: 300)
                }

                // Center Focused Single-Document Workspace (No multi-tab bar)
                Group {
                    if let doc = store.selectedDocument {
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

                if showRightAISidebar {
                    AISidebarView(store: store)
                        .frame(minWidth: 268, idealWidth: 308, maxWidth: 420)
                }
            }

            HairlineDivider()

            // Minimal Document Metadata Status Bar (pure factual info, no transient notifications)
            HStack(spacing: 10) {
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
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
        .sheet(isPresented: $store.showImageToPDFSheet) {
            ImageToPDFSheet(store: store)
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

                EditorBarButton(systemImage: "sidebar.left", tooltip: L10n.t("Sidebar (⌥⌘S)", "文件栏 (⌥⌘S)"), isPrimary: showLeftSidebar) {
                    withAnimation(.easeInOut(duration: 0.14)) {
                        showLeftSidebar.toggle()
                    }
                }
                .keyboardShortcut("s", modifiers: [.command, .option])

                HairlineDivider(vertical: true).frame(height: 14).padding(.horizontal, 2)

                EditorBarButton(L10n.t("Open", "打开"), systemImage: "folder", tooltip: L10n.t("Open File (⌘O)", "打开文件 (⌘O)")) {
                    store.openFilePanel()
                }

                EditorBarButton(L10n.t("New", "新建"), systemImage: "doc.badge.plus", tooltip: L10n.t("New Word Document (⌘N)", "新建 Word 文档 (⌘N)")) {
                    _ = store.createNewDocx()
                }

                EditorBarButton(systemImage: "doc.on.clipboard", tooltip: L10n.t("Paste Clipboard Image (⇧⌘V)", "粘贴剪贴板图片 (⇧⌘V)")) {
                    _ = store.pasteImageFromClipboard()
                }

                EditorBarButton(systemImage: "command", tooltip: L10n.t("Command Palette (⌘K)", "命令面板 (⌘K)")) {
                    store.showCommandPalette.toggle()
                }

                Spacer(minLength: 16)

                if let doc = store.selectedDocument {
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

                    EditorBarButton(systemImage: "xmark", tooltip: L10n.t("Close Document (⌘W)", "关闭文档 (⌘W)")) {
                        store.closeSelectedDocument()
                    }

                    HairlineDivider(vertical: true).frame(height: 14).padding(.horizontal, 2)
                }

                EditorBarButton(systemImage: "sidebar.right", tooltip: L10n.t("AI Assistant", "AI 助手面板"), isPrimary: showRightAISidebar) {
                    withAnimation(.easeInOut(duration: 0.14)) {
                        showRightAISidebar.toggle()
                    }
                }
                .padding(.trailing, 8)
            }

            // Strictly centered Multi-File Navigator & Switcher Popover
            Group {
                if let doc = store.selectedDocument {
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

    // MARK: - Left File Explorer Sidebar

    private var leftExplorerSidebar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(AppTheme.tertiaryText)
                TextField(L10n.t("Search", "搜索"), text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10))
                            .foregroundStyle(AppTheme.tertiaryText)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(AppTheme.border, lineWidth: 1)
            )
            .padding(.horizontal, 8)
            .padding(.top, 8)

            HStack(spacing: 2) {
                ForEach(SidebarFilter.allCases) { filter in
                    let active = sidebarFilter == filter
                    Button(filter.displayName) {
                        sidebarFilter = filter
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: active ? .medium : .regular))
                    .foregroundStyle(active ? AppTheme.primaryText : AppTheme.secondaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .background(
                        active ? AppTheme.activeSelection : Color.clear,
                        in: RoundedRectangle(cornerRadius: 3, style: .continuous)
                    )
                }
            }
            .padding(2)
            .background(AppTheme.windowBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(AppTheme.border, lineWidth: 1)
            )
            .padding(.horizontal, 8)
            .padding(.vertical, 8)

            HairlineDivider()

            if filteredDocuments.isEmpty {
                Image(systemName: "tray")
                    .font(.system(size: 18, weight: .light))
                    .foregroundStyle(AppTheme.tertiaryText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(filteredDocuments) { doc in
                            explorerFileRow(doc)
                        }
                    }
                    .padding(6)
                }
            }

            if !store.imageDocuments.isEmpty {
                HairlineDivider()
                HStack {
                    EditorBarButton(L10n.t("To PDF (\(store.imageDocuments.count))", "图转 PDF (\(store.imageDocuments.count))"), systemImage: "doc.richtext") {
                        store.showImageToPDFSheet = true
                    }
                    Spacer()
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
        }
        .background(AppTheme.sidebarBg)
    }

    private func explorerFileRow(_ doc: WorkspaceDocument) -> some View {
        let isSelected = store.selectedDocumentID == doc.id

        return HStack(spacing: 8) {
            if doc.kind == .image, let thumb = NSImage(contentsOf: doc.url) {
                Image(nsImage: thumb)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 24, height: 24)
                    .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .stroke(AppTheme.border, lineWidth: 0.5)
                    )
            } else {
                Image(systemName: AppTheme.iconName(for: doc.kind))
                    .font(.system(size: 12))
                    .foregroundStyle(AppTheme.secondaryText)
                    .frame(width: 24, height: 24)
            }

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    if doc.isDirty {
                        Circle()
                            .fill(AppTheme.accent)
                            .frame(width: 5, height: 5)
                    }
                    Text(doc.name)
                        .font(.system(size: 12, weight: isSelected ? .medium : .regular))
                        .foregroundStyle(AppTheme.primaryText)
                        .lineLimit(1)
                }
                Text(doc.isUntitled ? "草稿" : AppTheme.formattedFileSize(url: doc.url))
                    .font(.system(size: 10))
                    .foregroundStyle(AppTheme.tertiaryText)
            }

            Spacer(minLength: 0)

            if hoveredRowID == doc.id || isSelected {
                Button {
                    store.requestCloseDocument(doc.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(AppTheme.tertiaryText)
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("关闭")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            isSelected ? AppTheme.activeSelection : (hoveredRowID == doc.id ? AppTheme.surfaceHover.opacity(0.6) : Color.clear),
            in: RoundedRectangle(cornerRadius: 4, style: .continuous)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            hoveredRowID = hovering ? doc.id : (hoveredRowID == doc.id ? nil : hoveredRowID)
        }
        .onTapGesture {
            store.selectedDocumentID = doc.id
            store.imageZoom = 1.0
        }
        .contextMenu {
            Button("分享...") {
                store.presentSystemShareSheet(for: doc)
            }
            Button("打印") {
                store.selectedDocumentID = doc.id
                store.printCurrentDocument()
            }
            if doc.kind == .image {
                Button("转 PDF") {
                    store.convertImagesToPDFWithSavePanel(imageIDs: [doc.id])
                }
            }
            Button("在访达中显示") {
                NSWorkspace.shared.activateFileViewerSelecting([doc.url])
            }
            Divider()
            Button("关闭", role: .destructive) {
                store.requestCloseDocument(doc.id)
            }
        }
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
                    TextField("搜索已打开文件...", text: $switcherSearchText)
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

                            if doc.kind == .image, let thumb = NSImage(contentsOf: doc.url) {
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
                                Text("\(AppTheme.shortTag(for: doc.kind)) · \(doc.isUntitled ? "草稿" : AppTheme.formattedFileSize(url: doc.url))")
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
                            .help("关闭")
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

            if store.imageDocuments.count >= 1 || store.pdfDocuments.count >= 2 {
                HairlineDivider()
                HStack(spacing: 8) {
                    if !store.imageDocuments.isEmpty {
                        EditorBarButton("图转 PDF (\(store.imageDocuments.count))", systemImage: "doc.richtext") {
                            showDocumentSwitcher = false
                            store.showImageToPDFSheet = true
                        }
                    }
                    if store.pdfDocuments.count >= 2 {
                        EditorBarButton("合并 PDF (\(store.pdfDocuments.count))", systemImage: "doc.on.doc") {
                            showDocumentSwitcher = false
                            store.mergeAllPDFsWithSavePanel()
                        }
                    }
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(AppTheme.sidebarBg)
            }
        }
        .frame(width: 310)
        .background(AppTheme.windowBg)
    }

    // MARK: - Minimal Editor Empty State (UI-first, zero boilerplate copy)

    private var emptyEditorView: some View {
        VStack(spacing: 20) {
            Image(systemName: "doc.text.image")
                .font(.system(size: 28, weight: .ultraLight))
                .foregroundStyle(AppTheme.tertiaryText)

            VStack(spacing: 8) {
                shortcutRow(title: L10n.t("Open File", "打开文件"), shortcut: "⌘O") {
                    store.openFilePanel()
                }
                shortcutRow(title: L10n.t("New Document", "新建文档"), shortcut: "⌘N") {
                    _ = store.createNewDocx()
                }
                shortcutRow(title: L10n.t("Images to PDF", "图转 PDF"), shortcut: "PDF") {
                    if store.imageDocuments.isEmpty {
                        store.openFilePanel()
                    } else {
                        store.showImageToPDFSheet = true
                    }
                }
            }
            .frame(width: 260)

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

                    VStack(spacing: 2) {
                        ForEach(store.recentDocuments.prefix(8)) { recent in
                            recentDocumentRow(recent)
                        }
                    }
                }
                .frame(width: 260)
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppTheme.windowBg)
    }

    private func recentDocumentRow(_ recent: RecentDocument) -> some View {
        Button {
            store.openRecent(recent)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: AppTheme.iconName(for: recent.kind))
                    .font(.system(size: 11))
                    .foregroundStyle(AppTheme.secondaryText)
                    .frame(width: 14)
                Text(recent.name)
                    .font(.system(size: 12))
                    .foregroundStyle(AppTheme.primaryText)
                    .lineLimit(1)
                Spacer()
                Text(AppTheme.shortTag(for: recent.kind))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(AppTheme.tertiaryText)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(AppTheme.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("在访达中显示") {
                NSWorkspace.shared.activateFileViewerSelecting([recent.url])
            }
            Button("从历史移除", role: .destructive) {
                store.removeRecent(recent)
            }
        }
    }

    private func shortcutRow(title: String, shortcut: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.system(size: 12))
                    .foregroundStyle(AppTheme.primaryText)
                Spacer()
                Text(shortcut)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(AppTheme.tertiaryText)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .stroke(AppTheme.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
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
