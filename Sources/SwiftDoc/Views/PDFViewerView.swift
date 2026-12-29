import SwiftUI
import AppKit
import PDFKit
import Observation

/// PDFView subclass supporting native macOS Hand (pan) dragging when `isHandMode` is enabled.
final class HandAwarePDFView: PDFView {
    var isHandMode: Bool = false {
        didSet {
            window?.invalidateCursorRects(for: self)
        }
    }

    private var dragStartScreenPoint: NSPoint = .zero
    private var dragStartClipOrigin: NSPoint = .zero
    private var isPanning = false

    private var internalScrollView: NSScrollView? {
        subviews.compactMap { $0 as? NSScrollView }.first
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        if isHandMode {
            addCursorRect(bounds, cursor: isPanning ? .closedHand : .openHand)
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard isHandMode, let scrollView = internalScrollView else {
            super.mouseDown(with: event)
            return
        }
        isPanning = true
        dragStartScreenPoint = NSEvent.mouseLocation
        dragStartClipOrigin = scrollView.contentView.bounds.origin
        NSCursor.closedHand.set()
    }

    override func mouseDragged(with event: NSEvent) {
        guard isHandMode, isPanning, let scrollView = internalScrollView,
              let docView = scrollView.documentView else {
            super.mouseDragged(with: event)
            return
        }
        let current = NSEvent.mouseLocation
        let dx = current.x - dragStartScreenPoint.x
        let dy = current.y - dragStartScreenPoint.y

        let clipBounds = scrollView.contentView.bounds
        let docFrame = docView.frame
        let maxX = max(0, docFrame.width - clipBounds.width)
        let maxY = max(0, docFrame.height - clipBounds.height)

        var nextOrigin = NSPoint(
            x: dragStartClipOrigin.x - dx,
            y: docView.isFlipped ? (dragStartClipOrigin.y + dy) : (dragStartClipOrigin.y - dy)
        )
        nextOrigin.x = min(max(0, nextOrigin.x), maxX)
        nextOrigin.y = min(max(0, nextOrigin.y), maxY)

        scrollView.contentView.scroll(to: nextOrigin)
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    override func mouseUp(with event: NSEvent) {
        guard isHandMode else {
            super.mouseUp(with: event)
            return
        }
        isPanning = false
        NSCursor.openHand.set()
    }
}

@MainActor
@Observable
final class PDFControlBridge {
    weak var pdfView: HandAwarePDFView?
    var scalePercent: Int = 100
    var currentPageIndex: Int = 0
    var pageCount: Int = 0

    // In-page search state
    var searchResults: [PDFSelection] = []
    var currentMatchIndex: Int = 0

    func zoomIn() {
        guard let pdfView else { return }
        pdfView.autoScales = false
        pdfView.scaleFactor = min(pdfView.scaleFactor * 1.2, 5.0)
        syncState()
    }

    func zoomOut() {
        guard let pdfView else { return }
        pdfView.autoScales = false
        pdfView.scaleFactor = max(pdfView.scaleFactor / 1.2, 0.25)
        syncState()
    }

    func fitToWindow() {
        guard let pdfView else { return }
        pdfView.autoScales = true
        syncState()
    }

    func syncState() {
        guard let pdfView else { return }
        scalePercent = max(1, Int((pdfView.scaleFactor * 100).rounded()))
        pageCount = pdfView.document?.pageCount ?? 0
        if let page = pdfView.currentPage, let doc = pdfView.document {
            currentPageIndex = doc.index(for: page)
        }
    }

    func search(_ query: String) {
        guard let pdfView, let doc = pdfView.document else { return }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            clearSearch()
            return
        }
        let matches = doc.findString(trimmed, withOptions: [.caseInsensitive])
        for sel in matches {
            sel.color = NSColor.systemYellow.withAlphaComponent(0.45)
        }
        searchResults = matches
        currentMatchIndex = 0
        pdfView.highlightedSelections = matches
        if let first = matches.first {
            pdfView.setCurrentSelection(first, animate: true)
            pdfView.go(to: first)
        }
    }

    func stepSearch(delta: Int) {
        guard let pdfView, !searchResults.isEmpty else { return }
        currentMatchIndex = (currentMatchIndex + delta + searchResults.count) % searchResults.count
        let sel = searchResults[currentMatchIndex]
        pdfView.setCurrentSelection(sel, animate: true)
        pdfView.go(to: sel)
    }

    func clearSearch() {
        searchResults = []
        currentMatchIndex = 0
        pdfView?.highlightedSelections = nil
        pdfView?.clearSelection()
    }

    func goToPage(oneBased: Int) {
        guard let pdfView, let doc = pdfView.document, doc.pageCount > 0 else { return }
        let idx = min(max(0, oneBased - 1), doc.pageCount - 1)
        if let page = doc.page(at: idx) {
            pdfView.go(to: page)
            syncState()
        }
    }

    /// Adds native PDF highlight annotations to the currently selected text.
    @discardableResult
    func highlightCurrentSelection() -> Bool {
        guard let pdfView, let selection = pdfView.currentSelection else { return false }
        let lineSelections = selection.selectionsByLine()
        guard !lineSelections.isEmpty else { return false }

        var added = false
        for line in lineSelections {
            for page in line.pages {
                let bounds = line.bounds(for: page)
                guard !bounds.isEmpty else { continue }
                let annotation = PDFAnnotation(bounds: bounds, forType: .highlight, withProperties: nil)
                annotation.color = NSColor(red: 0.98, green: 0.87, blue: 0.35, alpha: 0.52)
                page.addAnnotation(annotation)
                added = true
            }
        }
        if added {
            pdfView.clearSelection()
        }
        return added
    }
}

struct PDFWorkspaceRepresentable: NSViewRepresentable {
    let documentID: UUID
    let pdfDocument: PDFDocument?
    let showThumbnails: Bool
    let isHandMode: Bool
    let reloadToken: Int
    let bridge: PDFControlBridge

    func makeNSView(context: Context) -> NSSplitView {
        let splitView = NSSplitView()
        splitView.isVertical = true
        splitView.dividerStyle = .thin

        let pdfView = HandAwarePDFView()
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displaysPageBreaks = true
        pdfView.backgroundColor = AppTheme.nsWindowBg
        pdfView.isHandMode = isHandMode
        pdfView.document = pdfDocument

        let thumbView = PDFThumbnailView()
        thumbView.pdfView = pdfView
        thumbView.thumbnailSize = CGSize(width: 90, height: 120)
        thumbView.backgroundColor = AppTheme.nsSidebarBg
        thumbView.translatesAutoresizingMaskIntoConstraints = false
        thumbView.widthAnchor.constraint(greaterThanOrEqualToConstant: 120).isActive = true
        thumbView.widthAnchor.constraint(lessThanOrEqualToConstant: 168).isActive = true

        splitView.addArrangedSubview(thumbView)
        splitView.addArrangedSubview(pdfView)
        thumbView.isHidden = !showThumbnails

        context.coordinator.pdfView = pdfView
        context.coordinator.thumbView = thumbView
        context.coordinator.lastDocumentID = documentID
        context.coordinator.lastReloadToken = reloadToken
        context.coordinator.attachObservers(to: pdfView, bridge: bridge)

        Task { @MainActor in
            bridge.pdfView = pdfView
            bridge.syncState()
        }
        return splitView
    }

    func updateNSView(_ splitView: NSSplitView, context: Context) {
        if let pdfView = context.coordinator.pdfView {
            let isSameDoc = context.coordinator.lastDocumentID == documentID
            let needsReload = !isSameDoc || context.coordinator.lastReloadToken != reloadToken
            if needsReload {
                let prevPageIdx = bridge.currentPageIndex
                pdfView.document = pdfDocument
                context.coordinator.lastDocumentID = documentID
                context.coordinator.lastReloadToken = reloadToken
                if isSameDoc, let doc = pdfDocument, doc.pageCount > 0 {
                    let clamped = min(max(0, prevPageIdx), doc.pageCount - 1)
                    if let page = doc.page(at: clamped) {
                        pdfView.go(to: page)
                    }
                } else {
                    pdfView.autoScales = true
                }
                Task { @MainActor in
                    bridge.syncState()
                }
            }
            if pdfView.isHandMode != isHandMode {
                pdfView.isHandMode = isHandMode
            }
        }
        if let thumbView = context.coordinator.thumbView {
            thumbView.isHidden = !showThumbnails
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator {
        weak var pdfView: HandAwarePDFView?
        weak var thumbView: PDFThumbnailView?
        var lastDocumentID: UUID?
        var lastReloadToken: Int = 0
        private var observers: [NSObjectProtocol] = []

        func attachObservers(to pdfView: HandAwarePDFView, bridge: PDFControlBridge) {
            observers.forEach { NotificationCenter.default.removeObserver($0) }
            observers.removeAll()

            let scaleObs = NotificationCenter.default.addObserver(
                forName: Notification.Name.PDFViewScaleChanged,
                object: pdfView,
                queue: .main
            ) { _ in
                Task { @MainActor in bridge.syncState() }
            }
            let pageObs = NotificationCenter.default.addObserver(
                forName: Notification.Name.PDFViewPageChanged,
                object: pdfView,
                queue: .main
            ) { _ in
                Task { @MainActor in bridge.syncState() }
            }
            observers = [scaleObs, pageObs]
        }

        deinit {
            observers.forEach { NotificationCenter.default.removeObserver($0) }
        }
    }
}

struct PDFViewerView: View {
    @Bindable var store: WorkspaceStore
    let document: WorkspaceDocument
    @State private var showThumbnails = false
    @State private var isHandMode = false
    @State private var showSearchBar = false
    @State private var searchQuery = ""
    @State private var showExtractPopover = false
    @State private var extractRangeText = "1-2"
    @State private var showWatermarkPopover = false
    @State private var watermarkText = "仅供内部使用"
    @State private var watermarkOpacity: CGFloat = 0.18
    @State private var showEncryptPopover = false
    @State private var encryptPassword = ""
    @State private var showGoToPagePopover = false
    @State private var goToPageText = "1"
    @State private var showOCRPopover = false
    @State private var ocrRangeText = "1-3"
    @State private var bridge = PDFControlBridge()
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            // Action bar
            HStack(spacing: 4) {
                EditorBarButton(systemImage: "sidebar.left", tooltip: L10n.t("Thumbnails", "页面缩略图"), isPrimary: showThumbnails) {
                    showThumbnails.toggle()
                }

                HairlineDivider(vertical: true).frame(height: 14).padding(.horizontal, 4)

                EditorBarButton(
                    systemImage: "arrow.uturn.backward",
                    tooltip: L10n.t("Undo (⌘Z)", "上一步 / 撤销 (⌘Z)"),
                    isDisabled: !store.canUndoPDF(document.id)
                ) {
                    store.undoSelectedPDF()
                }
                .keyboardShortcut("z", modifiers: .command)

                EditorBarButton(
                    systemImage: "arrow.uturn.forward",
                    tooltip: L10n.t("Redo (⇧⌘Z)", "下一步 / 重做 (⇧⌘Z)"),
                    isDisabled: !store.canRedoPDF(document.id)
                ) {
                    store.redoSelectedPDF()
                }
                .keyboardShortcut("z", modifiers: [.command, .shift])

                HairlineDivider(vertical: true).frame(height: 14).padding(.horizontal, 4)

                EditorBarButton(systemImage: "character.cursor.ibeam", tooltip: L10n.t("Select Text", "文本选择工具"), isPrimary: !isHandMode) {
                    isHandMode = false
                }

                EditorBarButton(systemImage: "hand.raised", tooltip: L10n.t("Hand Tool", "手型拖拽工具"), isPrimary: isHandMode) {
                    isHandMode = true
                }

                HairlineDivider(vertical: true).frame(height: 14).padding(.horizontal, 4)

                EditorBarButton(systemImage: "minus.magnifyingglass", tooltip: L10n.t("Zoom Out (⌘-)", "缩小 (⌘-)")) {
                    bridge.zoomOut()
                }
                .keyboardShortcut("-", modifiers: .command)

                EditorBarButton("\(bridge.scalePercent)%", tooltip: L10n.t("Fit Window (⌘0)", "适应窗口 (⌘0)")) {
                    bridge.fitToWindow()
                }
                .keyboardShortcut("0", modifiers: .command)

                EditorBarButton(systemImage: "plus.magnifyingglass", tooltip: L10n.t("Zoom In (⌘+)", "放大 (⌘+)")) {
                    bridge.zoomIn()
                }
                .keyboardShortcut("=", modifiers: .command)

                HairlineDivider(vertical: true).frame(height: 14).padding(.horizontal, 4)

                EditorBarButton(systemImage: "magnifyingglass", tooltip: L10n.t("Find in PDF (⌘F)", "页内搜索 (⌘F)"), isPrimary: showSearchBar) {
                    showSearchBar.toggle()
                    if showSearchBar {
                        searchFocused = true
                    } else {
                        searchQuery = ""
                        bridge.clearSearch()
                    }
                }
                .keyboardShortcut("f", modifiers: .command)

                EditorBarButton(systemImage: "highlighter", tooltip: L10n.t("Highlight Selection", "高亮选中文本")) {
                    store.pushPDFUndoSnapshot(documentID: document.id)
                    if bridge.highlightCurrentSelection() {
                        store.markPDFDirty(documentID: document.id, message: L10n.t("Highlight added (unsaved)", "已添加高亮批注（未保存）"))
                    } else {
                        store.statusMessage = L10n.t("Select text in the PDF first", "请先划选 PDF 文字再高亮")
                    }
                }

                HairlineDivider(vertical: true).frame(height: 14).padding(.horizontal, 4)

                EditorBarButton(
                    "OCR",
                    systemImage: "text.viewfinder",
                    tooltip: L10n.t("Extract Text / Offline OCR", "提取文本 / 离线 OCR"),
                    isDisabled: store.isOCRWorking
                ) {
                    ocrRangeText = "\(bridge.currentPageIndex + 1)-\(min(bridge.pageCount, bridge.currentPageIndex + 3))"
                    showOCRPopover = true
                }
                .popover(isPresented: $showOCRPopover) {
                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            showOCRPopover = false
                            let pageIdx = bridge.currentPageIndex
                            Task {
                                let text = await store.runOCROnSelectedDocument(pageIndices: [pageIdx])
                                store.chatMessages.append(
                                    ChatMessage(role: .tool, content: text, toolName: "OCR · P\(pageIdx + 1)")
                                )
                            }
                        } label: {
                            HStack {
                                Image(systemName: "doc")
                                    .font(.system(size: 11))
                                Text(L10n.t("Current Page (Page \(bridge.currentPageIndex + 1))", "当前页（第 \(bridge.currentPageIndex + 1) 页）"))
                                    .font(.system(size: 12))
                                Spacer()
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .stroke(AppTheme.border, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)

                        Button {
                            showOCRPopover = false
                            Task {
                                let text = await store.runOCROnSelectedDocument(pageIndices: nil)
                                store.chatMessages.append(
                                    ChatMessage(role: .tool, content: text, toolName: "OCR · \(bridge.pageCount)P")
                                )
                            }
                        } label: {
                            HStack {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 11))
                                Text(L10n.t("All Pages (\(bridge.pageCount) pages)", "全部页面（共 \(bridge.pageCount) 页）"))
                                    .font(.system(size: 12))
                                Spacer()
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .stroke(AppTheme.border, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)

                        HairlineDivider()

                        Text(L10n.t("Page Range (e.g. 1-3, 5)", "指定页码（如 1-3, 5）"))
                            .font(.system(size: 11))
                            .foregroundStyle(AppTheme.secondaryText)

                        HStack(spacing: 6) {
                            TextField("1-3, 5", text: $ocrRangeText)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12, design: .monospaced))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .frame(width: 130)
                                .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .stroke(AppTheme.border, lineWidth: 1)
                                )
                                .onSubmit { runRangeOCR() }
                            EditorBarButton(L10n.t("Run", "识别"), isPrimary: true) {
                                runRangeOCR()
                            }
                        }
                    }
                    .padding(12)
                    .frame(width: 224)
                    .background(AppTheme.windowBg)
                    .foregroundStyle(AppTheme.primaryText)
                }

                EditorBarButton(systemImage: "printer", tooltip: L10n.t("Print (⌘P)", "打印 (⌘P)")) {
                    store.printCurrentDocument()
                }

                // Grouped "More Tools" menu (keeps toolbar clean as tools grow)
                Menu {
                    Section(L10n.t("Pages", "页面")) {
                        Button(L10n.t("Rotate Current Page 90°", "旋转当前页 90°")) {
                            store.rotatePDFPageInMemory(documentID: document.id, zeroBasedIndex: bridge.currentPageIndex, by: 90)
                        }
                        Button(L10n.t("Extract Pages...", "提取指定页...")) {
                            extractRangeText = "\(bridge.currentPageIndex + 1)"
                            showExtractPopover = true
                        }
                        Button(L10n.t("Delete Current Page", "删除当前页"), role: .destructive) {
                            store.deletePDFPageInMemory(documentID: document.id, zeroBasedIndex: bridge.currentPageIndex)
                        }
                        .disabled(bridge.pageCount <= 1)

                        if store.pdfDocuments.count >= 2 {
                            Button(L10n.t("Merge Open PDFs (\(store.pdfDocuments.count))...", "合并已打开的 PDF (\(store.pdfDocuments.count) 份)...")) {
                                store.mergeAllPDFsWithSavePanel()
                            }
                        }
                    }

                    Section(L10n.t("Convert & Export", "转换与导出")) {
                        Button(L10n.t("Convert to Word (DOCX)", "转为 Word (DOCX)")) {
                            Task { await store.convertSelectedPDFToDocx() }
                        }
                        .disabled(store.isOCRWorking)

                        Button(L10n.t("Export Pages as PNG...", "导出为 PNG 图片...")) {
                            store.exportSelectedPDFToImages()
                        }
                    }

                    Section(L10n.t("Security & Watermark", "安全与水印")) {
                        Button(L10n.t("Add Text Watermark...", "添加斜向水印...")) {
                            showWatermarkPopover = true
                        }
                        Button(L10n.t("Encrypt & Save As PDF...", "加密另存为 PDF...")) {
                            encryptPassword = ""
                            showEncryptPopover = true
                        }
                    }

                    Section("AI") {
                        Button(L10n.t("Summarize Current PDF", "总结当前 PDF")) {
                            store.sendUserMessage(L10n.t("Extract text from the current PDF and summarize key points.", "请先提取当前 PDF 的文字内容，然后帮我总结核心要点"))
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(AppTheme.primaryText)
                        .frame(width: 24, height: 22)
                        .background(AppTheme.windowBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .stroke(AppTheme.border, lineWidth: 0.8)
                        )
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("更多 PDF 工具")
                .popover(isPresented: $showExtractPopover) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("提取页码（如 1-3, 5）")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(AppTheme.secondaryText)
                        HStack(spacing: 6) {
                            TextField("1-3, 5", text: $extractRangeText)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12, design: .monospaced))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .frame(width: 140)
                                .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .stroke(AppTheme.border, lineWidth: 1)
                                )
                                .onSubmit {
                                    showExtractPopover = false
                                    store.extractPDFPagesWithSavePanel(sourceURL: document.url, rangeSpec: extractRangeText)
                                }
                            EditorBarButton("导出", isPrimary: true) {
                                showExtractPopover = false
                                store.extractPDFPagesWithSavePanel(sourceURL: document.url, rangeSpec: extractRangeText)
                            }
                        }
                    }
                    .padding(12)
                    .background(AppTheme.windowBg)
                }
                .popover(isPresented: $showWatermarkPopover) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("斜向水印")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(AppTheme.secondaryText)
                        TextField("水印文字", text: $watermarkText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .frame(width: 190)
                            .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .stroke(AppTheme.border, lineWidth: 1)
                            )
                        HStack {
                            Text("透明度")
                                .font(.system(size: 11))
                                .foregroundStyle(AppTheme.secondaryText)
                            Slider(value: $watermarkOpacity, in: 0.06...0.45)
                                .tint(AppTheme.accent)
                            Text("\(Int(watermarkOpacity * 100))%")
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(AppTheme.secondaryText)
                                .frame(width: 30, alignment: .trailing)
                        }
                        HStack {
                            Spacer()
                            EditorBarButton("应用", isPrimary: true, isDisabled: watermarkText.trimmingCharacters(in: .whitespaces).isEmpty) {
                                showWatermarkPopover = false
                                store.applyWatermarkToSelectedPDF(text: watermarkText, opacity: watermarkOpacity)
                            }
                        }
                    }
                    .padding(12)
                    .frame(width: 220)
                    .background(AppTheme.windowBg)
                }
                .popover(isPresented: $showEncryptPopover) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("设置打开密码")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(AppTheme.secondaryText)
                        HStack(spacing: 6) {
                            SecureField("输入密码", text: $encryptPassword)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .frame(width: 140)
                                .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .stroke(AppTheme.border, lineWidth: 1)
                                )
                                .onSubmit {
                                    guard !encryptPassword.isEmpty else { return }
                                    let pwd = encryptPassword
                                    showEncryptPopover = false
                                    store.saveEncryptedSelectedPDF(password: pwd)
                                }
                            EditorBarButton("导出", isPrimary: true, isDisabled: encryptPassword.isEmpty) {
                                let pwd = encryptPassword
                                showEncryptPopover = false
                                store.saveEncryptedSelectedPDF(password: pwd)
                            }
                        }
                    }
                    .padding(12)
                    .background(AppTheme.windowBg)
                }

                Spacer()

                if bridge.pageCount > 0 {
                    Button {
                        goToPageText = "\(bridge.currentPageIndex + 1)"
                        showGoToPagePopover = true
                    } label: {
                        Text("\(bridge.currentPageIndex + 1) / \(bridge.pageCount)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(AppTheme.secondaryText)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(AppTheme.windowBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("点击跳转到指定页")
                    .popover(isPresented: $showGoToPagePopover) {
                        HStack(spacing: 6) {
                            TextField("页码", text: $goToPageText)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12, design: .monospaced))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .frame(width: 72)
                                .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .stroke(AppTheme.border, lineWidth: 1)
                                )
                                .onSubmit {
                                    if let p = Int(goToPageText.trimmingCharacters(in: .whitespaces)) {
                                        bridge.goToPage(oneBased: p)
                                    }
                                    showGoToPagePopover = false
                                }
                            EditorBarButton("跳转", isPrimary: true) {
                                if let p = Int(goToPageText.trimmingCharacters(in: .whitespaces)) {
                                    bridge.goToPage(oneBased: p)
                                }
                                showGoToPagePopover = false
                            }
                        }
                        .padding(10)
                        .background(AppTheme.windowBg)
                    }
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(AppTheme.paperBg)
            .zIndex(10)

            // Inline Search Bar (⌘F)
            if showSearchBar {
                HairlineDivider()
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(AppTheme.tertiaryText)
                    TextField("搜索 PDF 文本...", text: $searchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .focused($searchFocused)
                        .onChange(of: searchQuery) { _, newValue in
                            bridge.search(newValue)
                        }
                        .onSubmit {
                            bridge.stepSearch(delta: 1)
                        }

                    if !bridge.searchResults.isEmpty {
                        Text("\(bridge.currentMatchIndex + 1) / \(bridge.searchResults.count)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(AppTheme.secondaryText)
                    }

                    EditorBarButton(systemImage: "chevron.up", isDisabled: bridge.searchResults.isEmpty) {
                        bridge.stepSearch(delta: -1)
                    }
                    EditorBarButton(systemImage: "chevron.down", isDisabled: bridge.searchResults.isEmpty) {
                        bridge.stepSearch(delta: 1)
                    }
                    EditorBarButton(systemImage: "xmark") {
                        showSearchBar = false
                        searchQuery = ""
                        bridge.clearSearch()
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(AppTheme.sidebarBg)
            }

            HairlineDivider()

            PDFWorkspaceRepresentable(
                documentID: document.id,
                pdfDocument: store.pdfDocument(for: document.id),
                showThumbnails: showThumbnails,
                isHandMode: isHandMode,
                reloadToken: store.pdfReloadToken,
                bridge: bridge
            )
        }
        .onChange(of: bridge.currentPageIndex) { _, newValue in
            store.activePDFCurrentPage = newValue + 1
        }
        .onChange(of: bridge.pageCount) { _, newValue in
            store.activePDFTotalPages = newValue
        }
        .onAppear {
            store.activePDFCurrentPage = bridge.currentPageIndex + 1
            store.activePDFTotalPages = bridge.pageCount
        }
    }

    private func runRangeOCR() {
        let indices = PDFAndImageService.parsePageIndices(ocrRangeText, pageCount: bridge.pageCount)
        guard !indices.isEmpty else {
            store.statusMessage = L10n.t("Invalid page range", "页码格式无效")
            return
        }
        let label = ocrRangeText.trimmingCharacters(in: .whitespacesAndNewlines)
        showOCRPopover = false
        Task {
            let text = await store.runOCROnSelectedDocument(pageIndices: indices)
            store.chatMessages.append(
                ChatMessage(role: .tool, content: text, toolName: "OCR · \(label)")
            )
        }
    }
}
