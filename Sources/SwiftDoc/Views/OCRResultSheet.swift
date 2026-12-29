import SwiftUI
import AppKit
import SwiftDocCore

struct OCRResultSheet: View {
    let title: String
    let text: String
    let onInsertDocx: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppTheme.primaryText)
                Spacer()
                Text(L10n.t("\(text.count) chars", "\(text.count) 字"))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(AppTheme.secondaryText)
            }
            .padding(.horizontal, 16)
            .frame(height: 38)
            .background(AppTheme.sidebarBg)

            HairlineDivider()

            ScrollView {
                Text(text)
                    .font(.system(size: 12.5))
                    .foregroundStyle(AppTheme.primaryText)
                    .lineSpacing(4)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
            }
            .frame(minHeight: 260, maxHeight: 440)
            .background(AppTheme.paperBg)

            HairlineDivider()

            HStack(spacing: 8) {
                EditorBarButton(L10n.t("Open as Word", "转为 Word"), systemImage: "doc.text") {
                    dismiss()
                    onInsertDocx(text)
                }
                Spacer()
                EditorBarButton(L10n.t("Copy", "复制"), systemImage: "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                }
                EditorBarButton(L10n.t("Done", "完成"), isPrimary: true) {
                    dismiss()
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 42)
            .background(AppTheme.sidebarBg)
        }
        .frame(width: 540)
        .background(AppTheme.windowBg)
        .foregroundStyle(AppTheme.primaryText)
    }
}
