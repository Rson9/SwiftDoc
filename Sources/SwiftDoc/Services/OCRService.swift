import Foundation
import AppKit
import PDFKit
import Vision

enum OCRError: LocalizedError {
    case failedToLoadImage
    case failedToLoadPDF

    var errorDescription: String? {
        switch self {
        case .failedToLoadImage: return "无法加载图片进行 OCR 识别。"
        case .failedToLoadPDF: return "无法加载 PDF 进行文字提取。"
        }
    }
}

struct OCRService {
    /// Runs Apple Vision offline OCR (Chinese + English) on a CGImage.
    static func recognizeText(from cgImage: CGImage) async throws -> String {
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

    static func recognizeText(fromImageURL url: URL) async throws -> String {
        guard let nsImage = NSImage(contentsOf: url),
              let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            throw OCRError.failedToLoadImage
        }
        return try await recognizeText(from: cgImage)
    }

    /// Extracts text from PDF; falls back to Vision OCR per page if a page is scanned (no selectable text).
    static func extractText(fromPDFURL url: URL, maxPages: Int = 15) async throws -> String {
        guard let pdfDoc = PDFDocument(url: url) else {
            throw OCRError.failedToLoadPDF
        }

        let pageCount = min(pdfDoc.pageCount, maxPages)
        var sections: [String] = []

        for index in 0..<pageCount {
            guard let page = pdfDoc.page(at: index) else { continue }
            let directText = page.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            if !directText.isEmpty {
                sections.append("--- 第 \(index + 1) 页 ---\n\(directText)")
            } else {
                // Render scanned page to image and run Vision OCR
                let bounds = page.bounds(for: .mediaBox)
                let scale: CGFloat = 2.0
                let targetSize = CGSize(width: bounds.width * scale, height: bounds.height * scale)
                let thumbnail = page.thumbnail(of: targetSize, for: .mediaBox)
                if let cgImage = thumbnail.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                    let ocrText = try await recognizeText(from: cgImage)
                    sections.append("--- 第 \(index + 1) 页 (OCR) ---\n\(ocrText)")
                }
            }
        }

        if pdfDoc.pageCount > maxPages {
            sections.append("\n[提示：共 \(pdfDoc.pageCount) 页，当前仅提取前 \(maxPages) 页]")
        }
        return sections.joined(separator: "\n\n")
    }
}
