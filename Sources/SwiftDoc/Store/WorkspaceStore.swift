import Foundation
import AppKit
import PDFKit
import Observation
import UniformTypeIdentifiers
import SwiftDocCore

/// Accessory view controller for NSSavePanel format dropdown (auto-updates allowedContentTypes & filename extension).
@MainActor
final class SaveFormatAccessory: NSObject {
    struct FormatOption {
        let label: String
        let ext: String
        let contentType: UTType
    }

    let options: [FormatOption]
    private(set) var selectedIndex: Int = 0
    private weak var panel: NSSavePanel?
    let containerView: NSView

    init(options: [FormatOption], panel: NSSavePanel) {
        self.options = options
        self.panel = panel
        self.containerView = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 34))
        super.init()

        let label = NSTextField(labelWithString: L10n.t("Format:", "格式："))
        label.font = .systemFont(ofSize: 12)
        label.frame = NSRect(x: 12, y: 8, width: 44, height: 18)

        let popup = NSPopUpButton(frame: NSRect(x: 58, y: 4, width: 186, height: 26), pullsDown: false)
        for opt in options {
            popup.addItem(withTitle: opt.label)
        }
        popup.target = self
        popup.action = #selector(selectionChanged(_:))

        containerView.addSubview(label)
        containerView.addSubview(popup)
    }

    var selectedOption: FormatOption {
        options[selectedIndex]
    }

    @objc private func selectionChanged(_ sender: NSPopUpButton) {
        let idx = sender.indexOfSelectedItem
        guard idx >= 0 && idx < options.count else { return }
        selectedIndex = idx
        let opt = options[idx]
        panel?.allowedContentTypes = [opt.contentType]
        if let currentName = panel?.nameFieldStringValue {
            let base = (currentName as NSString).deletingPathExtension
            panel?.nameFieldStringValue = "\(base).\(opt.ext)"
        }
    }
}

enum ActiveToolMode: Equatable {
    case imageToPDF
    case mergePDF
    case compress
}

@MainActor
@Observable
final class WorkspaceStore {
    var documents: [WorkspaceDocument] = []
    var selectedDocumentID: UUID?
    var recentDocuments: [RecentDocument] = []

    private static let recentStorageKey = "SwiftDoc.RecentDocuments.v1"

    init() {
        self.recentDocuments = Self.loadRecentDocuments()
    }

    // Image viewer state
    var imageZoom: CGFloat = 1.0
    var imageToPDFOptions = ImageToPDFOptions()

    // In-memory editing buffers keyed by document ID (never overwrite disk until ⌘S)
    var docxBuffers: [UUID: NSAttributedString] = [:]
    var pdfBuffers: [UUID: PDFDocument] = [:]
    var pdfUndoStacks: [UUID: [Data]] = [:]
    var pdfRedoStacks: [UUID: [Data]] = [:]
    var imageBuffers: [UUID: NSImage] = [:]
    var imageUndoStacks: [UUID: [NSImage]] = [:]
    var imageRedoStacks: [UUID: [NSImage]] = [:]
    var pdfReloadToken: Int = 0
    var imageEditToken: Int = 0

    // OCR state
    var isOCRWorking: Bool = false
    var showOCRResultSheet: Bool = false
    var ocrResultTitle: String = "OCR"
    var ocrResultText: String = ""

    // UI alerts / transient toast & live document status metadata
    var statusMessage: String = "" {
        didSet {
            scheduleToastDismissIfNeeded()
        }
    }
    var activePDFCurrentPage: Int = 1
    var activePDFTotalPages: Int = 0
    private var toastDismissTask: Task<Void, Never>?

    var activeTool: ActiveToolMode? = nil
    var showCommandPalette: Bool = false

    var showImageToPDFSheet: Bool {
        get { activeTool == .imageToPDF }
        set { activeTool = newValue ? .imageToPDF : (activeTool == .imageToPDF ? nil : activeTool) }
    }

    var showMergePDFSheet: Bool {
        get { activeTool == .mergePDF }
        set { activeTool = newValue ? .mergePDF : (activeTool == .mergePDF ? nil : activeTool) }
    }

    var showCompressSheet: Bool {
        get { activeTool == .compress }
        set { activeTool = newValue ? .compress : (activeTool == .compress ? nil : activeTool) }
    }

    private func scheduleToastDismissIfNeeded() {
        toastDismissTask?.cancel()
        guard !statusMessage.isEmpty else { return }
        // Keep persistent while OCR is actively running; auto-dismiss once finished
        if isOCRWorking { return }
        toastDismissTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            guard !Task.isCancelled else { return }
            if !self.isOCRWorking {
                self.statusMessage = ""
            }
        }
    }

    var selectedDocument: WorkspaceDocument? {
        guard let id = selectedDocumentID else { return nil }
        return documents.first(where: { $0.id == id })
    }

    var imageDocuments: [WorkspaceDocument] {
        documents.filter { $0.kind == .image }
    }

    var pdfDocuments: [WorkspaceDocument] {
        documents.filter { $0.kind == .pdf }
    }

    var unsavedDocuments: [WorkspaceDocument] {
        documents.filter { $0.isDirty }
    }

    // MARK: - File Management

    func openFilePanel() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [
            .image, .pdf, .rtf,
            UTType(filenameExtension: "docx") ?? .data,
            UTType(filenameExtension: "doc") ?? .data
        ]
        if panel.runModal() == .OK {
            addFiles(urls: panel.urls)
        }
    }

    func addFiles(urls: [URL]) {
        var lastAddedID: UUID?
        for url in urls {
            if let existing = documents.first(where: { !$0.isUntitled && $0.url == url }) {
                lastAddedID = existing.id
                continue
            }
            guard let kind = WorkspaceDocument.detectKind(for: url) else { continue }
            let doc = WorkspaceDocument(url: url, kind: kind)
            documents.append(doc)
            lastAddedID = doc.id

            switch kind {
            case .docx:
                if let attr = try? PDFAndImageService.loadAttributedString(from: url) {
                    docxBuffers[doc.id] = attr
                } else {
                    docxBuffers[doc.id] = NSAttributedString(string: "")
                }
            case .pdf:
                if let pdfDoc = PDFDocument(url: url) {
                    pdfBuffers[doc.id] = pdfDoc
                }
            case .image:
                break
            }
            recordRecent(url: url, kind: kind)
        }
        if let id = lastAddedID {
            activeTool = nil
            selectedDocumentID = id
            imageZoom = 1.0
            statusMessage = "已打开 \(urls.count) 个文件"
        }
    }

    /// Creates an in-memory draft DOCX without writing junk files to ~/Documents until the user saves (⌘S).
    @discardableResult
    func createNewDocx(initialText: String = "", suggestedName: String = "未命名文档.docx") -> WorkspaceDocument {
        let safeName = suggestedName.hasSuffix(".docx") ? suggestedName : "\(suggestedName).docx"
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("SwiftDocDrafts", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let draftURL = tempDir.appendingPathComponent("\(UUID().uuidString)_\(safeName)")

        let attr = NSAttributedString(
            string: initialText,
            attributes: [
                .font: NSFont.systemFont(ofSize: 14),
                .foregroundColor: AppTheme.nsPrimaryText
            ]
        )

        let doc = WorkspaceDocument(
            url: draftURL,
            name: safeName,
            kind: .docx,
            isUntitled: true,
            isDirty: !initialText.isEmpty
        )
        documents.append(doc)
        docxBuffers[doc.id] = attr
        activeTool = nil
        selectedDocumentID = doc.id
        statusMessage = "已新建草稿"
        return doc
    }

    /// Pastes an image directly from the macOS clipboard as an untitled draft (save via ⌘S when desired).
    @discardableResult
    func pasteImageFromClipboard() -> Bool {
        let pb = NSPasteboard.general
        guard let image = NSImage(pasteboard: pb),
              let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let pngData = rep.representation(using: .png, properties: [:]) else {
            statusMessage = "剪贴板中没有图片"
            return false
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        let fileName = "剪贴板_\(formatter.string(from: Date())).png"
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("SwiftDocClipboard", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(fileName)

        do {
            try pngData.write(to: url, options: .atomic)
            let doc = WorkspaceDocument(
                url: url,
                name: fileName,
                kind: .image,
                isUntitled: true,
                isDirty: true
            )
            documents.append(doc)
            activeTool = nil
            selectedDocumentID = doc.id
            imageZoom = 1.0
            statusMessage = "已粘贴剪贴板图片"
            return true
        } catch {
            statusMessage = "粘贴失败：\(error.localizedDescription)"
            return false
        }
    }

    // MARK: - Unified Close & Unsaved Confirmation

    func requestCloseDocument(_ id: UUID) {
        guard let doc = documents.first(where: { $0.id == id }) else { return }
        if doc.isDirty {
            let alert = NSAlert()
            alert.messageText = L10n.t("Save changes to \"\(doc.name)\"?", "是否保存对「\(doc.name)」的更改？")
            alert.informativeText = L10n.t("Your changes will be lost if you don't save them.", "如果不保存，未保存的更改将会丢失。")
            alert.alertStyle = .warning
            alert.addButton(withTitle: L10n.t("Save", "保存"))
            alert.addButton(withTitle: L10n.t("Don't Save", "不保存"))
            alert.addButton(withTitle: L10n.t("Cancel", "取消"))

            let response = alert.runModal()
            switch response {
            case .alertFirstButtonReturn:
                if !saveDocument(id: id) {
                    return // User cancelled save panel
                }
            case .alertSecondButtonReturn:
                break
            default:
                return
            }
        }
        removeDocumentForce(id)
    }

    func closeSelectedDocument() {
        if let id = selectedDocumentID {
            requestCloseDocument(id)
        }
    }

    func closeAllDocuments() {
        let dirtyDocs = unsavedDocuments
        if !dirtyDocs.isEmpty {
            let alert = NSAlert()
            alert.messageText = dirtyDocs.count == 1
                ? L10n.t("Save changes to \"\(dirtyDocs[0].name)\"?", "是否保存对「\(dirtyDocs[0].name)」的更改？")
                : L10n.t("Save changes to \(dirtyDocs.count) documents?", "有 \(dirtyDocs.count) 份文档尚未保存，是否先保存？")
            alert.informativeText = L10n.t("Your changes will be lost if you don't save them.", "如果不保存，未保存的更改将会丢失。")
            alert.alertStyle = .warning
            alert.addButton(withTitle: L10n.t("Save", "保存"))
            alert.addButton(withTitle: L10n.t("Don't Save", "不保存"))
            alert.addButton(withTitle: L10n.t("Cancel", "取消"))

            switch alert.runModal() {
            case .alertFirstButtonReturn:
                for doc in dirtyDocs {
                    if !saveDocument(id: doc.id) { return }
                }
            case .alertSecondButtonReturn:
                break
            default:
                return
            }
        }
        documents.removeAll()
        docxBuffers.removeAll()
        pdfBuffers.removeAll()
        pdfUndoStacks.removeAll()
        pdfRedoStacks.removeAll()
        imageBuffers.removeAll()
        imageUndoStacks.removeAll()
        imageRedoStacks.removeAll()
        selectedDocumentID = nil
    }

    func confirmQuitIfNeeded() -> Bool {
        let dirtyDocs = unsavedDocuments
        guard !dirtyDocs.isEmpty else { return true }

        let alert = NSAlert()
        alert.messageText = dirtyDocs.count == 1
            ? L10n.t("Save changes to \"\(dirtyDocs[0].name)\"?", "是否保存对「\(dirtyDocs[0].name)」的更改？")
            : L10n.t("Save changes to \(dirtyDocs.count) documents?", "有 \(dirtyDocs.count) 份文档尚未保存，是否先保存？")
        alert.informativeText = L10n.t("Your changes will be lost if you quit without saving.", "如果不保存，退出后未保存的更改将会丢失。")
        alert.alertStyle = .warning
        alert.addButton(withTitle: L10n.t("Save", "保存"))
        alert.addButton(withTitle: L10n.t("Don't Save & Quit", "不保存并退出"))
        alert.addButton(withTitle: L10n.t("Cancel", "取消"))

        switch alert.runModal() {
        case .alertFirstButtonReturn:
            for doc in dirtyDocs {
                if !saveDocument(id: doc.id) {
                    return false
                }
            }
            return true
        case .alertSecondButtonReturn:
            return true
        default:
            return false
        }
    }

    func removeDocumentForce(_ id: UUID) {
        documents.removeAll { $0.id == id }
        docxBuffers.removeValue(forKey: id)
        pdfBuffers.removeValue(forKey: id)
        pdfUndoStacks.removeValue(forKey: id)
        pdfRedoStacks.removeValue(forKey: id)
        imageBuffers.removeValue(forKey: id)
        imageUndoStacks.removeValue(forKey: id)
        imageRedoStacks.removeValue(forKey: id)
        if selectedDocumentID == id {
            selectedDocumentID = documents.first?.id
        }
    }

    func selectNextDocument(offset: Int) {
        guard !documents.isEmpty else { return }
        guard let currentID = selectedDocumentID,
              let idx = documents.firstIndex(where: { $0.id == currentID }) else {
            selectedDocumentID = documents.first?.id
            return
        }
        let nextIdx = (idx + offset + documents.count) % documents.count
        selectedDocumentID = documents[nextIdx].id
        imageZoom = 1.0
    }

    // MARK: - Unified Save (⌘S) & Save As (⇧⌘S)

    @discardableResult
    func saveCurrentDocument() -> Bool {
        guard let id = selectedDocumentID else { return false }
        return saveDocument(id: id)
    }

    @discardableResult
    func saveCurrentDocumentAs() -> Bool {
        guard let id = selectedDocumentID else { return false }
        return saveDocumentAs(id: id)
    }

    @discardableResult
    func saveDocument(id: UUID) -> Bool {
        guard let idx = documents.firstIndex(where: { $0.id == id }) else { return false }
        let doc = documents[idx]

        // Untitled drafts always prompt NSSavePanel first
        if doc.isUntitled {
            return saveDocumentAs(id: id)
        }

        do {
            switch doc.kind {
            case .docx:
                guard let attr = docxBuffers[doc.id] else { return false }
                try PDFAndImageService.saveAttributedString(attr, to: doc.url)
                documents[idx].isDirty = false

            case .image:
                if let buffered = imageBuffers[doc.id] {
                    try PDFAndImageService.saveNSImage(buffered, to: doc.url)
                } else {
                    try PDFAndImageService.saveImage(
                        from: doc.url,
                        rotationDegrees: doc.rotationDegrees,
                        to: doc.url
                    )
                }
                documents[idx].rotationDegrees = 0
                documents[idx].isDirty = false

            case .pdf:
                guard let pdfDoc = pdfBuffers[doc.id] ?? PDFDocument(url: doc.url) else { return false }
                try PDFAndImageService.savePDFDocument(pdfDoc, to: doc.url)
                documents[idx].isDirty = false
            }

            recordRecent(url: doc.url, kind: doc.kind)
            statusMessage = "已保存：\(doc.name)"
            return true
        } catch {
            statusMessage = "保存失败：\(error.localizedDescription)"
            return false
        }
    }

    @discardableResult
    func saveDocumentAs(id: UUID) -> Bool {
        guard let idx = documents.firstIndex(where: { $0.id == id }) else { return false }
        let doc = documents[idx]

        let panel = NSSavePanel()
        let baseName = (doc.name as NSString).deletingPathExtension
        let accessory: SaveFormatAccessory?

        switch doc.kind {
        case .docx:
            let docxType = UTType(filenameExtension: "docx") ?? .data
            let options = [
                SaveFormatAccessory.FormatOption(label: "Word 文档 (.docx)", ext: "docx", contentType: docxType),
                SaveFormatAccessory.FormatOption(label: "PDF 文档 (.pdf)", ext: "pdf", contentType: .pdf),
                SaveFormatAccessory.FormatOption(label: "富文本 (.rtf)", ext: "rtf", contentType: .rtf)
            ]
            let acc = SaveFormatAccessory(options: options, panel: panel)
            panel.accessoryView = acc.containerView
            panel.allowedContentTypes = [docxType]
            panel.nameFieldStringValue = "\(baseName).docx"
            accessory = acc

        case .image:
            let options = [
                SaveFormatAccessory.FormatOption(label: "PNG 图片 (.png)", ext: "png", contentType: .png),
                SaveFormatAccessory.FormatOption(label: "JPEG 图片 (.jpg)", ext: "jpg", contentType: .jpeg),
                SaveFormatAccessory.FormatOption(label: "PDF 文档 (.pdf)", ext: "pdf", contentType: .pdf)
            ]
            let acc = SaveFormatAccessory(options: options, panel: panel)
            panel.accessoryView = acc.containerView
            panel.allowedContentTypes = [.png]
            panel.nameFieldStringValue = "\(baseName).png"
            accessory = acc

        case .pdf:
            panel.allowedContentTypes = [.pdf]
            panel.nameFieldStringValue = "\(baseName).pdf"
            accessory = nil
        }

        guard panel.runModal() == .OK, let targetURL = panel.url else { return false }

        do {
            switch doc.kind {
            case .docx:
                guard let attr = docxBuffers[doc.id] else { return false }
                let chosenExt = accessory?.selectedOption.ext ?? targetURL.pathExtension.lowercased()
                if chosenExt == "pdf" {
                    try PDFAndImageService.exportAttributedStringToPDF(attr, to: targetURL)
                    addFiles(urls: [targetURL])
                    statusMessage = "已导出 PDF：\(targetURL.lastPathComponent)"
                } else {
                    try PDFAndImageService.saveAttributedString(attr, to: targetURL)
                    documents[idx].url = targetURL
                    documents[idx].name = targetURL.lastPathComponent
                    documents[idx].isUntitled = false
                    documents[idx].isDirty = false
                    recordRecent(url: targetURL, kind: .docx)
                    statusMessage = "已保存：\(targetURL.lastPathComponent)"
                }

            case .image:
                let chosenExt = accessory?.selectedOption.ext ?? targetURL.pathExtension.lowercased()
                if chosenExt == "pdf" {
                    try PDFAndImageService.convertImagesToPDF(
                        imageURLs: [doc.url],
                        rotations: [doc.url: doc.rotationDegrees],
                        options: imageToPDFOptions,
                        outputURL: targetURL
                    )
                    addFiles(urls: [targetURL])
                    statusMessage = "已导出 PDF：\(targetURL.lastPathComponent)"
                } else {
                    let format: NSBitmapImageRep.FileType = (chosenExt == "jpg") ? .jpeg : .png
                    if let buffered = imageBuffers[doc.id] {
                        try PDFAndImageService.saveNSImage(buffered, to: targetURL, format: format)
                    } else {
                        try PDFAndImageService.saveImage(
                            from: doc.url,
                            rotationDegrees: doc.rotationDegrees,
                            to: targetURL,
                            format: format
                        )
                    }
                    documents[idx].url = targetURL
                    documents[idx].name = targetURL.lastPathComponent
                    documents[idx].rotationDegrees = 0
                    documents[idx].isUntitled = false
                    documents[idx].isDirty = false
                    if let reloaded = NSImage(contentsOf: targetURL) {
                        imageBuffers[doc.id] = reloaded
                    }
                    recordRecent(url: targetURL, kind: .image)
                    statusMessage = "已保存：\(targetURL.lastPathComponent)"
                }

            case .pdf:
                guard let pdfDoc = pdfBuffers[doc.id] ?? PDFDocument(url: doc.url) else { return false }
                try PDFAndImageService.savePDFDocument(pdfDoc, to: targetURL)
                documents[idx].url = targetURL
                documents[idx].name = targetURL.lastPathComponent
                documents[idx].isUntitled = false
                documents[idx].isDirty = false
                if let reloaded = PDFDocument(url: targetURL) {
                    pdfBuffers[doc.id] = reloaded
                }
                pdfReloadToken += 1
                recordRecent(url: targetURL, kind: .pdf)
                statusMessage = "已保存：\(targetURL.lastPathComponent)"
            }
            return true
        } catch {
            statusMessage = "保存失败：\(error.localizedDescription)"
            return false
        }
    }

    // MARK: - Recent Documents

    private static func loadRecentDocuments() -> [RecentDocument] {
        guard let data = UserDefaults.standard.data(forKey: recentStorageKey),
              let list = try? JSONDecoder().decode([RecentDocument].self, from: data) else {
            return []
        }
        return list.filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    private func saveRecentDocuments() {
        if let data = try? JSONEncoder().encode(recentDocuments) {
            UserDefaults.standard.set(data, forKey: Self.recentStorageKey)
        }
    }

    func recordRecent(url: URL, kind: DocumentKind) {
        let path = url.path
        recentDocuments.removeAll { $0.path == path }
        recentDocuments.insert(
            RecentDocument(path: path, name: url.lastPathComponent, kind: kind, lastOpenedAt: Date()),
            at: 0
        )
        if recentDocuments.count > 20 {
            recentDocuments = Array(recentDocuments.prefix(20))
        }
        saveRecentDocuments()
    }

    func openRecent(_ recent: RecentDocument) {
        guard FileManager.default.fileExists(atPath: recent.path) else {
            recentDocuments.removeAll { $0.path == recent.path }
            saveRecentDocuments()
            statusMessage = "文件不存在：\(recent.name)"
            return
        }
        addFiles(urls: [recent.url])
    }

    func removeRecent(_ recent: RecentDocument) {
        recentDocuments.removeAll { $0.path == recent.path }
        saveRecentDocuments()
    }

    func clearRecentDocuments() {
        recentDocuments.removeAll()
        saveRecentDocuments()
    }

    // MARK: - Image Operations (In-Memory with Undo/Redo until ⌘S)

    func currentNSImage(for doc: WorkspaceDocument) -> NSImage? {
        if let buffered = imageBuffers[doc.id] {
            return buffered
        }
        guard let raw = NSImage(contentsOf: doc.url) else { return nil }
        return PDFAndImageService.rotatedImage(raw, degrees: doc.rotationDegrees)
    }

    func canUndoImage(_ id: UUID) -> Bool {
        !(imageUndoStacks[id]?.isEmpty ?? true)
    }

    func canRedoImage(_ id: UUID) -> Bool {
        !(imageRedoStacks[id]?.isEmpty ?? true)
    }

    private func pushImageUndoSnapshot(id: UUID, image: NSImage) {
        var stack = imageUndoStacks[id] ?? []
        stack.append(image)
        if stack.count > 20 { stack.removeFirst() }
        imageUndoStacks[id] = stack
        imageRedoStacks[id] = []
    }

    func undoSelectedImage() {
        guard let id = selectedDocumentID,
              let idx = documents.firstIndex(where: { $0.id == id }),
              documents[idx].kind == .image,
              var undoStack = imageUndoStacks[id],
              let previous = undoStack.popLast() else { return }

        if let current = currentNSImage(for: documents[idx]) {
            var redoStack = imageRedoStacks[id] ?? []
            redoStack.append(current)
            imageRedoStacks[id] = redoStack
        }
        imageUndoStacks[id] = undoStack
        imageBuffers[id] = previous
        documents[idx].isDirty = true
        imageEditToken += 1
        statusMessage = "已撤销"
    }

    func redoSelectedImage() {
        guard let id = selectedDocumentID,
              let idx = documents.firstIndex(where: { $0.id == id }),
              documents[idx].kind == .image,
              var redoStack = imageRedoStacks[id],
              let next = redoStack.popLast() else { return }

        if let current = currentNSImage(for: documents[idx]) {
            var undoStack = imageUndoStacks[id] ?? []
            undoStack.append(current)
            imageUndoStacks[id] = undoStack
        }
        imageRedoStacks[id] = redoStack
        imageBuffers[id] = next
        documents[idx].isDirty = true
        imageEditToken += 1
        statusMessage = "已重做"
    }

    func rotateSelectedImage(by degrees: Int) {
        guard let id = selectedDocumentID,
              let idx = documents.firstIndex(where: { $0.id == id }),
              documents[idx].kind == .image,
              let base = currentNSImage(for: documents[idx]) else { return }
        pushImageUndoSnapshot(id: id, image: base)
        imageBuffers[id] = PDFAndImageService.rotatedImage(base, degrees: degrees)
        documents[idx].rotationDegrees = (documents[idx].rotationDegrees + degrees + 360) % 360
        documents[idx].isDirty = true
        imageEditToken += 1
        statusMessage = "已旋转（未保存）"
    }

    func flipSelectedImage(horizontal: Bool) {
        guard let id = selectedDocumentID,
              let idx = documents.firstIndex(where: { $0.id == id }),
              documents[idx].kind == .image,
              let base = currentNSImage(for: documents[idx]) else { return }
        pushImageUndoSnapshot(id: id, image: base)
        imageBuffers[id] = PDFAndImageService.flippedImage(base, horizontal: horizontal)
        documents[idx].isDirty = true
        imageEditToken += 1
        statusMessage = horizontal ? "已水平翻转（未保存）" : "已垂直翻转（未保存）"
    }

    func cropSelectedImage(normalizedTopLeftRect rect: CGRect) {
        guard let id = selectedDocumentID,
              let idx = documents.firstIndex(where: { $0.id == id }),
              documents[idx].kind == .image,
              let base = currentNSImage(for: documents[idx]),
              let cropped = PDFAndImageService.croppedImage(base, normalizedTopLeftRect: rect) else { return }
        pushImageUndoSnapshot(id: id, image: base)
        imageBuffers[id] = cropped
        documents[idx].isDirty = true
        imageEditToken += 1
        statusMessage = "已裁剪为 \(Int(cropped.size.width)) × \(Int(cropped.size.height))（未保存）"
    }

    func resizeSelectedImage(targetWidth: CGFloat) {
        guard let id = selectedDocumentID,
              let idx = documents.firstIndex(where: { $0.id == id }),
              documents[idx].kind == .image,
              let base = currentNSImage(for: documents[idx]) else { return }
        pushImageUndoSnapshot(id: id, image: base)
        let resized = PDFAndImageService.resizedImage(base, targetWidth: targetWidth)
        imageBuffers[id] = resized
        documents[idx].isDirty = true
        imageEditToken += 1
        statusMessage = "已缩放至 \(Int(resized.size.width)) × \(Int(resized.size.height))（未保存）"
    }

    func copySelectedImageToClipboard() {
        guard let doc = selectedDocument, doc.kind == .image,
              let img = currentNSImage(for: doc) else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects([img])
        statusMessage = "已复制图片到剪贴板"
    }

    func convertImagesToPDFWithSavePanel(imageIDs: [UUID]? = nil) {
        let targetImages: [WorkspaceDocument]
        if let ids = imageIDs {
            let byID = Dictionary(uniqueKeysWithValues: documents.filter { $0.kind == .image }.map { ($0.id, $0) })
            targetImages = ids.compactMap { byID[$0] }
        } else {
            targetImages = imageDocuments
        }

        guard !targetImages.isEmpty else {
            statusMessage = "没有可转换的图片"
            return
        }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        let defaultName = targetImages.count == 1
            ? "\((targetImages[0].name as NSString).deletingPathExtension).pdf"
            : "合并图片_\(targetImages.count)页.pdf"
        panel.nameFieldStringValue = defaultName

        guard panel.runModal() == .OK, let outputURL = panel.url else { return }
        do {
            let rotations = Dictionary(uniqueKeysWithValues: targetImages.map { ($0.url, $0.rotationDegrees) })
            try PDFAndImageService.convertImagesToPDF(
                imageURLs: targetImages.map(\.url),
                rotations: rotations,
                options: imageToPDFOptions,
                outputURL: outputURL
            )
            addFiles(urls: [outputURL])
            statusMessage = "已导出 PDF（\(targetImages.count) 页）"
        } catch {
            statusMessage = "转换失败：\(error.localizedDescription)"
        }
    }

    // MARK: - DOCX Operations

    func updateDocxBuffer(for id: UUID, attributedString: NSAttributedString) {
        docxBuffers[id] = attributedString
        if let idx = documents.firstIndex(where: { $0.id == id }) {
            documents[idx].isDirty = true
        }
    }

    func exportSelectedDocxToPDF() {
        guard let doc = selectedDocument, doc.kind == .docx,
              let attr = docxBuffers[doc.id] else { return }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = "\((doc.name as NSString).deletingPathExtension).pdf"

        guard panel.runModal() == .OK, let outputURL = panel.url else { return }
        do {
            try PDFAndImageService.exportAttributedStringToPDF(attr, to: outputURL)
            addFiles(urls: [outputURL])
            statusMessage = "已导出 PDF"
        } catch {
            statusMessage = "导出失败：\(error.localizedDescription)"
        }
    }

    // MARK: - PDF In-Memory Page Operations (Non-destructive until ⌘S)

    func pdfDocument(for id: UUID) -> PDFDocument? {
        if let cached = pdfBuffers[id] {
            return cached
        }
        guard let doc = documents.first(where: { $0.id == id }),
              let loaded = PDFDocument(url: doc.url) else {
            return nil
        }
        pdfBuffers[id] = loaded
        return loaded
    }

    func canUndoPDF(_ id: UUID) -> Bool {
        !(pdfUndoStacks[id]?.isEmpty ?? true)
    }

    func canRedoPDF(_ id: UUID) -> Bool {
        !(pdfRedoStacks[id]?.isEmpty ?? true)
    }

    func pushPDFUndoSnapshot(documentID: UUID) {
        guard let pdfDoc = pdfDocument(for: documentID),
              let data = pdfDoc.dataRepresentation() else { return }
        var stack = pdfUndoStacks[documentID] ?? []
        stack.append(data)
        if stack.count > 15 { stack.removeFirst() }
        pdfUndoStacks[documentID] = stack
        pdfRedoStacks[documentID] = []
    }

    func undoSelectedPDF() {
        guard let id = selectedDocumentID,
              let idx = documents.firstIndex(where: { $0.id == id }),
              documents[idx].kind == .pdf,
              var undoStack = pdfUndoStacks[id],
              let prevData = undoStack.popLast(),
              let prevDoc = PDFDocument(data: prevData) else { return }

        if let curData = pdfDocument(for: id)?.dataRepresentation() {
            var redoStack = pdfRedoStacks[id] ?? []
            redoStack.append(curData)
            pdfRedoStacks[id] = redoStack
        }
        pdfUndoStacks[id] = undoStack
        pdfBuffers[id] = prevDoc
        documents[idx].isDirty = true
        pdfReloadToken += 1
        statusMessage = "已撤销"
    }

    func redoSelectedPDF() {
        guard let id = selectedDocumentID,
              let idx = documents.firstIndex(where: { $0.id == id }),
              documents[idx].kind == .pdf,
              var redoStack = pdfRedoStacks[id],
              let nextData = redoStack.popLast(),
              let nextDoc = PDFDocument(data: nextData) else { return }

        if let curData = pdfDocument(for: id)?.dataRepresentation() {
            var undoStack = pdfUndoStacks[id] ?? []
            undoStack.append(curData)
            pdfUndoStacks[id] = undoStack
        }
        pdfRedoStacks[id] = redoStack
        pdfBuffers[id] = nextDoc
        documents[idx].isDirty = true
        pdfReloadToken += 1
        statusMessage = "已重做"
    }

    func rotatePDFPageInMemory(documentID: UUID, zeroBasedIndex: Int, by degrees: Int = 90) {
        guard let idx = documents.firstIndex(where: { $0.id == documentID }),
              let pdfDoc = pdfDocument(for: documentID),
              let page = pdfDoc.page(at: zeroBasedIndex) else { return }
        pushPDFUndoSnapshot(documentID: documentID)
        page.rotation = (page.rotation + degrees + 360) % 360
        documents[idx].isDirty = true
        pdfReloadToken += 1
        statusMessage = "已旋转第 \(zeroBasedIndex + 1) 页（未保存）"
    }

    func deletePDFPageInMemory(documentID: UUID, zeroBasedIndex: Int) {
        guard let idx = documents.firstIndex(where: { $0.id == documentID }),
              let pdfDoc = pdfDocument(for: documentID),
              pdfDoc.pageCount > 1,
              zeroBasedIndex >= 0 && zeroBasedIndex < pdfDoc.pageCount else { return }
        pushPDFUndoSnapshot(documentID: documentID)
        pdfDoc.removePage(at: zeroBasedIndex)
        documents[idx].isDirty = true
        pdfReloadToken += 1
        statusMessage = "已删除第 \(zeroBasedIndex + 1) 页（未保存）"
    }

    func markPDFDirty(documentID: UUID, message: String = "已添加批注（未保存）") {
        if let idx = documents.firstIndex(where: { $0.id == documentID }) {
            documents[idx].isDirty = true
            statusMessage = message
        }
    }

    func exportSelectedPDFToImages() {
        guard let doc = selectedDocument, doc.kind == .pdf,
              let pdfDoc = pdfDocument(for: doc.id) else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "导出到此文件夹"
        guard panel.runModal() == .OK, let folderURL = panel.url else { return }
        let baseName = (doc.name as NSString).deletingPathExtension
        do {
            let exported = try PDFAndImageService.exportPDFPagesToPNG(
                pdfDocument: pdfDoc,
                baseName: baseName,
                outputDirectory: folderURL
            )
            statusMessage = "已导出 \(exported.count) 张 PNG 到 \(folderURL.lastPathComponent)"
            NSWorkspace.shared.activateFileViewerSelecting(exported.prefix(1).map { $0 })
        } catch {
            statusMessage = "导出图片失败：\(error.localizedDescription)"
        }
    }

    func applyWatermarkToSelectedPDF(text: String, opacity: CGFloat) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let doc = selectedDocument, doc.kind == .pdf,
              let idx = documents.firstIndex(where: { $0.id == doc.id }),
              let pdfDoc = pdfDocument(for: doc.id) else { return }
        do {
            pushPDFUndoSnapshot(documentID: doc.id)
            let watermarked = try PDFAndImageService.applyTextWatermark(to: pdfDoc, text: trimmed, opacity: opacity)
            pdfBuffers[doc.id] = watermarked
            documents[idx].isDirty = true
            pdfReloadToken += 1
            statusMessage = "已添加水印（未保存）"
        } catch {
            statusMessage = "添加水印失败：\(error.localizedDescription)"
        }
    }

    func saveEncryptedSelectedPDF(password: String) {
        guard !password.isEmpty,
              let doc = selectedDocument, doc.kind == .pdf,
              let pdfDoc = pdfDocument(for: doc.id) else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        let base = (doc.name as NSString).deletingPathExtension
        panel.nameFieldStringValue = "\(base)_加密.pdf"
        guard panel.runModal() == .OK, let outputURL = panel.url else { return }
        do {
            try PDFAndImageService.saveEncryptedPDF(pdfDoc, to: outputURL, password: password)
            statusMessage = "已加密导出：\(outputURL.lastPathComponent)"
            NSWorkspace.shared.activateFileViewerSelecting([outputURL])
        } catch {
            statusMessage = "加密失败：\(error.localizedDescription)"
        }
    }

    func convertSelectedPDFToDocx() async {
        guard let doc = selectedDocument, doc.kind == .pdf else { return }
        isOCRWorking = true
        statusMessage = "正在转换 PDF 为 DOCX..."
        defer { isOCRWorking = false }

        do {
            let extracted = try await OCRService.extractText(fromPDFURL: doc.url) { current, total in
                self.statusMessage = L10n.t("Converting PDF (\(current)/\(total))...", "正在转换第 \(current)/\(total) 页...")
            }
            let base = (doc.name as NSString).deletingPathExtension
            createNewDocx(initialText: extracted, suggestedName: "\(base).docx")
            statusMessage = "已转换为 DOCX 草稿（按 ⌘S 保存）"
        } catch {
            statusMessage = "转换失败：\(error.localizedDescription)"
        }
    }

    /// Inserts AI output into the currently open DOCX, or creates a new DOCX draft if none is active.
    func insertTextIntoDocx(_ text: String) {
        if let doc = selectedDocument, doc.kind == .docx,
           let idx = documents.firstIndex(where: { $0.id == doc.id }) {
            let existing = docxBuffers[doc.id]?.string ?? ""
            let combined = existing.isEmpty ? text : "\(existing)\n\n\(text)"
            docxBuffers[doc.id] = NSAttributedString(
                string: combined,
                attributes: [
                    .font: NSFont.systemFont(ofSize: 14),
                    .foregroundColor: AppTheme.nsPrimaryText
                ]
            )
            documents[idx].isDirty = true
            statusMessage = "已写入「\(doc.name)」"
        } else {
            createNewDocx(initialText: text, suggestedName: "AI笔记.docx")
        }
    }

    func mergeAllPDFsWithSavePanel() {
        activeTool = .mergePDF
    }

    /// Standalone Word -> PDF converter (uses active DOCX if open, otherwise prompts to pick a Word file).
    func runWordToPDFTool() {
        if let doc = selectedDocument, doc.kind == .docx {
            exportSelectedDocxToPDF()
            return
        }
        let openPanel = NSOpenPanel()
        openPanel.allowsMultipleSelection = false
        openPanel.canChooseFiles = true
        openPanel.allowedContentTypes = [
            UTType(filenameExtension: "docx") ?? .data,
            UTType(filenameExtension: "doc") ?? .data,
            .rtf
        ]
        guard openPanel.runModal() == .OK, let srcURL = openPanel.url else { return }

        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.pdf]
        savePanel.nameFieldStringValue = "\((srcURL.lastPathComponent as NSString).deletingPathExtension).pdf"
        guard savePanel.runModal() == .OK, let outURL = savePanel.url else { return }

        do {
            let attr = try PDFAndImageService.loadAttributedString(from: srcURL)
            try PDFAndImageService.exportAttributedStringToPDF(attr, to: outURL)
            addFiles(urls: [outURL])
            statusMessage = L10n.t("Converted Word to PDF", "已将 Word 转为 PDF")
        } catch {
            statusMessage = L10n.t("Conversion failed: \(error.localizedDescription)", "转换失败：\(error.localizedDescription)")
        }
    }

    /// Standalone PDF -> Word converter (uses active PDF if open, otherwise prompts to pick a PDF file).
    func runPDFToWordTool() {
        if let doc = selectedDocument, doc.kind == .pdf {
            Task { await convertSelectedPDFToDocx() }
            return
        }
        let openPanel = NSOpenPanel()
        openPanel.allowsMultipleSelection = false
        openPanel.canChooseFiles = true
        openPanel.allowedContentTypes = [.pdf]
        guard openPanel.runModal() == .OK, let srcURL = openPanel.url else { return }

        Task {
            isOCRWorking = true
            defer {
                isOCRWorking = false
                scheduleToastDismissIfNeeded()
            }
            do {
                let text = try await OCRService.extractText(fromPDFURL: srcURL) { cur, total in
                    self.statusMessage = L10n.t("Converting PDF (\(cur)/\(total))...", "正在转换第 \(cur)/\(total) 页...")
                }
                let base = (srcURL.lastPathComponent as NSString).deletingPathExtension
                createNewDocx(initialText: text, suggestedName: "\(base).docx")
                statusMessage = L10n.t("Converted PDF to Word draft", "已转为 Word 草稿（按 ⌘S 保存）")
            } catch {
                statusMessage = L10n.t("Conversion failed: \(error.localizedDescription)", "转换失败：\(error.localizedDescription)")
            }
        }
    }

    func extractPDFPagesWithSavePanel(sourceURL: URL, rangeSpec: String) {
        guard let pdfDoc = PDFDocument(url: sourceURL) else { return }
        let indices = PDFAndImageService.parsePageIndices(rangeSpec, pageCount: pdfDoc.pageCount)
        guard !indices.isEmpty else {
            statusMessage = "页码格式无效"
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = "\((sourceURL.lastPathComponent as NSString).deletingPathExtension)_提取.pdf"
        guard panel.runModal() == .OK, let outputURL = panel.url else { return }
        do {
            try PDFAndImageService.extractPDFPages(from: sourceURL, zeroBasedIndices: indices, outputURL: outputURL)
            addFiles(urls: [outputURL])
            statusMessage = "已提取 \(indices.count) 页"
        } catch {
            statusMessage = "提取失败：\(error.localizedDescription)"
        }
    }

    /// Prepares a shareable file URL for macOS NSSharingServicePicker.
    /// If the document is an untitled draft or has unsaved in-memory edits, writes a clean snapshot with its display name.
    func shareableURL(for doc: WorkspaceDocument) -> URL? {
        if !doc.isUntitled && !doc.isDirty && FileManager.default.fileExists(atPath: doc.url.path) {
            return doc.url
        }

        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("SwiftDocShare", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let targetURL = dir.appendingPathComponent(doc.name)

        do {
            switch doc.kind {
            case .docx:
                let attr = docxBuffers[doc.id] ?? NSAttributedString(string: "")
                try PDFAndImageService.saveAttributedString(attr, to: targetURL)
            case .image:
                if let img = currentNSImage(for: doc) {
                    try PDFAndImageService.saveNSImage(img, to: targetURL)
                } else {
                    try FileManager.default.copyItem(at: doc.url, to: targetURL)
                }
            case .pdf:
                if let pdfDoc = pdfDocument(for: doc.id) {
                    try PDFAndImageService.savePDFDocument(pdfDoc, to: targetURL)
                } else {
                    try FileManager.default.copyItem(at: doc.url, to: targetURL)
                }
            }
            return targetURL
        } catch {
            statusMessage = "准备分享文件失败：\(error.localizedDescription)"
            return FileManager.default.fileExists(atPath: doc.url.path) ? doc.url : nil
        }
    }

    func presentSystemShareSheet(for doc: WorkspaceDocument, relativeTo view: NSView? = nil) {
        guard let url = shareableURL(for: doc) else { return }
        let picker = NSSharingServicePicker(items: [url])
        if let anchorView = view {
            picker.show(relativeTo: anchorView.bounds, of: anchorView, preferredEdge: .minY)
        } else if let contentView = NSApp.keyWindow?.contentView {
            let rect = NSRect(x: contentView.bounds.midX, y: contentView.bounds.maxY - 40, width: 1, height: 1)
            picker.show(relativeTo: rect, of: contentView, preferredEdge: .minY)
        }
    }

    // MARK: - Print

    func printCurrentDocument() {
        guard let doc = selectedDocument else { return }
        switch doc.kind {
        case .image:
            if let img = currentNSImage(for: doc) {
                PrintService.printNSImage(img)
            } else {
                PrintService.printImage(url: doc.url, rotationDegrees: doc.rotationDegrees)
            }
        case .pdf:
            if let pdfDoc = pdfDocument(for: doc.id) {
                let printInfo = NSPrintInfo.shared.copy() as? NSPrintInfo ?? NSPrintInfo()
                printInfo.horizontalPagination = .fit
                printInfo.verticalPagination = .fit
                printInfo.isHorizontallyCentered = true
                printInfo.isVerticallyCentered = true
                if let op = pdfDoc.printOperation(for: printInfo, scalingMode: .pageScaleToFit, autoRotate: true) {
                    op.showsPrintPanel = true
                    op.showsProgressPanel = true
                    op.run()
                }
            }
        case .docx:
            if let attr = docxBuffers[doc.id] {
                PrintService.printAttributedString(attr)
            }
        }
    }

    // MARK: - Local Apple Vision OCR

    func runOCROnSelectedDocument(pageIndices: [Int]? = nil) async -> String {
        guard let doc = selectedDocument,
              let idx = documents.firstIndex(where: { $0.id == doc.id }) else {
            return L10n.t("No document selected.", "当前未选中任何文档。")
        }
        isOCRWorking = true
        defer {
            isOCRWorking = false
            scheduleToastDismissIfNeeded()
        }

        do {
            let text: String
            switch doc.kind {
            case .image:
                text = try await OCRService.recognizeText(fromImageURL: doc.url)
            case .pdf:
                text = try await OCRService.extractText(fromPDFURL: doc.url, pageIndices: pageIndices) { current, total in
                    self.statusMessage = L10n.t("OCR page \(current)/\(total)...", "正在识别第 \(current)/\(total) 页...")
                }
            case .docx:
                text = docxBuffers[doc.id]?.string ?? ""
            }
            documents[idx].cachedOCRText = text
            statusMessage = L10n.t("OCR done (\(text.count) chars)", "识别完成（\(text.count) 字）")
            return text.isEmpty ? L10n.t("(No text detected)", "（未识别到文字）") : text
        } catch {
            statusMessage = L10n.t("OCR failed: \(error.localizedDescription)", "OCR 失败：\(error.localizedDescription)")
            return "OCR error: \(error.localizedDescription)"
        }
    }

    func runOCRAndShowSheet(title: String = "OCR", pageIndices: [Int]? = nil) async {
        let text = await runOCROnSelectedDocument(pageIndices: pageIndices)
        ocrResultTitle = title
        ocrResultText = text
        showOCRResultSheet = true
    }
}
