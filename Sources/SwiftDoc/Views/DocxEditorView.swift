import SwiftUI
import AppKit
import Observation
import SwiftDocCore

@MainActor
@Observable
final class DocxEditorBridge {
    weak var textView: NSTextView?
    var canUndo: Bool = false
    var canRedo: Bool = false

    func syncUndoState() {
        canUndo = textView?.undoManager?.canUndo ?? false
        canRedo = textView?.undoManager?.canRedo ?? false
    }

    func undo() {
        textView?.undoManager?.undo()
        syncUndoState()
    }

    func redo() {
        textView?.undoManager?.redo()
        syncUndoState()
    }

    func applyParagraphStyle(fontSize: CGFloat, bold: Bool) {
        guard let tv = textView else { return }
        let targetFont = bold
            ? NSFont.boldSystemFont(ofSize: fontSize)
            : NSFont.systemFont(ofSize: fontSize)
        let selectedRange = tv.selectedRange()
        let lineRange = (tv.string as NSString).lineRange(for: selectedRange)
        if lineRange.length > 0, let storage = tv.textStorage {
            storage.beginEditing()
            storage.addAttribute(.font, value: targetFont, range: lineRange)
            storage.endEditing()
            tv.didChangeText()
        } else {
            var attrs = tv.typingAttributes
            attrs[.font] = targetFont
            tv.typingAttributes = attrs
        }
    }

    func toggleBulletOnCurrentLine() {
        guard let tv = textView else { return }
        let selectedRange = tv.selectedRange()
        let nsStr = tv.string as NSString
        let lineRange = nsStr.lineRange(for: selectedRange)
        let lineText = nsStr.substring(with: lineRange)
        if lineText.hasPrefix("• ") {
            let removeRange = NSRange(location: lineRange.location, length: 2)
            tv.insertText("", replacementRange: removeRange)
        } else {
            let insertRange = NSRange(location: lineRange.location, length: 0)
            tv.insertText("• ", replacementRange: insertRange)
        }
    }

    func applyFontSize(_ size: CGFloat) {
        guard let tv = textView else { return }
        let selectedRange = tv.selectedRange()
        if selectedRange.length > 0, let storage = tv.textStorage {
            storage.beginEditing()
            storage.enumerateAttribute(.font, in: selectedRange) { value, range, _ in
                let currentFont = (value as? NSFont) ?? NSFont.systemFont(ofSize: size)
                let newFont = NSFontManager.shared.convert(currentFont, toSize: size)
                storage.addAttribute(.font, value: newFont, range: range)
            }
            storage.endEditing()
            tv.didChangeText()
        } else {
            var attrs = tv.typingAttributes
            let currentFont = (attrs[.font] as? NSFont) ?? NSFont.systemFont(ofSize: size)
            attrs[.font] = NSFontManager.shared.convert(currentFont, toSize: size)
            tv.typingAttributes = attrs
        }
    }

    func insertImageFromPanel() {
        guard let tv = textView else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url,
              let image = NSImage(contentsOf: url) else { return }

        // Scale down wide images so they fit nicely on the paper
        let maxW: CGFloat = 520
        if image.size.width > maxW {
            let ratio = maxW / image.size.width
            image.size = NSSize(width: maxW, height: image.size.height * ratio)
        }

        let attachment = NSTextAttachment()
        attachment.image = image
        let attrImage = NSAttributedString(attachment: attachment)
        tv.insertText(attrImage, replacementRange: tv.selectedRange())
    }

    func openFindBar() {
        guard let tv = textView else { return }
        let item = NSMenuItem()
        item.tag = Int(NSTextFinder.Action.showFindInterface.rawValue)
        tv.performTextFinderAction(item)
    }
}

struct PaperRichTextEditor: NSViewRepresentable {
    let attributedText: NSAttributedString
    let bridge: DocxEditorBridge
    let onTextChange: (NSAttributedString) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onTextChange: onTextChange)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = true
        scrollView.backgroundColor = AppTheme.nsPaperBg

        let textView = NSTextView()
        textView.delegate = context.coordinator
        textView.isRichText = true
        textView.allowsUndo = true
        textView.usesFontPanel = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.usesRuler = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 720, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainerInset = NSSize(width: 56, height: 48)
        textView.backgroundColor = AppTheme.nsPaperBg
        textView.textColor = AppTheme.nsPrimaryText
        textView.textStorage?.setAttributedString(attributedText)

        scrollView.documentView = textView
        context.coordinator.textView = textView
        Task { @MainActor in
            bridge.textView = textView
        }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        if !context.coordinator.isEditing && textView.attributedString() != attributedText {
            let selectedRanges = textView.selectedRanges
            textView.textStorage?.setAttributedString(attributedText)
            textView.selectedRanges = selectedRanges
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        let onTextChange: (NSAttributedString) -> Void
        weak var textView: NSTextView?
        var isEditing = false

        init(onTextChange: @escaping (NSAttributedString) -> Void) {
            self.onTextChange = onTextChange
        }

        func textDidBeginEditing(_ notification: Notification) {
            isEditing = true
        }

        func textDidEndEditing(_ notification: Notification) {
            isEditing = false
        }

        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            let copy = NSAttributedString(attributedString: tv.attributedString())
            onTextChange(copy)
        }
    }
}

struct DocxEditorView: View {
    @Bindable var store: WorkspaceStore
    let document: WorkspaceDocument
    @State private var bridge = DocxEditorBridge()
    @State private var selectedFontSize: CGFloat = 14

    private let fontSizes: [CGFloat] = [12, 14, 16, 18, 22, 28]

    private var currentAttributedText: NSAttributedString {
        store.docxBuffers[document.id] ?? NSAttributedString(string: "")
    }

    private var isDirty: Bool {
        document.isDirty || document.isUntitled
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                EditorBarButton(
                    systemImage: "arrow.uturn.backward",
                    tooltip: L10n.t("Undo (⌘Z)", "上一步 / 撤销 (⌘Z)"),
                    isDisabled: !bridge.canUndo
                ) {
                    bridge.undo()
                }

                EditorBarButton(
                    systemImage: "arrow.uturn.forward",
                    tooltip: L10n.t("Redo (⇧⌘Z)", "下一步 / 重做 (⇧⌘Z)"),
                    isDisabled: !bridge.canRedo
                ) {
                    bridge.redo()
                }

                HairlineDivider(vertical: true).frame(height: 14).padding(.horizontal, 4)

                Menu {
                    Button(L10n.t("Body", "正文")) {
                        selectedFontSize = 14
                        bridge.applyParagraphStyle(fontSize: 14, bold: false)
                    }
                    Button(L10n.t("Heading 1", "标题 1")) {
                        selectedFontSize = 24
                        bridge.applyParagraphStyle(fontSize: 24, bold: true)
                    }
                    Button(L10n.t("Heading 2", "标题 2")) {
                        selectedFontSize = 19
                        bridge.applyParagraphStyle(fontSize: 19, bold: true)
                    }
                    Button(L10n.t("Heading 3", "标题 3")) {
                        selectedFontSize = 16
                        bridge.applyParagraphStyle(fontSize: 16, bold: true)
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text(L10n.t("Style", "样式"))
                            .font(.system(size: 11.5))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8.5))
                    }
                    .foregroundStyle(AppTheme.primaryText)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(AppTheme.windowBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .stroke(AppTheme.border, lineWidth: 1)
                    )
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help(L10n.t("Paragraph Style", "段落样式"))

                Menu {
                    ForEach(fontSizes, id: \.self) { size in
                        Button("\(Int(size)) pt") {
                            selectedFontSize = size
                            bridge.applyFontSize(size)
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text("\(Int(selectedFontSize))")
                            .font(.system(size: 11.5, design: .monospaced))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8.5))
                    }
                    .foregroundStyle(AppTheme.primaryText)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(AppTheme.windowBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .stroke(AppTheme.border, lineWidth: 1)
                    )
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("字号")

                EditorBarButton(systemImage: "bold", tooltip: L10n.t("Bold (⌘B)", "加粗 (⌘B)")) {
                    NSApp.sendAction(#selector(NSFontManager.addFontTrait(_:)), to: nil, from: boldSender)
                }

                EditorBarButton(systemImage: "italic", tooltip: L10n.t("Italic (⌘I)", "斜体 (⌘I)")) {
                    NSApp.sendAction(#selector(NSFontManager.addFontTrait(_:)), to: nil, from: italicSender)
                }

                EditorBarButton(systemImage: "underline", tooltip: L10n.t("Underline (⌘U)", "下划线 (⌘U)")) {
                    NSApp.sendAction(#selector(NSText.underline(_:)), to: nil, from: nil)
                }

                HairlineDivider(vertical: true).frame(height: 14).padding(.horizontal, 4)

                EditorBarButton(systemImage: "text.alignleft", tooltip: L10n.t("Align Left", "左对齐")) {
                    NSApp.sendAction(#selector(NSText.alignLeft(_:)), to: nil, from: nil)
                }

                EditorBarButton(systemImage: "text.aligncenter", tooltip: L10n.t("Align Center", "居中对齐")) {
                    NSApp.sendAction(#selector(NSText.alignCenter(_:)), to: nil, from: nil)
                }

                EditorBarButton(systemImage: "text.alignright", tooltip: L10n.t("Align Right", "右对齐")) {
                    NSApp.sendAction(#selector(NSText.alignRight(_:)), to: nil, from: nil)
                }

                HairlineDivider(vertical: true).frame(height: 14).padding(.horizontal, 4)

                EditorBarButton(systemImage: "list.bullet", tooltip: L10n.t("Bulleted List", "无序列表")) {
                    bridge.toggleBulletOnCurrentLine()
                }

                EditorBarButton(systemImage: "photo.badge.plus", tooltip: L10n.t("Insert Image", "插入图片")) {
                    bridge.insertImageFromPanel()
                }

                EditorBarButton(systemImage: "magnifyingglass", tooltip: L10n.t("Find & Replace (⌘F)", "查找替换 (⌘F)")) {
                    bridge.openFindBar()
                }
                .keyboardShortcut("f", modifiers: .command)

                EditorBarButton("PDF", systemImage: "doc.richtext", tooltip: L10n.t("Export as PDF", "导出为 PDF")) {
                    store.exportSelectedDocxToPDF()
                }

                EditorBarButton(systemImage: "printer", tooltip: L10n.t("Print (⌘P)", "打印 (⌘P)")) {
                    store.printCurrentDocument()
                }

                Menu {
                    Button(L10n.t("Save As... (⇧⌘S)", "另存为... (⇧⌘S)")) {
                        _ = store.saveCurrentDocumentAs()
                    }
                    Button(L10n.t("Font Panel", "字体面板")) {
                        NSFontManager.shared.orderFrontFontPanel(nil)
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
                .help("更多文档工具")

                Spacer()

                Text(L10n.t("\(currentAttributedText.string.count) chars", "\(currentAttributedText.string.count) 字"))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(AppTheme.secondaryText)
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(AppTheme.paperBg)
            .zIndex(10)

            HairlineDivider()

            GeometryReader { geo in
                let paperWidth = min(max(geo.size.width - 56, 520), 800)
                ZStack {
                    AppTheme.windowBg

                    PaperRichTextEditor(
                        attributedText: currentAttributedText,
                        bridge: bridge,
                        onTextChange: { updated in
                            store.updateDocxBuffer(for: document.id, attributedString: updated)
                            bridge.syncUndoState()
                        }
                    )
                    .frame(width: paperWidth)
                    .background(AppTheme.paperBg)
                    .overlay(
                        Rectangle()
                            .stroke(AppTheme.border, lineWidth: 1)
                    )
                    .padding(.vertical, 18)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var boldSender: NSButton {
        let btn = NSButton()
        btn.tag = Int(NSFontTraitMask.boldFontMask.rawValue)
        return btn
    }

    private var italicSender: NSButton {
        let btn = NSButton()
        btn.tag = Int(NSFontTraitMask.italicFontMask.rawValue)
        return btn
    }
}
