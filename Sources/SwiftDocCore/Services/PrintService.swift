import Foundation
import AppKit
import PDFKit

@MainActor
final class PrintableImageView: NSView {
    private let image: NSImage

    init(image: NSImage, pageSize: CGSize) {
        self.image = image
        super.init(frame: NSRect(origin: .zero, size: pageSize))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.setFill()
        dirtyRect.fill()

        let imgSize = image.size
        guard imgSize.width > 0, imgSize.height > 0 else { return }

        let scale = min(bounds.width / imgSize.width, bounds.height / imgSize.height)
        let drawSize = CGSize(width: imgSize.width * scale, height: imgSize.height * scale)
        let drawRect = NSRect(
            x: bounds.midX - drawSize.width / 2,
            y: bounds.midY - drawSize.height / 2,
            width: drawSize.width,
            height: drawSize.height
        )
        image.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
    }
}

@MainActor
public enum PrintService {
    public static func printImage(url: URL, rotationDegrees: Int = 0, showsPrintPanel: Bool = true) {
        guard let rawImage = NSImage(contentsOf: url) else { return }
        let image = PDFAndImageService.rotatedImage(rawImage, degrees: rotationDegrees)
        printNSImage(image, showsPrintPanel: showsPrintPanel)
    }

    public static func printNSImage(_ image: NSImage, showsPrintPanel: Bool = true) {
        let printInfo = NSPrintInfo.shared.copy() as? NSPrintInfo ?? NSPrintInfo()
        printInfo.horizontalPagination = .fit
        printInfo.verticalPagination = .fit
        printInfo.isHorizontallyCentered = true
        printInfo.isVerticallyCentered = true

        if image.size.width > image.size.height {
            printInfo.orientation = .landscape
        } else {
            printInfo.orientation = .portrait
        }

        let printableWidth = max(100, printInfo.paperSize.width - printInfo.leftMargin - printInfo.rightMargin)
        let printableHeight = max(100, printInfo.paperSize.height - printInfo.topMargin - printInfo.bottomMargin)
        let view = PrintableImageView(
            image: image,
            pageSize: CGSize(width: printableWidth, height: printableHeight)
        )

        let op = NSPrintOperation(view: view, printInfo: printInfo)
        op.showsPrintPanel = showsPrintPanel
        op.showsProgressPanel = showsPrintPanel
        op.run()
    }

    public static func printPDF(url: URL, showsPrintPanel: Bool = true) {
        guard let pdfDoc = PDFDocument(url: url) else { return }
        printPDFDocument(pdfDoc, showsPrintPanel: showsPrintPanel)
    }

    public static func printPDFDocument(_ pdfDoc: PDFDocument, showsPrintPanel: Bool = true) {
        let printInfo = NSPrintInfo.shared.copy() as? NSPrintInfo ?? NSPrintInfo()
        printInfo.horizontalPagination = .fit
        printInfo.verticalPagination = .fit
        printInfo.isHorizontallyCentered = true
        printInfo.isVerticallyCentered = true

        guard let op = pdfDoc.printOperation(for: printInfo, scalingMode: .pageScaleToFit, autoRotate: true) else {
            return
        }
        op.showsPrintPanel = showsPrintPanel
        op.showsProgressPanel = showsPrintPanel
        op.run()
    }

    public static func printAttributedString(_ attributedString: NSAttributedString, showsPrintPanel: Bool = true) {
        let printInfo = NSPrintInfo.shared.copy() as? NSPrintInfo ?? NSPrintInfo()
        printInfo.horizontalPagination = .fit
        printInfo.verticalPagination = .automatic

        let width = max(200, printInfo.paperSize.width - printInfo.leftMargin - printInfo.rightMargin)
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: 800))
        textView.textStorage?.setAttributedString(attributedString)
        textView.isVerticallyResizable = true
        textView.sizeToFit()

        let op = NSPrintOperation(view: textView, printInfo: printInfo)
        op.showsPrintPanel = showsPrintPanel
        op.showsProgressPanel = showsPrintPanel
        op.run()
    }
}
