import SwiftUI
import AppKit
import ImageIO
import PDFKit
import SwiftDocCore

/// Fast downsampled thumbnail cache using ImageIO/PDFKit so SwiftUI lists never block the main thread.
@MainActor
final class ThumbnailCache {
    static let shared = ThumbnailCache()
    private let cache = NSCache<NSString, NSImage>()

    private init() {
        cache.countLimit = 120
    }

    func pdfCoverThumbnail(for url: URL, maxPixelSize: Int = 120) -> NSImage? {
        let key = "pdf|\(url.path)|\(maxPixelSize)" as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        guard let pdfDoc = PDFDocument(url: url), let page = pdfDoc.page(at: 0) else { return nil }
        let bounds = page.bounds(for: .mediaBox)
        let maxSide = max(bounds.width, bounds.height, 1)
        let scale = CGFloat(maxPixelSize) / maxSide
        let targetSize = CGSize(width: max(1, bounds.width * scale), height: max(1, bounds.height * scale))
        let img = page.thumbnail(of: targetSize, for: .mediaBox)
        cache.setObject(img, forKey: key)
        return img
    }

    func thumbnail(for url: URL, rotationDegrees: Int = 0, maxPixelSize: Int = 120) -> NSImage? {
        let key = "\(url.path)|\(rotationDegrees)|\(maxPixelSize)" as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgThumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        var img = NSImage(cgImage: cgThumb, size: NSSize(width: cgThumb.width, height: cgThumb.height))
        if rotationDegrees != 0 {
            img = PDFAndImageService.rotatedImage(img, degrees: rotationDegrees)
        }
        cache.setObject(img, forKey: key)
        return img
    }
}

enum AppTheme {
    // Warm off-white / paper palette
    static let windowBg = Color(red: 0.965, green: 0.957, blue: 0.937)       // #F6F4EF
    static let sidebarBg = Color(red: 0.945, green: 0.937, blue: 0.914)      // #F1EFE9
    static let paperBg = Color(red: 0.996, green: 0.992, blue: 0.980)        // #FEFDF9
    static let surfaceHover = Color(red: 0.910, green: 0.898, blue: 0.870)   // #E8E5DE
    static let activeSelection = Color(red: 0.885, green: 0.870, blue: 0.835)// #E2DED5
    static let border = Color(red: 0.875, green: 0.860, blue: 0.825)         // #DFDBD2

    static let primaryText = Color(red: 0.17, green: 0.16, blue: 0.14)       // #2B2924
    static let secondaryText = Color(red: 0.45, green: 0.43, blue: 0.39)     // #736E63
    static let tertiaryText = Color(red: 0.62, green: 0.60, blue: 0.55)      // #9E998C
    static let accent = Color(red: 0.24, green: 0.23, blue: 0.20)            // Restrained warm charcoal

    static let nsWindowBg = NSColor(red: 0.965, green: 0.957, blue: 0.937, alpha: 1.0)
    static let nsSidebarBg = NSColor(red: 0.945, green: 0.937, blue: 0.914, alpha: 1.0)
    static let nsPaperBg = NSColor(red: 0.996, green: 0.992, blue: 0.980, alpha: 1.0)
    static let nsPrimaryText = NSColor(red: 0.17, green: 0.16, blue: 0.14, alpha: 1.0)

    static func iconName(for kind: DocumentKind) -> String {
        switch kind {
        case .docx: return "doc.text"
        case .pdf: return "doc.richtext"
        case .image: return "photo"
        }
    }

    static func shortTag(for kind: DocumentKind) -> String {
        switch kind {
        case .docx: return "DOCX"
        case .pdf: return "PDF"
        case .image: return "IMG"
        }
    }

    static func formattedFileSize(url: URL) -> String {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? Int64 else {
            return ""
        }
        return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }
}

/// Reusable floating NSPanel tooltip positioned in screen coordinates so it is NEVER clipped by window or split-pane edges.
@MainActor
final class FloatingTooltipManager {
    static let shared = FloatingTooltipManager()

    private var panel: NSPanel?
    private var label: NSTextField?

    private init() {}

    func show(_ text: String) {
        let panel = ensurePanel()
        guard let label else { return }

        label.stringValue = text
        label.sizeToFit()

        let padH: CGFloat = 8
        let padV: CGFloat = 4
        let width = ceil(label.frame.width) + padH * 2
        let height = ceil(label.frame.height) + padV * 2
        label.frame = NSRect(x: padH, y: padV, width: ceil(label.frame.width), height: ceil(label.frame.height))

        let mouse = NSEvent.mouseLocation
        var originX = mouse.x - width / 2
        var originY = mouse.y - height - 18

        // Clamp inside the active screen's visible frame (and active window horizontally if possible)
        if let screenFrame = (NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main)?.visibleFrame {
            originX = min(max(screenFrame.minX + 8, originX), screenFrame.maxX - width - 8)
            if originY < screenFrame.minY + 8 {
                originY = mouse.y + 18
            }
        }
        if let winFrame = NSApp.keyWindow?.frame {
            originX = min(max(winFrame.minX + 8, originX), winFrame.maxX - width - 8)
        }

        panel.setFrame(NSRect(x: originX, y: originY, width: width, height: height), display: true)
        panel.orderFront(nil)
    }

    func hide() {
        panel?.orderOut(nil)
    }

    private func ensurePanel() -> NSPanel {
        if let panel { return panel }

        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 24),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .statusBar
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .transient]

        let bg = NSView(frame: p.contentRect(forFrameRect: p.frame))
        bg.wantsLayer = true
        bg.layer?.backgroundColor = NSColor(red: 0.24, green: 0.23, blue: 0.20, alpha: 0.96).cgColor
        bg.layer?.cornerRadius = 4
        bg.autoresizingMask = [.width, .height]

        let tf = NSTextField(labelWithString: "")
        tf.font = .systemFont(ofSize: 11, weight: .regular)
        tf.textColor = AppTheme.nsPaperBg
        tf.lineBreakMode = .byClipping

        bg.addSubview(tf)
        p.contentView = bg

        self.panel = p
        self.label = tf
        return p
    }
}

/// Clean macOS editor toolbar button (no capsules, subtle square hover, unclipped floating tooltip)
struct EditorBarButton: View {
    let title: String?
    let systemImage: String?
    var tooltip: String? = nil
    var isPrimary: Bool = false
    var isDisabled: Bool = false
    let action: () -> Void

    @State private var isHovering = false
    @State private var hoverTask: Task<Void, Never>?

    init(
        _ title: String? = nil,
        systemImage: String? = nil,
        tooltip: String? = nil,
        isPrimary: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.tooltip = tooltip
        self.isPrimary = isPrimary
        self.isDisabled = isDisabled
        self.action = action
    }

    var body: some View {
        Button {
            hoverTask?.cancel()
            FloatingTooltipManager.shared.hide()
            action()
        } label: {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 11.5, weight: .regular))
                }
                if let title {
                    Text(title)
                        .font(.system(size: 11.5, weight: isPrimary ? .medium : .regular))
                }
            }
            .foregroundStyle(isPrimary ? AppTheme.paperBg : AppTheme.primaryText)
            .padding(.horizontal, title == nil ? 6 : 8)
            .padding(.vertical, 4)
            .background {
                if isPrimary {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(AppTheme.accent)
                } else if isHovering && !isDisabled {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(AppTheme.surfaceHover)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.4 : 1.0)
        .onHover { hovering in
            isHovering = hovering
            hoverTask?.cancel()
            if hovering, let tooltip {
                hoverTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    guard !Task.isCancelled else { return }
                    FloatingTooltipManager.shared.show(tooltip)
                }
            } else {
                FloatingTooltipManager.shared.hide()
            }
        }
        .onDisappear {
            hoverTask?.cancel()
            FloatingTooltipManager.shared.hide()
        }
    }
}

struct HairlineDivider: View {
    var vertical: Bool = false

    var body: some View {
        if vertical {
            Rectangle()
                .fill(AppTheme.border)
                .frame(width: 1)
        } else {
            Rectangle()
                .fill(AppTheme.border)
                .frame(height: 1)
        }
    }
}

/// Native macOS Share button anchored accurately to its own NSView so NSSharingServicePicker pops right underneath it.
struct NativeShareButton: View {
    let itemsProvider: () -> [Any]

    @State private var isHovering = false
    @State private var hoverTask: Task<Void, Never>?

    var body: some View {
        ShareNSButtonRepresentable(itemsProvider: itemsProvider) {
            hoverTask?.cancel()
            FloatingTooltipManager.shared.hide()
        }
        .frame(width: 26, height: 24)
        .background {
            if isHovering {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(AppTheme.surfaceHover)
            }
        }
        .onHover { hovering in
            isHovering = hovering
            hoverTask?.cancel()
            if hovering {
                hoverTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    guard !Task.isCancelled else { return }
                    FloatingTooltipManager.shared.show(L10n.t("Share (AirDrop / Mail / Messages)", "分享（隔空投送 / 微信 / 邮件等）"))
                }
            } else {
                FloatingTooltipManager.shared.hide()
            }
        }
        .onDisappear {
            hoverTask?.cancel()
            FloatingTooltipManager.shared.hide()
        }
    }
}

private struct ShareNSButtonRepresentable: NSViewRepresentable {
    let itemsProvider: () -> [Any]
    let onWillShow: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(itemsProvider: itemsProvider, onWillShow: onWillShow)
    }

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton()
        button.bezelStyle = .regularSquare
        button.isBordered = false
        button.image = NSImage(systemSymbolName: "square.and.arrow.up", accessibilityDescription: L10n.t("Share", "分享"))
        button.contentTintColor = AppTheme.nsPrimaryText
        button.target = context.coordinator
        button.action = #selector(Coordinator.showPicker(_:))
        return button
    }

    func updateNSView(_ nsView: NSButton, context: Context) {
        context.coordinator.itemsProvider = itemsProvider
        context.coordinator.onWillShow = onWillShow
    }

    final class Coordinator: NSObject {
        var itemsProvider: () -> [Any]
        var onWillShow: () -> Void

        init(itemsProvider: @escaping () -> [Any], onWillShow: @escaping () -> Void) {
            self.itemsProvider = itemsProvider
            self.onWillShow = onWillShow
        }

        @MainActor
        @objc func showPicker(_ sender: NSButton) {
            onWillShow()
            let items = itemsProvider()
            guard !items.isEmpty else { return }
            let picker = NSSharingServicePicker(items: items)
            picker.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
        }
    }
}
