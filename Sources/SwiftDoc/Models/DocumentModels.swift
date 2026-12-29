import Foundation
import AppKit
import UniformTypeIdentifiers

enum DocumentKind: String, Codable, Sendable {
    case image
    case pdf
    case docx
}

struct WorkspaceDocument: Identifiable, Hashable, Sendable {
    let id: UUID
    var url: URL
    var name: String
    let kind: DocumentKind
    var rotationDegrees: Int = 0 // 0, 90, 180, 270 for images
    var isUntitled: Bool = false
    var isDirty: Bool = false
    var cachedOCRText: String?

    init(
        id: UUID = UUID(),
        url: URL,
        name: String? = nil,
        kind: DocumentKind,
        isUntitled: Bool = false,
        isDirty: Bool = false
    ) {
        self.id = id
        self.url = url
        self.name = name ?? url.lastPathComponent
        self.kind = kind
        self.isUntitled = isUntitled
        self.isDirty = isDirty
    }

    static func detectKind(for url: URL) -> DocumentKind? {
        let ext = url.pathExtension.lowercased()
        if ext == "pdf" {
            return .pdf
        }
        if ext == "docx" || ext == "doc" || ext == "rtf" {
            return .docx
        }
        if let type = UTType(filenameExtension: ext), type.conforms(to: .image) {
            return .image
        }
        let imageExts: Set<String> = ["png", "jpg", "jpeg", "heic", "heif", "webp", "tiff", "tif", "gif", "bmp", "svg"]
        if imageExts.contains(ext) {
            return .image
        }
        return nil
    }
}

enum PDFPagePreset: String, CaseIterable, Identifiable, Sendable {
    case a4 = "A4"
    case letter = "Letter"
    case fitImage = "fitImage"

    var id: String { rawValue }

    @MainActor
    var displayName: String {
        switch self {
        case .a4: return "A4"
        case .letter: return "Letter"
        case .fitImage: return L10n.t("Fit Image", "适应图片尺寸")
        }
    }

    var pointSize: CGSize? {
        switch self {
        case .a4: return CGSize(width: 595.2, height: 841.8)
        case .letter: return CGSize(width: 612.0, height: 792.0)
        case .fitImage: return nil
        }
    }
}

enum PDFOrientation: String, CaseIterable, Identifiable, Sendable {
    case auto = "auto"
    case portrait = "portrait"
    case landscape = "landscape"

    var id: String { rawValue }

    @MainActor
    var displayName: String {
        switch self {
        case .auto: return L10n.t("Auto", "自动匹配")
        case .portrait: return L10n.t("Portrait", "纵向")
        case .landscape: return L10n.t("Landscape", "横向")
        }
    }
}

struct ImageToPDFOptions: Sendable {
    var preset: PDFPagePreset = .a4
    var orientation: PDFOrientation = .auto
    var marginPoints: CGFloat = 24
    var jpegQuality: CGFloat = 0.88
}

struct ChatMessage: Identifiable, Sendable {
    enum Role: String, Sendable {
        case user
        case assistant
        case tool
        case system
    }

    let id: UUID
    let role: Role
    var content: String
    var toolName: String?
    var timestamp: Date

    init(id: UUID = UUID(), role: Role, content: String, toolName: String? = nil, timestamp: Date = Date()) {
        self.id = id
        self.role = role
        self.content = content
        self.toolName = toolName
        self.timestamp = timestamp
    }
}

struct RecentDocument: Identifiable, Codable, Hashable, Sendable {
    let path: String
    let name: String
    let kind: DocumentKind
    var lastOpenedAt: Date

    var id: String { path }
    var url: URL { URL(fileURLWithPath: path) }
}

struct AIConfig: Codable, Sendable {
    var baseURL: String = "https://api.openai.com/v1"
    var apiKey: String = ""
    var model: String = "gpt-4o-mini"
    var sendImageToVisionModel: Bool = true

    private static let storageKey = "SwiftDoc.AIConfig.v1"

    static func load() -> AIConfig {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let config = try? JSONDecoder().decode(AIConfig.self, from: data) else {
            return AIConfig()
        }
        return config
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }
}
