import Foundation
import AppKit
import PDFKit
import Vision
import CoreGraphics

public enum OCRError: LocalizedError {
    case failedToLoadImage
    case failedToLoadPDF

    public var errorDescription: String? {
        switch self {
        case .failedToLoadImage: return "Failed to load image for OCR."
        case .failedToLoadPDF: return "Failed to load PDF for text extraction."
        }
    }
}

public struct OCRService {
    /// Runs Apple Vision offline OCR (Chinese + English) on a CGImage.
    public static func recognizeText(from cgImage: CGImage) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            try handler.perform([request])

            let lines = (request.results ?? []).compactMap { observation in
                observation.topCandidates(1).first?.string
            }
            return lines.joined(separator: "\n")
        }.value
    }

    public static func recognizeText(fromImageURL url: URL) async throws -> String {
        guard let nsImage = NSImage(contentsOf: url),
              let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            throw OCRError.failedToLoadImage
        }
        return try await recognizeText(from: cgImage)
    }

    /// Renders a PDFPage cleanly into a 2x CGImage with a white background for reliable Vision OCR.
    private static func renderPageToCGImage(_ page: PDFPage, scale: CGFloat = 2.0) -> CGImage? {
        let bounds = page.bounds(for: .mediaBox)
        let width = max(1, Int((bounds.width * scale).rounded()))
        let height = max(1, Int((bounds.height * scale).rounded()))

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: -bounds.origin.x, y: -bounds.origin.y)
        page.draw(with: .mediaBox, to: ctx)
        return ctx.makeImage()
    }

    /// Extracts text from specified 0-based page indices (or all pages if `pageIndices` is nil).
    /// Falls back to Vision OCR per page if a page has no selectable text.
    public static func extractText(
        fromPDFURL url: URL,
        pageIndices: [Int]? = nil,
        onProgress: (@MainActor @Sendable (Int, Int) -> Void)? = nil
    ) async throws -> String {
        guard let pdfDoc = PDFDocument(url: url) else {
            throw OCRError.failedToLoadPDF
        }

        let total = pdfDoc.pageCount
        let targetIndices: [Int]
        if let requested = pageIndices {
            targetIndices = requested.filter { $0 >= 0 && $0 < total }
        } else {
            targetIndices = Array(0..<total)
        }
        guard !targetIndices.isEmpty else { return "" }

        var sections: [String] = []
        for (step, index) in targetIndices.enumerated() {
            if let onProgress {
                await onProgress(step + 1, targetIndices.count)
            }
            guard let page = pdfDoc.page(at: index) else { continue }
            let directText = page.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            if !directText.isEmpty {
                sections.append("--- Page \(index + 1) ---\n\(directText)")
            } else if let cgImage = renderPageToCGImage(page, scale: 2.0) {
                let ocrText = try await recognizeText(from: cgImage)
                if !ocrText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    sections.append("--- Page \(index + 1) (OCR) ---\n\(ocrText)")
                } else {
                    sections.append("--- Page \(index + 1) (OCR) ---\n(Empty)")
                }
            }
        }

        return sections.joined(separator: "\n\n")
    }
}
