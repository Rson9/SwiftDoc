import Foundation
import AppKit
import PDFKit
import CoreGraphics

public enum ConversionError: LocalizedError {
    case noImagesProvided
    case failedToLoadImage(URL)
    case failedToCreatePDFContext
    case failedToReadDocx(URL)
    case failedToSaveDocx(URL)

    public var errorDescription: String? {
        switch self {
        case .noImagesProvided:
            return "No images provided."
        case .failedToLoadImage(let url):
            return "Failed to load image: \(url.lastPathComponent)"
        case .failedToCreatePDFContext:
            return "Failed to create PDF output."
        case .failedToReadDocx(let url):
            return "Failed to read document: \(url.lastPathComponent)"
        case .failedToSaveDocx(let url):
            return "Failed to save document: \(url.lastPathComponent)"
        }
    }
}

public struct PDFAndImageService {
    /// Converts one or more images into a single PDF file at `outputURL`.
    public static func convertImagesToPDF(
        imageURLs: [URL],
        rotations: [URL: Int] = [:],
        options: ImageToPDFOptions,
        outputURL: URL
    ) throws {
        guard !imageURLs.isEmpty else {
            throw ConversionError.noImagesProvided
        }

        let pdfData = NSMutableData()
        guard let consumer = CGDataConsumer(data: pdfData as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: nil, nil) else {
            throw ConversionError.failedToCreatePDFContext
        }

        for url in imageURLs {
            guard let nsImage = NSImage(contentsOf: url) else {
                throw ConversionError.failedToLoadImage(url)
            }
            let rotation = rotations[url] ?? 0
            let orientedImage = rotatedImage(nsImage, degrees: rotation)
            guard let cgImage = makeCGImage(from: orientedImage, jpegQuality: options.jpegQuality) else {
                throw ConversionError.failedToLoadImage(url)
            }

            let imgWidth = CGFloat(cgImage.width)
            let imgHeight = CGFloat(cgImage.height)

            let pageSize: CGSize
            let drawRect: CGRect

            if let baseSize = options.preset.pointSize {
                let isImageLandscape = imgWidth > imgHeight
                switch options.orientation {
                case .auto:
                    pageSize = isImageLandscape
                        ? CGSize(width: max(baseSize.width, baseSize.height), height: min(baseSize.width, baseSize.height))
                        : CGSize(width: min(baseSize.width, baseSize.height), height: max(baseSize.width, baseSize.height))
                case .portrait:
                    pageSize = CGSize(width: min(baseSize.width, baseSize.height), height: max(baseSize.width, baseSize.height))
                case .landscape:
                    pageSize = CGSize(width: max(baseSize.width, baseSize.height), height: min(baseSize.width, baseSize.height))
                }

                let margin = max(0, min(options.marginPoints, min(pageSize.width, pageSize.height) / 3))
                let contentRect = CGRect(
                    x: margin,
                    y: margin,
                    width: pageSize.width - margin * 2,
                    height: pageSize.height - margin * 2
                )
                let scale = min(contentRect.width / imgWidth, contentRect.height / imgHeight)
                let scaledW = imgWidth * scale
                let scaledH = imgHeight * scale
                drawRect = CGRect(
                    x: contentRect.midX - scaledW / 2,
                    y: contentRect.midY - scaledH / 2,
                    width: scaledW,
                    height: scaledH
                )
            } else {
                // Fit to image dimensions (72pt per pixel scaled sensibly if huge)
                let maxDim: CGFloat = 1600
                let scale = max(imgWidth, imgHeight) > maxDim ? (maxDim / max(imgWidth, imgHeight)) : 1.0
                pageSize = CGSize(width: imgWidth * scale, height: imgHeight * scale)
                drawRect = CGRect(origin: .zero, size: pageSize)
            }

            var mediaBox = CGRect(origin: .zero, size: pageSize)
            context.beginPage(mediaBox: &mediaBox)
            context.setFillColor(NSColor.white.cgColor)
            context.fill(mediaBox)
            context.interpolationQuality = .high
            context.draw(cgImage, in: drawRect)
            context.endPage()
        }

        context.closePDF()
        try pdfData.write(to: outputURL, options: .atomic)
    }

    public static func rotatedImage(_ image: NSImage, degrees: Int) -> NSImage {
        let normalized = ((degrees % 360) + 360) % 360
        guard normalized != 0 else { return image }

        let size = image.size
        let newSize = (normalized == 90 || normalized == 270)
            ? CGSize(width: size.height, height: size.width)
            : size

        let result = NSImage(size: newSize)
        result.lockFocus()
        let transform = NSAffineTransform()
        transform.translateX(by: newSize.width / 2, yBy: newSize.height / 2)
        transform.rotate(byDegrees: CGFloat(-normalized))
        transform.translateX(by: -size.width / 2, yBy: -size.height / 2)
        transform.concat()
        image.draw(at: .zero, from: CGRect(origin: .zero, size: size), operation: .copy, fraction: 1.0)
        result.unlockFocus()
        return result
    }

    public static func flippedImage(_ image: NSImage, horizontal: Bool) -> NSImage {
        let size = image.size
        let result = NSImage(size: size)
        result.lockFocus()
        let transform = NSAffineTransform()
        if horizontal {
            transform.translateX(by: size.width, yBy: 0)
            transform.scaleX(by: -1, yBy: 1)
        } else {
            transform.translateX(by: 0, yBy: size.height)
            transform.scaleX(by: 1, yBy: -1)
        }
        transform.concat()
        image.draw(at: .zero, from: CGRect(origin: .zero, size: size), operation: .copy, fraction: 1.0)
        result.unlockFocus()
        return result
    }

    /// Crops an NSImage using normalized coordinates (0...1, origin at top-left as in SwiftUI).
    public static func croppedImage(_ image: NSImage, normalizedTopLeftRect rect: CGRect) -> NSImage? {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        let w = CGFloat(cgImage.width)
        let h = CGFloat(cgImage.height)
        let clampedX = min(max(0, rect.origin.x), 0.99)
        let clampedY = min(max(0, rect.origin.y), 0.99)
        let clampedW = min(max(0.01, rect.size.width), 1.0 - clampedX)
        let clampedH = min(max(0.01, rect.size.height), 1.0 - clampedY)

        let pixelRect = CGRect(
            x: (clampedX * w).rounded(),
            y: (clampedY * h).rounded(),
            width: max(1, (clampedW * w).rounded()),
            height: max(1, (clampedH * h).rounded())
        )
        guard let cropped = cgImage.cropping(to: pixelRect) else { return nil }
        return NSImage(cgImage: cropped, size: NSSize(width: cropped.width, height: cropped.height))
    }

    public static func resizedImage(_ image: NSImage, targetWidth: CGFloat) -> NSImage {
        let size = image.size
        guard size.width > 0, size.height > 0, targetWidth > 16 else { return image }
        let ratio = targetWidth / size.width
        let newSize = NSSize(width: targetWidth.rounded(), height: max(1, (size.height * ratio).rounded()))
        let result = NSImage(size: newSize)
        result.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: CGRect(origin: .zero, size: newSize), from: CGRect(origin: .zero, size: size), operation: .copy, fraction: 1.0)
        result.unlockFocus()
        return result
    }

    /// Renders a diagonal repeating text watermark onto every page of a PDFDocument and returns a new PDFDocument.
    public static func applyTextWatermark(
        to source: PDFDocument,
        text: String,
        opacity: CGFloat = 0.18
    ) throws -> PDFDocument {
        let pdfData = NSMutableData()
        guard let consumer = CGDataConsumer(data: pdfData as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: nil, nil) else {
            throw ConversionError.failedToCreatePDFContext
        }

        let font = NSFont.systemFont(ofSize: 28, weight: .semibold)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor(white: 0.25, alpha: opacity)
        ]
        let attrStr = NSAttributedString(string: text, attributes: attrs)
        let textSize = attrStr.size()

        for i in 0..<source.pageCount {
            guard let page = source.page(at: i) else { continue }
            var mediaBox = page.bounds(for: .mediaBox)
            ctx.beginPage(mediaBox: &mediaBox)

            // Draw original page content
            page.draw(with: .mediaBox, to: ctx)

            // Draw diagonal tiled watermark via NSGraphicsContext
            ctx.saveGState()
            let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = nsCtx

            let stepX = max(textSize.width + 90, 220)
            let stepY = max(textSize.height + 110, 150)
            let diag = hypot(mediaBox.width, mediaBox.height)

            ctx.translateBy(x: mediaBox.midX, y: mediaBox.midY)
            ctx.rotate(by: .pi / 6) // 30 degrees

            var y = -diag / 2
            while y < diag / 2 {
                var x = -diag / 2
                while x < diag / 2 {
                    attrStr.draw(at: NSPoint(x: x, y: y))
                    x += stepX
                }
                y += stepY
            }

            NSGraphicsContext.restoreGraphicsState()
            ctx.restoreGState()
            ctx.endPage()
        }

        ctx.closePDF()
        guard let result = PDFDocument(data: pdfData as Data) else {
            throw ConversionError.failedToCreatePDFContext
        }
        return result
    }

    public static func saveEncryptedPDF(_ document: PDFDocument, to outputURL: URL, password: String) throws {
        let options: [PDFDocumentWriteOption: Any] = [
            .userPasswordOption: password,
            .ownerPasswordOption: password
        ]
        guard document.write(to: outputURL, withOptions: options) else {
            throw ConversionError.failedToCreatePDFContext
        }
    }

    /// Re-renders PDF pages as JPEG-compressed raster pages at the chosen DPI scale to shrink large PDFs.
    /// Returns `(originalBytes, outputBytes)`.
    public static func compressPDF(
        sourceURL: URL,
        outputURL: URL,
        scale: CGFloat = 1.5,
        jpegQuality: CGFloat = 0.6
    ) throws -> (Int64, Int64) {
        guard let source = PDFDocument(url: sourceURL), source.pageCount > 0 else {
            throw ConversionError.failedToCreatePDFContext
        }
        let originalSize = (try? FileManager.default.attributesOfItem(atPath: sourceURL.path)[.size] as? Int64) ?? 0

        let pdfData = NSMutableData()
        guard let consumer = CGDataConsumer(data: pdfData as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: nil, nil) else {
            throw ConversionError.failedToCreatePDFContext
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        for i in 0..<source.pageCount {
            guard let page = source.page(at: i) else { continue }
            var mediaBox = page.bounds(for: .mediaBox)
            let pxW = max(1, Int((mediaBox.width * scale).rounded()))
            let pxH = max(1, Int((mediaBox.height * scale).rounded()))

            guard let bmpCtx = CGContext(
                data: nil,
                width: pxW,
                height: pxH,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { continue }

            bmpCtx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            bmpCtx.fill(CGRect(x: 0, y: 0, width: pxW, height: pxH))
            bmpCtx.scaleBy(x: scale, y: scale)
            bmpCtx.translateBy(x: -mediaBox.origin.x, y: -mediaBox.origin.y)
            page.draw(with: .mediaBox, to: bmpCtx)

            guard let renderedCG = bmpCtx.makeImage() else { continue }
            let rep = NSBitmapImageRep(cgImage: renderedCG)
            guard let jpegData = rep.representation(using: .jpeg, properties: [.compressionFactor: jpegQuality]),
                  let jpegProvider = CGDataProvider(data: jpegData as CFData),
                  let compressedCG = CGImage(
                    jpegDataProviderSource: jpegProvider,
                    decode: nil,
                    shouldInterpolate: true,
                    intent: .defaultIntent
                  ) else { continue }

            ctx.beginPage(mediaBox: &mediaBox)
            ctx.draw(compressedCG, in: mediaBox)
            ctx.endPage()
        }

        ctx.closePDF()
        try pdfData.write(to: outputURL, options: .atomic)
        let newSize = Int64(pdfData.length)
        return (originalSize, newSize)
    }

    /// Compresses an image to JPEG (with optional max-width downscaling). Returns `(originalBytes, outputBytes)`.
    public static func compressImage(
        sourceURL: URL,
        outputURL: URL,
        maxWidth: CGFloat? = nil,
        jpegQuality: CGFloat = 0.7
    ) throws -> (Int64, Int64) {
        guard var img = NSImage(contentsOf: sourceURL) else {
            throw ConversionError.failedToLoadImage(sourceURL)
        }
        let originalSize = (try? FileManager.default.attributesOfItem(atPath: sourceURL.path)[.size] as? Int64) ?? 0
        if let maxW = maxWidth, img.size.width > maxW {
            img = resizedImage(img, targetWidth: maxW)
        }
        try saveNSImage(img, to: outputURL, format: .jpeg, jpegQuality: jpegQuality)
        let newSize = (try? FileManager.default.attributesOfItem(atPath: outputURL.path)[.size] as? Int64) ?? 0
        return (originalSize, newSize)
    }

    /// Saves an in-memory NSImage atomically as PNG or JPEG.
    public static func saveNSImage(
        _ image: NSImage,
        to outputURL: URL,
        format: NSBitmapImageRep.FileType? = nil,
        jpegQuality: CGFloat = 0.92
    ) throws {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else {
            throw ConversionError.failedToLoadImage(outputURL)
        }
        let targetType: NSBitmapImageRep.FileType
        if let format {
            targetType = format
        } else {
            let ext = outputURL.pathExtension.lowercased()
            switch ext {
            case "jpg", "jpeg": targetType = .jpeg
            case "tiff", "tif": targetType = .tiff
            case "bmp": targetType = .bmp
            default: targetType = .png
            }
        }
        let props: [NSBitmapImageRep.PropertyKey: Any] = (targetType == .jpeg)
            ? [.compressionFactor: jpegQuality]
            : [:]
        guard let data = rep.representation(using: targetType, properties: props) else {
            throw ConversionError.failedToLoadImage(outputURL)
        }
        try data.write(to: outputURL, options: .atomic)
    }

    /// Exports each page of a PDFDocument to high-res PNG files inside `outputDirectory`.
    public static func exportPDFPagesToPNG(
        pdfDocument: PDFDocument,
        baseName: String,
        outputDirectory: URL,
        scale: CGFloat = 2.0
    ) throws -> [URL] {
        var exported: [URL] = []
        for idx in 0..<pdfDocument.pageCount {
            guard let page = pdfDocument.page(at: idx) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            let targetSize = CGSize(width: bounds.width * scale, height: bounds.height * scale)
            let rendered = page.thumbnail(of: targetSize, for: .mediaBox)
            let fileURL = outputDirectory.appendingPathComponent("\(baseName)_p\(idx + 1).png")
            try saveNSImage(rendered, to: fileURL, format: .png)
            exported.append(fileURL)
        }
        return exported
    }

    public static func makeCGImage(from image: NSImage, jpegQuality: CGFloat) -> CGImage? {
        guard let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData) else {
            return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        }
        if let jpegData = bitmap.representation(using: .jpeg, properties: [.compressionFactor: jpegQuality]),
           jpegQuality < 0.99,
           let compressed = NSBitmapImageRep(data: jpegData)?.cgImage {
            return compressed
        }
        return bitmap.cgImage
    }

    /// Saves an image (with optional rotation baked in) atomically as PNG or JPEG.
    public static func saveImage(
        from sourceURL: URL,
        rotationDegrees: Int,
        to outputURL: URL,
        format: NSBitmapImageRep.FileType? = nil,
        jpegQuality: CGFloat = 0.92
    ) throws {
        guard let raw = NSImage(contentsOf: sourceURL) else {
            throw ConversionError.failedToLoadImage(sourceURL)
        }
        let oriented = rotatedImage(raw, degrees: rotationDegrees)
        guard let tiff = oriented.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else {
            throw ConversionError.failedToLoadImage(sourceURL)
        }

        let targetType: NSBitmapImageRep.FileType
        if let format {
            targetType = format
        } else {
            let ext = outputURL.pathExtension.lowercased()
            switch ext {
            case "jpg", "jpeg": targetType = .jpeg
            case "tiff", "tif": targetType = .tiff
            case "bmp": targetType = .bmp
            default: targetType = .png
            }
        }

        let props: [NSBitmapImageRep.PropertyKey: Any] = (targetType == .jpeg)
            ? [.compressionFactor: jpegQuality]
            : [:]
        guard let data = rep.representation(using: targetType, properties: props) else {
            throw ConversionError.failedToLoadImage(sourceURL)
        }
        try data.write(to: outputURL, options: .atomic)
    }

    public static func savePDFDocument(_ document: PDFDocument, to outputURL: URL) throws {
        guard let data = document.dataRepresentation() else {
            throw ConversionError.failedToCreatePDFContext
        }
        try data.write(to: outputURL, options: .atomic)
    }

    /// Encodes an image as resized JPEG base64 for Vision LLM input.
    public static func imageToBase64JPEG(url: URL, maxDimension: CGFloat = 1536) -> String? {
        guard let image = NSImage(contentsOf: url) else { return nil }
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }

        let scale = min(1.0, maxDimension / max(size.width, size.height))
        let targetSize = CGSize(width: max(1, size.width * scale), height: max(1, size.height * scale))

        let resized = NSImage(size: targetSize)
        resized.lockFocus()
        image.draw(
            in: CGRect(origin: .zero, size: targetSize),
            from: CGRect(origin: .zero, size: size),
            operation: .copy,
            fraction: 1.0
        )
        resized.unlockFocus()

        guard let tiff = resized.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let jpeg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.8]) else {
            return nil
        }
        return jpeg.base64EncodedString()
    }

    // MARK: - DOCX Helpers

    public static func loadAttributedString(from url: URL) throws -> NSAttributedString {
        let ext = url.pathExtension.lowercased()
        let docType: NSAttributedString.DocumentType
        switch ext {
        case "docx":
            docType = .officeOpenXML
        case "doc":
            docType = .docFormat
        case "rtf":
            docType = .rtf
        default:
            docType = .plain
        }

        do {
            return try NSAttributedString(
                url: url,
                options: [.documentType: docType],
                documentAttributes: nil
            )
        } catch {
            // Fallback to auto-detect
            do {
                return try NSAttributedString(url: url, options: [:], documentAttributes: nil)
            } catch {
                throw ConversionError.failedToReadDocx(url)
            }
        }
    }

    public static func saveAttributedString(_ attributedString: NSAttributedString, to url: URL) throws {
        let range = NSRange(location: 0, length: attributedString.length)
        let ext = url.pathExtension.lowercased()
        let docType: NSAttributedString.DocumentType = (ext == "rtf") ? .rtf : .officeOpenXML
        let data = try attributedString.data(
            from: range,
            documentAttributes: [.documentType: docType]
        )
        try data.write(to: url, options: .atomic)
    }

    @MainActor
    public static func exportAttributedStringToPDF(_ attributedString: NSAttributedString, to outputURL: URL) throws {
        let printInfo = NSPrintInfo()
        printInfo.paperSize = CGSize(width: 595.2, height: 841.8) // A4
        printInfo.topMargin = 48
        printInfo.bottomMargin = 48
        printInfo.leftMargin = 48
        printInfo.rightMargin = 48
        printInfo.horizontalPagination = .fit
        printInfo.verticalPagination = .automatic
        printInfo.jobDisposition = .save
        printInfo.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = outputURL

        let contentWidth = printInfo.paperSize.width - printInfo.leftMargin - printInfo.rightMargin
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: contentWidth, height: 1000))
        textView.textStorage?.setAttributedString(attributedString)
        textView.isVerticallyResizable = true
        textView.sizeToFit()

        let printOp = NSPrintOperation(view: textView, printInfo: printInfo)
        printOp.showsPrintPanel = false
        printOp.showsProgressPanel = false
        printOp.run()
    }

    // MARK: - PDF Page Operations

    /// Parses 1-indexed page ranges like "1-3, 5, 7-8" into sorted 0-indexed page indices.
    public static func parsePageIndices(_ spec: String, pageCount: Int) -> [Int] {
        guard pageCount > 0 else { return [] }
        var result: [Int] = []
        var seen: Set<Int> = []

        let tokens = spec
            .replacingOccurrences(of: "，", with: ",")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }

        for token in tokens where !token.isEmpty {
            if token.contains("-") {
                let parts = token.split(separator: "-").map { Int($0.trimmingCharacters(in: .whitespaces)) }
                if parts.count == 2, let start = parts[0], let end = parts[1], start <= end {
                    for p in start...end {
                        let idx = p - 1
                        if idx >= 0 && idx < pageCount && !seen.contains(idx) {
                            seen.insert(idx)
                            result.append(idx)
                        }
                    }
                }
            } else if let p = Int(token) {
                let idx = p - 1
                if idx >= 0 && idx < pageCount && !seen.contains(idx) {
                    seen.insert(idx)
                    result.append(idx)
                }
            }
        }
        return result
    }

    public static func mergePDFs(urls: [URL], outputURL: URL) throws {
        let merged = PDFDocument()
        var insertIndex = 0
        for url in urls {
            guard let doc = PDFDocument(url: url) else { continue }
            for i in 0..<doc.pageCount {
                if let page = doc.page(at: i) {
                    merged.insert(page, at: insertIndex)
                    insertIndex += 1
                }
            }
        }
        guard insertIndex > 0, merged.write(to: outputURL) else {
            throw ConversionError.failedToCreatePDFContext
        }
    }

    public static func extractPDFPages(from sourceURL: URL, zeroBasedIndices: [Int], outputURL: URL) throws {
        guard let source = PDFDocument(url: sourceURL) else {
            throw ConversionError.failedToCreatePDFContext
        }
        let target = PDFDocument()
        var insertIdx = 0
        for idx in zeroBasedIndices where idx >= 0 && idx < source.pageCount {
            if let page = source.page(at: idx) {
                target.insert(page, at: insertIdx)
                insertIdx += 1
            }
        }
        guard insertIdx > 0, target.write(to: outputURL) else {
            throw ConversionError.failedToCreatePDFContext
        }
    }

    public static func deletePDFPages(from sourceURL: URL, zeroBasedIndices: Set<Int>, outputURL: URL) throws {
        guard let source = PDFDocument(url: sourceURL) else {
            throw ConversionError.failedToCreatePDFContext
        }
        let target = PDFDocument()
        var insertIdx = 0
        for idx in 0..<source.pageCount where !zeroBasedIndices.contains(idx) {
            if let page = source.page(at: idx) {
                target.insert(page, at: insertIdx)
                insertIdx += 1
            }
        }
        guard insertIdx > 0, target.write(to: outputURL) else {
            throw ConversionError.failedToCreatePDFContext
        }
    }

    public static func rotatePDFPage(at url: URL, zeroBasedIndex: Int, by degrees: Int) throws {
        guard let doc = PDFDocument(url: url),
              let page = doc.page(at: zeroBasedIndex) else {
            throw ConversionError.failedToCreatePDFContext
        }
        page.rotation = (page.rotation + degrees + 360) % 360
        guard doc.write(to: url) else {
            throw ConversionError.failedToCreatePDFContext
        }
    }
}
