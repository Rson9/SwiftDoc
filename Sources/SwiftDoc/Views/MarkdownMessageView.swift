import SwiftUI
import AppKit

/// Pure-Swift lightweight Markdown renderer tailored for AI replies in SwiftDoc's warm off-white theme.
struct MarkdownMessageView: View {
    let text: String

    private enum Block: Identifiable {
        case heading(id: Int, level: Int, text: String)
        case paragraph(id: Int, text: String)
        case bullet(id: Int, text: String)
        case numbered(id: Int, number: String, text: String)
        case quote(id: Int, text: String)
        case codeBlock(id: Int, language: String, code: String)
        case divider(id: Int)

        var id: Int {
            switch self {
            case .heading(let id, _, _),
                 .paragraph(let id, _),
                 .bullet(let id, _),
                 .numbered(let id, _, _),
                 .quote(let id, _),
                 .codeBlock(let id, _, _),
                 .divider(let id):
                return id
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(parseBlocks(text)) { block in
                renderBlock(block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func renderBlock(_ block: Block) -> some View {
        switch block {
        case .heading(_, let level, let content):
            inlineMarkdownText(content)
                .font(.system(size: level == 1 ? 15 : (level == 2 ? 13.5 : 12.5), weight: .semibold))
                .foregroundStyle(AppTheme.primaryText)
                .padding(.top, 4)
                .textSelection(.enabled)

        case .paragraph(_, let content):
            inlineMarkdownText(content)
                .font(.system(size: 12.5))
                .foregroundStyle(AppTheme.primaryText)
                .lineSpacing(3)
                .textSelection(.enabled)

        case .bullet(_, let content):
            HStack(alignment: .top, spacing: 6) {
                Text("•")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(AppTheme.secondaryText)
                inlineMarkdownText(content)
                    .font(.system(size: 12.5))
                    .foregroundStyle(AppTheme.primaryText)
                    .lineSpacing(3)
                    .textSelection(.enabled)
            }
            .padding(.leading, 4)

        case .numbered(_, let number, let content):
            HStack(alignment: .top, spacing: 6) {
                Text("\(number).")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(AppTheme.secondaryText)
                inlineMarkdownText(content)
                    .font(.system(size: 12.5))
                    .foregroundStyle(AppTheme.primaryText)
                    .lineSpacing(3)
                    .textSelection(.enabled)
            }
            .padding(.leading, 4)

        case .quote(_, let content):
            HStack(alignment: .top, spacing: 8) {
                Rectangle()
                    .fill(AppTheme.border)
                    .frame(width: 2)
                inlineMarkdownText(content)
                    .font(.system(size: 12))
                    .foregroundStyle(AppTheme.secondaryText)
                    .lineSpacing(3)
                    .textSelection(.enabled)
            }
            .padding(.vertical, 2)

        case .codeBlock(_, let language, let code):
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(language.isEmpty ? "code" : language)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(AppTheme.tertiaryText)
                    Spacer()
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(code, forType: .string)
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 10))
                            .foregroundStyle(AppTheme.secondaryText)
                    }
                    .buttonStyle(.plain)
                    .help("复制代码")
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(AppTheme.sidebarBg)

                HairlineDivider()

                ScrollView(.horizontal, showsIndicators: false) {
                    Text(code)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(AppTheme.primaryText)
                        .textSelection(.enabled)
                        .padding(8)
                }
                .background(AppTheme.paperBg)
            }
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .stroke(AppTheme.border, lineWidth: 1)
            )
            .padding(.vertical, 2)

        case .divider:
            HairlineDivider()
                .padding(.vertical, 4)
        }
    }

    private func inlineMarkdownText(_ raw: String) -> Text {
        if let attr = try? AttributedString(
            markdown: raw,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return Text(attr)
        }
        return Text(raw)
    }

    private func parseBlocks(_ input: String) -> [Block] {
        let lines = input.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var blocks: [Block] = []
        var idCounter = 0

        var inCodeBlock = false
        var codeLang = ""
        var codeLines: [String] = []
        var paragraphLines: [String] = []

        func flushParagraph() {
            let joined = paragraphLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty {
                blocks.append(.paragraph(id: idCounter, text: joined))
                idCounter += 1
            }
            paragraphLines.removeAll()
        }

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                if inCodeBlock {
                    blocks.append(.codeBlock(id: idCounter, language: codeLang, code: codeLines.joined(separator: "\n")))
                    idCounter += 1
                    inCodeBlock = false
                    codeLang = ""
                    codeLines.removeAll()
                } else {
                    flushParagraph()
                    inCodeBlock = true
                    codeLang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                }
                continue
            }

            if inCodeBlock {
                codeLines.append(line)
                continue
            }

            if trimmed.isEmpty {
                flushParagraph()
                continue
            }

            if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                flushParagraph()
                blocks.append(.divider(id: idCounter))
                idCounter += 1
                continue
            }

            if trimmed.hasPrefix("### ") {
                flushParagraph()
                blocks.append(.heading(id: idCounter, level: 3, text: String(trimmed.dropFirst(4))))
                idCounter += 1
                continue
            }
            if trimmed.hasPrefix("## ") {
                flushParagraph()
                blocks.append(.heading(id: idCounter, level: 2, text: String(trimmed.dropFirst(3))))
                idCounter += 1
                continue
            }
            if trimmed.hasPrefix("# ") {
                flushParagraph()
                blocks.append(.heading(id: idCounter, level: 1, text: String(trimmed.dropFirst(2))))
                idCounter += 1
                continue
            }

            if trimmed.hasPrefix("> ") {
                flushParagraph()
                blocks.append(.quote(id: idCounter, text: String(trimmed.dropFirst(2))))
                idCounter += 1
                continue
            }

            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("• ") {
                flushParagraph()
                blocks.append(.bullet(id: idCounter, text: String(trimmed.dropFirst(2))))
                idCounter += 1
                continue
            }

            // Numbered list: e.g. "1. item"
            if let dotIdx = trimmed.firstIndex(of: "."),
               dotIdx > trimmed.startIndex,
               trimmed[trimmed.startIndex..<dotIdx].allSatisfy(\.isNumber) {
                let afterDot = trimmed.index(after: dotIdx)
                if afterDot < trimmed.endIndex, trimmed[afterDot] == " " {
                    flushParagraph()
                    let num = String(trimmed[trimmed.startIndex..<dotIdx])
                    let rest = String(trimmed[trimmed.index(after: afterDot)...])
                    blocks.append(.numbered(id: idCounter, number: num, text: rest))
                    idCounter += 1
                    continue
                }
            }

            paragraphLines.append(line)
        }

        if inCodeBlock && !codeLines.isEmpty {
            blocks.append(.codeBlock(id: idCounter, language: codeLang, code: codeLines.joined(separator: "\n")))
        } else {
            flushParagraph()
        }

        return blocks
    }
}
