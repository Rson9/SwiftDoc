import Foundation
import AppKit
import UniformTypeIdentifiers

public enum DocumentKind: String, Codable, Sendable {
    case image
    case pdf
    case docx
}

public struct WorkspaceDocument: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var url: URL
    public var name: String
    public let kind: DocumentKind
    public var rotationDegrees: Int = 0 // 0, 90, 180, 270 for images
    public var isUntitled: Bool = false
    public var isDirty: Bool = false
    public var cachedOCRText: String?

    public init(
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

    public static func detectKind(for url: URL) -> DocumentKind? {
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

public enum PDFPagePreset: String, CaseIterable, Identifiable, Sendable {
    case a4 = "A4"
    case letter = "Letter"
    case fitImage = "fitImage"

    public var id: String { rawValue }

    @MainActor
    public var displayName: String {
        switch self {
        case .a4: return "A4"
        case .letter: return "Letter"
        case .fitImage: return L10n.t("Fit Image", "适应图片尺寸")
        }
    }

    public var pointSize: CGSize? {
        switch self {
        case .a4: return CGSize(width: 595.2, height: 841.8)
        case .letter: return CGSize(width: 612.0, height: 792.0)
        case .fitImage: return nil
        }
    }
}

public enum PDFOrientation: String, CaseIterable, Identifiable, Sendable {
    case auto = "auto"
    case portrait = "portrait"
    case landscape = "landscape"

    public var id: String { rawValue }

    @MainActor
    public var displayName: String {
        switch self {
        case .auto: return L10n.t("Auto", "自动匹配")
        case .portrait: return L10n.t("Portrait", "纵向")
        case .landscape: return L10n.t("Landscape", "横向")
        }
    }
}

public struct ImageToPDFOptions: Sendable {
    public var preset: PDFPagePreset = .a4
    public var orientation: PDFOrientation = .auto
    public var marginPoints: CGFloat = 24
    public var jpegQuality: CGFloat = 0.88

    public init(
        preset: PDFPagePreset = .a4,
        orientation: PDFOrientation = .auto,
        marginPoints: CGFloat = 24,
        jpegQuality: CGFloat = 0.88
    ) {
        self.preset = preset
        self.orientation = orientation
        self.marginPoints = marginPoints
        self.jpegQuality = jpegQuality
    }
}

public struct ChatMessage: Identifiable, Sendable {
    public enum Role: String, Sendable {
        case user
        case assistant
        case tool
        case system
    }

    public let id: UUID
    public let role: Role
    public var content: String
    public var toolName: String?
    public var timestamp: Date

    public init(id: UUID = UUID(), role: Role, content: String, toolName: String? = nil, timestamp: Date = Date()) {
        self.id = id
        self.role = role
        self.content = content
        self.toolName = toolName
        self.timestamp = timestamp
    }
}

public struct RecentDocument: Identifiable, Codable, Hashable, Sendable {
    public let path: String
    public let name: String
    public let kind: DocumentKind
    public var lastOpenedAt: Date

    public var id: String { path }
    public var url: URL { URL(fileURLWithPath: path) }

    public init(path: String, name: String, kind: DocumentKind, lastOpenedAt: Date) {
        self.path = path
        self.name = name
        self.kind = kind
        self.lastOpenedAt = lastOpenedAt
    }
}

public struct AIConfig: Codable, Sendable {
    public var baseURL: String = "https://api.openai.com/v1"
    public var apiKey: String = ""
    public var model: String = "gpt-4o-mini"
    public var sendImageToVisionModel: Bool = true

    private static let storageKey = "SwiftDoc.AIConfig.v1"

    public init() {}

    public static func load() -> AIConfig {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let config = try? JSONDecoder().decode(AIConfig.self, from: data) else {
            return AIConfig()
        }
        return config
    }

    public func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }
}
