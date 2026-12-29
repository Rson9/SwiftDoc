import Foundation
import AppKit
import PDFKit
import SwiftDocCore

@main
struct SwiftDocCLI {
    static func main() async {
        // Initialize NSApplication in accessory/prohibited mode so AppKit/PDFKit/Print work cleanly from CLI
        await MainActor.run {
            let app = NSApplication.shared
            app.setActivationPolicy(.prohibited)
        }

        let args = Array(CommandLine.arguments.dropFirst())
        guard let command = args.first else {
            printUsage()
            exit(0)
        }

        let rest = Array(args.dropFirst())
        let jsonMode = rest.contains("--json")
        let shouldOpen = rest.contains("--open")

        do {
            switch command {
            case "-h", "--help", "help":
                printUsage()

            case "-v", "--version", "version":
                print("swiftdoc 0.1.0")

            case "open":
                let files = positionalArgs(rest)
                guard !files.isEmpty else { throw CLIError.missingArgument("files") }
                let urls = files.map { resolveURL($0) }
                openInSwiftDocApp(urls: urls)
                emit(json: jsonMode, payload: ["ok": true, "opened": urls.map(\.path)], message: "Opened \(urls.count) file(s) in SwiftDoc.")

            case "print":
                let files = positionalArgs(rest)
                guard let file = files.first else { throw CLIError.missingArgument("file") }
                let url = resolveURL(file)
                guard FileManager.default.fileExists(atPath: url.path) else {
                    throw CLIError.fileNotFound(url.path)
                }
                let direct = rest.contains("--direct")
                try await MainActor.run {
                    if !direct {
                        NSApp.setActivationPolicy(.accessory)
                        NSApp.activate(ignoringOtherApps: true)
                    }
                    guard let kind = WorkspaceDocument.detectKind(for: url) else {
                        throw CLIError.unsupportedFormat(url.path)
                    }
                    switch kind {
                    case .image:
                        PrintService.printImage(url: url, showsPrintPanel: !direct)
                    case .pdf:
                        PrintService.printPDF(url: url, showsPrintPanel: !direct)
                    case .docx:
                        let attr = try PDFAndImageService.loadAttributedString(from: url)
                        PrintService.printAttributedString(attr, showsPrintPanel: !direct)
                    }
                }
                emit(json: jsonMode, payload: ["ok": true, "printed": url.path, "direct": direct], message: "Sent to printer: \(url.path)")

            case "ocr":
                let files = positionalArgs(rest)
                guard let file = files.first else { throw CLIError.missingArgument("file") }
                let url = resolveURL(file)
                guard FileManager.default.fileExists(atPath: url.path) else {
                    throw CLIError.fileNotFound(url.path)
                }
                guard let kind = WorkspaceDocument.detectKind(for: url) else {
                    throw CLIError.unsupportedFormat(url.path)
                }
                let text: String
                switch kind {
                case .image:
                    text = try await OCRService.recognizeText(fromImageURL: url)
                case .pdf:
                    var pageIndices: [Int]? = nil
                    if let pagesSpec = optionValue("--pages", in: rest),
                       let pdfDoc = PDFDocument(url: url) {
                        let parsed = PDFAndImageService.parsePageIndices(pagesSpec, pageCount: pdfDoc.pageCount)
                        if !parsed.isEmpty { pageIndices = parsed }
                    }
                    text = try await OCRService.extractText(fromPDFURL: url, pageIndices: pageIndices)
                case .docx:
                    text = try PDFAndImageService.loadAttributedString(from: url).string
                }
                if jsonMode {
                    emitJSON(["ok": true, "file": url.path, "text": text, "characters": text.count])
                } else {
                    print(text)
                }

            case "images-to-pdf":
                let inputs = positionalArgs(rest)
                guard !inputs.isEmpty else { throw CLIError.missingArgument("input images") }
                guard let outPath = optionValue("-o", in: rest) ?? optionValue("--output", in: rest) else {
                    throw CLIError.missingOption("-o <output.pdf>")
                }
                let inputURLs = inputs.map { resolveURL($0) }
                let outURL = resolveURL(outPath)

                var opts = ImageToPDFOptions()
                if let paper = optionValue("--paper", in: rest)?.lowercased() {
                    switch paper {
                    case "letter": opts.preset = .letter
                    case "fit", "fitimage": opts.preset = .fitImage
                    default: opts.preset = .a4
                    }
                }
                if let orient = optionValue("--orientation", in: rest)?.lowercased() {
                    switch orient {
                    case "portrait": opts.orientation = .portrait
                    case "landscape": opts.orientation = .landscape
                    default: opts.orientation = .auto
                    }
                }
                if let m = optionValue("--margin", in: rest), let val = Double(m) {
                    opts.marginPoints = CGFloat(val)
                }
                if let q = optionValue("--quality", in: rest), let val = Double(q) {
                    opts.jpegQuality = CGFloat(min(max(val, 0.1), 1.0))
                }

                try PDFAndImageService.convertImagesToPDF(imageURLs: inputURLs, options: opts, outputURL: outURL)
                if shouldOpen { openInSwiftDocApp(urls: [outURL]) }
                emit(json: jsonMode, payload: ["ok": true, "output": outURL.path, "pages": inputURLs.count], message: "Created PDF (\(inputURLs.count) pages): \(outURL.path)")

            case "image-edit":
                let inputs = positionalArgs(rest)
                guard let inputPath = inputs.first else { throw CLIError.missingArgument("input image") }
                let inURL = resolveURL(inputPath)
                let outURL = resolveURL(optionValue("-o", in: rest) ?? optionValue("--output", in: rest) ?? inputPath)
                guard var img = NSImage(contentsOf: inURL) else {
                    throw CLIError.fileNotFound(inURL.path)
                }
                if let rotStr = optionValue("--rotate", in: rest), let deg = Int(rotStr) {
                    img = PDFAndImageService.rotatedImage(img, degrees: deg)
                }
                if let flip = optionValue("--flip", in: rest)?.lowercased() {
                    img = PDFAndImageService.flippedImage(img, horizontal: flip != "v" && flip != "vertical")
                }
                if let widthStr = optionValue("--resize", in: rest), let w = Double(widthStr) {
                    img = PDFAndImageService.resizedImage(img, targetWidth: CGFloat(w))
                }
                try PDFAndImageService.saveNSImage(img, to: outURL)
                if shouldOpen { openInSwiftDocApp(urls: [outURL]) }
                emit(json: jsonMode, payload: ["ok": true, "output": outURL.path, "width": Int(img.size.width), "height": Int(img.size.height)], message: "Saved edited image (\(Int(img.size.width))x\(Int(img.size.height))): \(outURL.path)")

            case "pdf-merge":
                let inputs = positionalArgs(rest)
                guard inputs.count >= 2 else { throw CLIError.missingArgument("at least 2 PDF files") }
                guard let outPath = optionValue("-o", in: rest) ?? optionValue("--output", in: rest) else {
                    throw CLIError.missingOption("-o <output.pdf>")
                }
                let outURL = resolveURL(outPath)
                try PDFAndImageService.mergePDFs(urls: inputs.map { resolveURL($0) }, outputURL: outURL)
                if shouldOpen { openInSwiftDocApp(urls: [outURL]) }
                emit(json: jsonMode, payload: ["ok": true, "output": outURL.path, "merged": inputs.count], message: "Merged \(inputs.count) PDFs: \(outURL.path)")

            case "pdf-extract":
                guard let inPath = positionalArgs(rest).first else { throw CLIError.missingArgument("input.pdf") }
                guard let pagesSpec = optionValue("--pages", in: rest) else { throw CLIError.missingOption("--pages <1-3,5>") }
                guard let outPath = optionValue("-o", in: rest) ?? optionValue("--output", in: rest) else {
                    throw CLIError.missingOption("-o <output.pdf>")
                }
                let inURL = resolveURL(inPath)
                let outURL = resolveURL(outPath)
                guard let pdfDoc = PDFDocument(url: inURL) else { throw CLIError.fileNotFound(inURL.path) }
                let indices = PDFAndImageService.parsePageIndices(pagesSpec, pageCount: pdfDoc.pageCount)
                guard !indices.isEmpty else { throw CLIError.invalidArgument("No valid pages in '\(pagesSpec)'") }
                try PDFAndImageService.extractPDFPages(from: inURL, zeroBasedIndices: indices, outputURL: outURL)
                if shouldOpen { openInSwiftDocApp(urls: [outURL]) }
                emit(json: jsonMode, payload: ["ok": true, "output": outURL.path, "pages": indices.count], message: "Extracted \(indices.count) page(s): \(outURL.path)")

            case "pdf-delete":
                guard let inPath = positionalArgs(rest).first else { throw CLIError.missingArgument("input.pdf") }
                guard let pagesSpec = optionValue("--pages", in: rest) else { throw CLIError.missingOption("--pages <2,4>") }
                guard let outPath = optionValue("-o", in: rest) ?? optionValue("--output", in: rest) else {
                    throw CLIError.missingOption("-o <output.pdf>")
                }
                let inURL = resolveURL(inPath)
                let outURL = resolveURL(outPath)
                guard let pdfDoc = PDFDocument(url: inURL) else { throw CLIError.fileNotFound(inURL.path) }
                let indices = Set(PDFAndImageService.parsePageIndices(pagesSpec, pageCount: pdfDoc.pageCount))
                guard !indices.isEmpty else { throw CLIError.invalidArgument("No valid pages in '\(pagesSpec)'") }
                try PDFAndImageService.deletePDFPages(from: inURL, zeroBasedIndices: indices, outputURL: outURL)
                if shouldOpen { openInSwiftDocApp(urls: [outURL]) }
                emit(json: jsonMode, payload: ["ok": true, "output": outURL.path, "deleted": indices.count], message: "Deleted \(indices.count) page(s): \(outURL.path)")

            case "pdf-watermark":
                guard let inPath = positionalArgs(rest).first else { throw CLIError.missingArgument("input.pdf") }
                guard let text = optionValue("--text", in: rest), !text.isEmpty else { throw CLIError.missingOption("--text <watermark>") }
                guard let outPath = optionValue("-o", in: rest) ?? optionValue("--output", in: rest) else {
                    throw CLIError.missingOption("-o <output.pdf>")
                }
                let inURL = resolveURL(inPath)
                let outURL = resolveURL(outPath)
                let opacity = CGFloat(Double(optionValue("--opacity", in: rest) ?? "0.18") ?? 0.18)
                guard let pdfDoc = PDFDocument(url: inURL) else { throw CLIError.fileNotFound(inURL.path) }
                let result = try PDFAndImageService.applyTextWatermark(to: pdfDoc, text: text, opacity: opacity)
                try PDFAndImageService.savePDFDocument(result, to: outURL)
                if shouldOpen { openInSwiftDocApp(urls: [outURL]) }
                emit(json: jsonMode, payload: ["ok": true, "output": outURL.path], message: "Watermarked PDF: \(outURL.path)")

            case "pdf-encrypt":
                guard let inPath = positionalArgs(rest).first else { throw CLIError.missingArgument("input.pdf") }
                guard let pwd = optionValue("--password", in: rest), !pwd.isEmpty else { throw CLIError.missingOption("--password <secret>") }
                guard let outPath = optionValue("-o", in: rest) ?? optionValue("--output", in: rest) else {
                    throw CLIError.missingOption("-o <output.pdf>")
                }
                let inURL = resolveURL(inPath)
                let outURL = resolveURL(outPath)
                guard let pdfDoc = PDFDocument(url: inURL) else { throw CLIError.fileNotFound(inURL.path) }
                try PDFAndImageService.saveEncryptedPDF(pdfDoc, to: outURL, password: pwd)
                emit(json: jsonMode, payload: ["ok": true, "output": outURL.path], message: "Encrypted PDF: \(outURL.path)")

            case "pdf-to-png":
                guard let inPath = positionalArgs(rest).first else { throw CLIError.missingArgument("input.pdf") }
                guard let outDir = optionValue("-o", in: rest) ?? optionValue("--output", in: rest) else {
                    throw CLIError.missingOption("-o <output-directory>")
                }
                let inURL = resolveURL(inPath)
                let outDirURL = resolveURL(outDir)
                try FileManager.default.createDirectory(at: outDirURL, withIntermediateDirectories: true)
                let scale = CGFloat(Double(optionValue("--scale", in: rest) ?? "2.0") ?? 2.0)
                guard let pdfDoc = PDFDocument(url: inURL) else { throw CLIError.fileNotFound(inURL.path) }
                let base = (inURL.lastPathComponent as NSString).deletingPathExtension
                let exported = try PDFAndImageService.exportPDFPagesToPNG(pdfDocument: pdfDoc, baseName: base, outputDirectory: outDirURL, scale: scale)
                emit(json: jsonMode, payload: ["ok": true, "directory": outDirURL.path, "files": exported.map(\.path)], message: "Exported \(exported.count) PNG(s) to \(outDirURL.path)")

            case "pdf-to-docx":
                guard let inPath = positionalArgs(rest).first else { throw CLIError.missingArgument("input.pdf") }
                guard let outPath = optionValue("-o", in: rest) ?? optionValue("--output", in: rest) else {
                    throw CLIError.missingOption("-o <output.docx>")
                }
                let inURL = resolveURL(inPath)
                let outURL = resolveURL(outPath)
                var pageIndices: [Int]? = nil
                if let pagesSpec = optionValue("--pages", in: rest),
                   let pdfDoc = PDFDocument(url: inURL) {
                    let parsed = PDFAndImageService.parsePageIndices(pagesSpec, pageCount: pdfDoc.pageCount)
                    if !parsed.isEmpty { pageIndices = parsed }
                }
                let text = try await OCRService.extractText(fromPDFURL: inURL, pageIndices: pageIndices)
                let attr = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 14)])
                try PDFAndImageService.saveAttributedString(attr, to: outURL)
                if shouldOpen { openInSwiftDocApp(urls: [outURL]) }
                emit(json: jsonMode, payload: ["ok": true, "output": outURL.path, "characters": text.count], message: "Converted PDF to DOCX: \(outURL.path)")

            case "docx-read":
                guard let inPath = positionalArgs(rest).first else { throw CLIError.missingArgument("input.docx") }
                let inURL = resolveURL(inPath)
                let text = try PDFAndImageService.loadAttributedString(from: inURL).string
                if jsonMode {
                    emitJSON(["ok": true, "file": inURL.path, "text": text, "characters": text.count])
                } else {
                    print(text)
                }

            case "docx-write":
                guard let outPath = optionValue("-o", in: rest) ?? optionValue("--output", in: rest) else {
                    throw CLIError.missingOption("-o <output.docx>")
                }
                let content: String
                if let fromFile = optionValue("--from-file", in: rest) {
                    content = try String(contentsOf: resolveURL(fromFile), encoding: .utf8)
                } else if let inline = optionValue("--text", in: rest) {
                    content = inline
                } else {
                    throw CLIError.missingOption("--text <content> or --from-file <path>")
                }
                let outURL = resolveURL(outPath)
                let attr = NSAttributedString(string: content, attributes: [.font: NSFont.systemFont(ofSize: 14)])
                try PDFAndImageService.saveAttributedString(attr, to: outURL)
                if shouldOpen { openInSwiftDocApp(urls: [outURL]) }
                emit(json: jsonMode, payload: ["ok": true, "output": outURL.path, "characters": content.count], message: "Wrote DOCX: \(outURL.path)")

            case "docx-to-pdf":
                guard let inPath = positionalArgs(rest).first else { throw CLIError.missingArgument("input.docx") }
                guard let outPath = optionValue("-o", in: rest) ?? optionValue("--output", in: rest) else {
                    throw CLIError.missingOption("-o <output.pdf>")
                }
                let inURL = resolveURL(inPath)
                let outURL = resolveURL(outPath)
                let attr = try PDFAndImageService.loadAttributedString(from: inURL)
                try await MainActor.run {
                    try PDFAndImageService.exportAttributedStringToPDF(attr, to: outURL)
                }
                if shouldOpen { openInSwiftDocApp(urls: [outURL]) }
                emit(json: jsonMode, payload: ["ok": true, "output": outURL.path], message: "Exported DOCX to PDF: \(outURL.path)")

            case "compress":
                guard let inPath = positionalArgs(rest).first else { throw CLIError.missingArgument("input PDF or image") }
                guard let outPath = optionValue("-o", in: rest) ?? optionValue("--output", in: rest) else {
                    throw CLIError.missingOption("-o <output>")
                }
                let inURL = resolveURL(inPath)
                let outURL = resolveURL(outPath)
                guard let kind = WorkspaceDocument.detectKind(for: inURL), (kind == .pdf || kind == .image) else {
                    throw CLIError.unsupportedFormat(inURL.path)
                }
                let q = CGFloat(min(max(Double(optionValue("--quality", in: rest) ?? "0.65") ?? 0.65, 0.1), 0.95))
                let (before, after): (Int64, Int64)
                if kind == .pdf {
                    (before, after) = try PDFAndImageService.compressPDF(sourceURL: inURL, outputURL: outURL, scale: 1.0 + q, jpegQuality: q)
                } else {
                    (before, after) = try PDFAndImageService.compressImage(sourceURL: inURL, outputURL: outURL, maxWidth: nil, jpegQuality: q)
                }
                if shouldOpen { openInSwiftDocApp(urls: [outURL]) }
                emit(json: jsonMode, payload: ["ok": true, "output": outURL.path, "originalBytes": before, "outputBytes": after], message: "Compressed \(before) -> \(after) bytes: \(outURL.path)")

            default:
                throw CLIError.unknownCommand(command)
            }
        } catch {
            if jsonMode {
                emitJSON(["ok": false, "error": error.localizedDescription])
            } else {
                fputs("Error: \(error.localizedDescription)\n", stderr)
            }
            exit(1)
        }
    }

    // MARK: - Helpers

    enum CLIError: LocalizedError {
        case missingArgument(String)
        case missingOption(String)
        case invalidArgument(String)
        case fileNotFound(String)
        case unsupportedFormat(String)
        case unknownCommand(String)

        var errorDescription: String? {
            switch self {
            case .missingArgument(let s): return "Missing required argument: \(s)"
            case .missingOption(let s): return "Missing required option: \(s)"
            case .invalidArgument(let s): return s
            case .fileNotFound(let s): return "File not found: \(s)"
            case .unsupportedFormat(let s): return "Unsupported file format: \(s)"
            case .unknownCommand(let s): return "Unknown command '\(s)'. Run 'swiftdoc --help' for usage."
            }
        }
    }

    private static let valueOptions: Set<String> = [
        "-o", "--output", "--paper", "--orientation", "--margin", "--quality",
        "--rotate", "--flip", "--resize", "--pages", "--text", "--opacity",
        "--password", "--scale", "--from-file"
    ]

    private static func optionValue(_ flag: String, in args: [String]) -> String? {
        guard let idx = args.firstIndex(of: flag), idx + 1 < args.count else { return nil }
        return args[idx + 1]
    }

    private static func positionalArgs(_ args: [String]) -> [String] {
        var result: [String] = []
        var i = 0
        while i < args.count {
            let arg = args[i]
            if valueOptions.contains(arg) {
                i += 2
            } else if arg.hasPrefix("-") {
                i += 1
            } else {
                result.append(arg)
                i += 1
            }
        }
        return result
    }

    private static func resolveURL(_ path: String) -> URL {
        let expanded = (path as NSString).expandingTildeInPath
        if expanded.hasPrefix("/") {
            return URL(fileURLWithPath: expanded).standardizedFileURL
        }
        return URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent(expanded)
            .standardizedFileURL
    }

    private static func openInSwiftDocApp(urls: [URL]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        // Prefer installed SwiftDoc.app if available, otherwise fall back to default handler
        if FileManager.default.fileExists(atPath: "/Applications/SwiftDoc.app") {
            process.arguments = ["-a", "/Applications/SwiftDoc.app"] + urls.map(\.path)
        } else {
            process.arguments = urls.map(\.path)
        }
        try? process.run()
    }

    private static func emit(json: Bool, payload: [String: Any], message: String) {
        if json {
            emitJSON(payload)
        } else {
            print(message)
        }
    }

    private static func emitJSON(_ obj: [String: Any]) {
        if let data = try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys]),
           let str = String(data: data, encoding: .utf8) {
            print(str)
        }
    }

    private static func printUsage() {
        print("""
        swiftdoc 0.1.0 — Native macOS CLI for images, PDF, Word (DOCX), Vision OCR, and printing.

        USAGE:
          swiftdoc <command> [arguments] [options]

        COMMANDS:
          open <files...>                                        Open files in SwiftDoc.app
          print <file> [--direct]                                Print image, PDF, or DOCX (--direct skips dialog)
          ocr <image-or-pdf> [--pages 1-3,5] [--json]            Offline Apple Vision OCR (EN + ZH)
          images-to-pdf <imgs...> -o <out.pdf> [--paper a4|letter|fit] [--orientation auto|portrait|landscape] [--margin 24] [--quality 0.88] [--open]
          image-edit <img...> -o <out> [--rotate 90] [--flip h|v] [--resize 1200] [--open]
          pdf-merge <pdfs...> -o <out.pdf> [--open]              Merge multiple PDFs
          pdf-extract <in.pdf> --pages <1-3,5> -o <out.pdf>      Extract specified pages
          pdf-delete <in.pdf> --pages <2,4> -o <out.pdf>         Delete specified pages
          pdf-watermark <in.pdf> --text <str> [--opacity 0.18] -o <out.pdf>
          pdf-encrypt <in.pdf> --password <pwd> -o <out.pdf>     Encrypt PDF with password
          pdf-to-png <in.pdf> -o <dir> [--scale 2.0]             Export PDF pages as PNGs
          pdf-to-docx <in.pdf> -o <out.docx> [--pages 1-5]       Convert PDF to DOCX (with OCR)
          docx-read <in.docx> [--json]                           Read plain text from DOCX
          docx-write -o <out.docx> (--text <str> | --from-file <path>)
          docx-to-pdf <in.docx> -o <out.pdf>                     Export DOCX to PDF
          compress <pdf-or-img> -o <out> [--quality 0.65]        Compress PDF or image

        GLOBAL FLAGS:
          --json    Output structured JSON
          --open    Open the output file in SwiftDoc.app when done
        """)
    }
}
