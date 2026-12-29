import SwiftUI
import AppKit

struct ImageViewerView: View {
    @Bindable var store: WorkspaceStore
    let document: WorkspaceDocument

    @State private var isHandToolActive = true
    @State private var isCropping = false
    @State private var cropRectNormalized = CGRect(x: 0.1, y: 0.1, width: 0.8, height: 0.8)
    @State private var cropDragStart: CGPoint?
    @State private var showResizePopover = false
    @State private var resizeWidthText = "1280"

    @State private var panOffset: CGSize = .zero
    @State private var dragStartOffset: CGSize = .zero
    @State private var isDragging = false
    @State private var pinchBaseZoom: CGFloat?
    @State private var eventMonitor: Any?

    private var loadedImage: NSImage? {
        _ = store.imageEditToken
        return store.currentNSImage(for: document)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                if isCropping {
                    Text(L10n.t("Drag to select crop area", "拖选裁剪区域"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(AppTheme.secondaryText)
                        .padding(.horizontal, 4)

                    EditorBarButton(L10n.t("Apply Crop", "应用裁剪"), systemImage: "checkmark", isPrimary: true) {
                        store.cropSelectedImage(normalizedTopLeftRect: cropRectNormalized)
                        isCropping = false
                        resetView()
                    }

                    EditorBarButton(L10n.t("Cancel", "取消"), systemImage: "xmark") {
                        isCropping = false
                    }
                } else {
                    EditorBarButton(systemImage: "hand.raised", tooltip: L10n.t("Hand Tool", "手型拖拽"), isPrimary: isHandToolActive) {
                        isHandToolActive.toggle()
                    }

                    HairlineDivider(vertical: true).frame(height: 14).padding(.horizontal, 4)

                    EditorBarButton(
                        systemImage: "arrow.uturn.backward",
                        tooltip: L10n.t("Undo (⌘Z)", "上一步 / 撤销 (⌘Z)"),
                        isDisabled: !store.canUndoImage(document.id)
                    ) {
                        store.undoSelectedImage()
                    }
                    .keyboardShortcut("z", modifiers: .command)

                    EditorBarButton(
                        systemImage: "arrow.uturn.forward",
                        tooltip: L10n.t("Redo (⇧⌘Z)", "下一步 / 重做 (⇧⌘Z)"),
                        isDisabled: !store.canRedoImage(document.id)
                    ) {
                        store.redoSelectedImage()
                    }
                    .keyboardShortcut("z", modifiers: [.command, .shift])

                    HairlineDivider(vertical: true).frame(height: 14).padding(.horizontal, 4)

                    EditorBarButton(systemImage: "minus.magnifyingglass", tooltip: L10n.t("Zoom Out (⌘-)", "缩小 (⌘- / ⌘+滚轮)")) {
                        zoomOut()
                    }
                    .keyboardShortcut("-", modifiers: .command)

                    EditorBarButton("\(Int(store.imageZoom * 100))%", tooltip: L10n.t("Fit Window (⌘0)", "适应窗口 (⌘0)")) {
                        resetView()
                    }
                    .keyboardShortcut("0", modifiers: .command)

                    EditorBarButton(systemImage: "plus.magnifyingglass", tooltip: L10n.t("Zoom In (⌘+)", "放大 (⌘+ / ⌘+滚轮)")) {
                        zoomIn()
                    }
                    .keyboardShortcut("=", modifiers: .command)

                    HairlineDivider(vertical: true).frame(height: 14).padding(.horizontal, 4)

                    EditorBarButton(systemImage: "rotate.right", tooltip: L10n.t("Rotate 90°", "顺时针旋转 90°")) {
                        store.rotateSelectedImage(by: 90)
                    }

                    EditorBarButton(systemImage: "crop", tooltip: L10n.t("Crop Image", "裁剪图片")) {
                        resetView()
                        cropRectNormalized = CGRect(x: 0.1, y: 0.1, width: 0.8, height: 0.8)
                        isCropping = true
                    }

                    HairlineDivider(vertical: true).frame(height: 14).padding(.horizontal, 4)

                    EditorBarButton(L10n.t("To PDF", "转 PDF"), systemImage: "doc.richtext", tooltip: L10n.t("Convert to PDF", "此图转为 PDF"), isPrimary: true) {
                        store.convertImagesToPDFWithSavePanel(imageIDs: [document.id])
                    }

                    EditorBarButton(
                        "OCR",
                        systemImage: "text.viewfinder",
                        tooltip: L10n.t("Offline OCR (Vision)", "本地离线文字识别"),
                        isDisabled: store.isOCRWorking
                    ) {
                        Task {
                            let text = await store.runOCROnSelectedDocument()
                            store.chatMessages.append(
                                ChatMessage(role: .tool, content: text, toolName: "OCR")
                            )
                        }
                    }

                    EditorBarButton(systemImage: "printer", tooltip: L10n.t("Print (⌘P)", "打印 (⌘P)")) {
                        store.printCurrentDocument()
                    }

                    Menu {
                        Section(L10n.t("Edit", "编辑")) {
                            Button(L10n.t("Rotate Counterclockwise 90°", "逆时针旋转 90°")) {
                                store.rotateSelectedImage(by: -90)
                            }
                            Button(L10n.t("Flip Horizontal", "水平翻转")) {
                                store.flipSelectedImage(horizontal: true)
                            }
                            Button(L10n.t("Resize...", "调整尺寸...")) {
                                if let img = loadedImage {
                                    resizeWidthText = "\(Int(img.size.width))"
                                }
                                showResizePopover = true
                            }
                        }

                        Section(L10n.t("Actions", "快捷操作")) {
                            Button(L10n.t("Copy Image to Clipboard", "复制图片到剪贴板")) {
                                store.copySelectedImageToClipboard()
                            }
                            Button(L10n.t("Batch Images to PDF (\(store.imageDocuments.count))...", "批量图片转 PDF (\(store.imageDocuments.count) 张)...")) {
                                store.showImageToPDFSheet = true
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
                    .help("更多图片工具")
                }

                Spacer()

                if let img = loadedImage {
                    Button {
                        resizeWidthText = "\(Int(img.size.width))"
                        showResizePopover = true
                    } label: {
                        Text("\(Int(img.size.width)) × \(Int(img.size.height))")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(AppTheme.secondaryText)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(AppTheme.windowBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("点击调整图片尺寸")
                    .popover(isPresented: $showResizePopover) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("等比缩放宽度 (px)")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(AppTheme.secondaryText)
                            HStack(spacing: 6) {
                                TextField("1280", text: $resizeWidthText)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 12, design: .monospaced))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .frame(width: 100)
                                    .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                                            .stroke(AppTheme.border, lineWidth: 1)
                                    )
                                    .onSubmit { applyResize() }
                                EditorBarButton("应用", isPrimary: true) {
                                    applyResize()
                                }
                            }
                        }
                        .padding(12)
                        .background(AppTheme.windowBg)
                    }
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(AppTheme.paperBg)
            .zIndex(10)

            HairlineDivider()

            GeometryReader { geo in
                ZStack {
                    AppTheme.windowBg

                    if let img = loadedImage {
                        let baseScale = min(
                            (geo.size.width - 48) / max(img.size.width, 1),
                            (geo.size.height - 48) / max(img.size.height, 1),
                            1.0
                        )
                        let displayWidth = max(img.size.width * baseScale * (isCropping ? 1.0 : store.imageZoom), 24)
                        let displayHeight = max(img.size.height * baseScale * (isCropping ? 1.0 : store.imageZoom), 24)

                        ZStack {
                            Image(nsImage: img)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: displayWidth, height: displayHeight)
                                .shadow(color: .black.opacity(0.08), radius: 8, y: 2)

                            if isCropping {
                                cropOverlay(width: displayWidth, height: displayHeight)
                            }
                        }
                        .offset(isCropping ? .zero : panOffset)
                    } else {
                        Image(systemName: "photo.badge.exclamationmark")
                            .font(.title2)
                            .foregroundStyle(AppTheme.tertiaryText)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped()
                .contentShape(Rectangle())
                .onHover { hovering in
                    if hovering && isHandToolActive && !isCropping {
                        NSCursor.openHand.push()
                    } else {
                        NSCursor.pop()
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 1)
                        .onChanged { value in
                            guard isHandToolActive && !isCropping else { return }
                            if !isDragging {
                                isDragging = true
                                dragStartOffset = panOffset
                                NSCursor.closedHand.set()
                            }
                            panOffset = CGSize(
                                width: dragStartOffset.width + value.translation.width,
                                height: dragStartOffset.height + value.translation.height
                            )
                        }
                        .onEnded { _ in
                            guard isHandToolActive && !isCropping else { return }
                            isDragging = false
                            NSCursor.openHand.set()
                        }
                )
                .gesture(
                    MagnifyGesture()
                        .onChanged { value in
                            guard !isCropping else { return }
                            if pinchBaseZoom == nil {
                                pinchBaseZoom = store.imageZoom
                            }
                            let base = pinchBaseZoom ?? 1.0
                            store.imageZoom = min(max(base * value.magnification, 0.2), 6.0)
                        }
                        .onEnded { _ in
                            pinchBaseZoom = nil
                        }
                )
                .onTapGesture(count: 2) {
                    guard !isCropping else { return }
                    if abs(store.imageZoom - 1.0) < 0.05 && panOffset == .zero {
                        withAnimation(.easeOut(duration: 0.16)) {
                            store.imageZoom = 2.0
                        }
                    } else {
                        withAnimation(.easeOut(duration: 0.16)) {
                            resetView()
                        }
                    }
                }
            }
            .onChange(of: document.id) { _, _ in
                isCropping = false
                resetView()
            }
            .onAppear {
                installInputMonitor()
            }
            .onDisappear {
                removeInputMonitor()
            }
        }
    }

    private func cropOverlay(width: CGFloat, height: CGFloat) -> some View {
        let rx = cropRectNormalized.origin.x * width
        let ry = cropRectNormalized.origin.y * height
        let rw = cropRectNormalized.size.width * width
        let rh = cropRectNormalized.size.height * height

        return ZStack(alignment: .topLeading) {
            // Dimmed outside region
            Color.black.opacity(0.42)
                .mask {
                    Rectangle()
                        .overlay(alignment: .topLeading) {
                            Rectangle()
                                .frame(width: rw, height: rh)
                                .offset(x: rx, y: ry)
                                .blendMode(.destinationOut)
                        }
                        .compositingGroup()
                }

            // Crisp crop border
            Rectangle()
                .stroke(Color.white, lineWidth: 1.5)
                .frame(width: rw, height: rh)
                .offset(x: rx, y: ry)
        }
        .frame(width: width, height: height)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 2)
                .onChanged { val in
                    let start = cropDragStart ?? val.startLocation
                    cropDragStart = start
                    let x1 = min(max(0, start.x), width)
                    let y1 = min(max(0, start.y), height)
                    let x2 = min(max(0, val.location.x), width)
                    let y2 = min(max(0, val.location.y), height)
                    let minX = min(x1, x2)
                    let minY = min(y1, y2)
                    let rectW = max(12, abs(x2 - x1))
                    let rectH = max(12, abs(y2 - y1))
                    cropRectNormalized = CGRect(
                        x: minX / width,
                        y: minY / height,
                        width: min(rectW / width, 1.0 - minX / width),
                        height: min(rectH / height, 1.0 - minY / height)
                    )
                }
                .onEnded { _ in
                    cropDragStart = nil
                }
        )
    }

    private func installInputMonitor() {
        guard eventMonitor == nil else { return }
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .keyDown]) { event in
            if event.type == .scrollWheel && event.modifierFlags.contains(.command) && !isCropping {
                let delta = event.scrollingDeltaY
                if delta != 0 {
                    let factor: CGFloat = delta > 0 ? 1.06 : (1.0 / 1.06)
                    store.imageZoom = min(max(store.imageZoom * factor, 0.2), 6.0)
                    return nil
                }
            } else if event.type == .keyDown {
                let firstResponder = NSApp.keyWindow?.firstResponder
                let isTyping = (firstResponder is NSTextView) || (firstResponder is NSTextField)
                if !isTyping && !isCropping {
                    if event.keyCode == 123 {
                        store.selectNextDocument(offset: -1)
                        return nil
                    } else if event.keyCode == 124 {
                        store.selectNextDocument(offset: 1)
                        return nil
                    }
                }
            }
            return event
        }
    }

    private func removeInputMonitor() {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }

    private func zoomIn() {
        store.imageZoom = min(6.0, store.imageZoom + 0.25)
    }

    private func zoomOut() {
        store.imageZoom = max(0.2, store.imageZoom - 0.25)
    }

    private func resetView() {
        store.imageZoom = 1.0
        panOffset = .zero
        dragStartOffset = .zero
    }

    private func applyResize() {
        guard let width = Double(resizeWidthText.trimmingCharacters(in: .whitespacesAndNewlines)),
              width >= 32 else { return }
        showResizePopover = false
        store.resizeSelectedImage(targetWidth: CGFloat(width))
    }
}
