import SwiftUI
import AppKit
import SwiftDocCore

struct OCRResultSheet: View {
    let title: String
    let text: String
    let onInsertDocx: (String) -> Void
    let onDismiss: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.20)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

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
                .frame(minHeight: 240, maxHeight: 420)
                .background(AppTheme.paperBg)

                HairlineDivider()

                HStack(spacing: 8) {
                    EditorBarButton(L10n.t("Open as Word", "转为 Word"), systemImage: "doc.text") {
                        onDismiss()
                        onInsertDocx(text)
                    }
                    Spacer()
                    EditorBarButton(L10n.t("Copy", "复制"), systemImage: "doc.on.doc") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(text, forType: .string)
                    }
                    EditorBarButton(L10n.t("Done", "完成"), isPrimary: true) {
                        onDismiss()
                    }
                }
                .padding(.horizontal, 16)
                .frame(height: 42)
                .background(AppTheme.sidebarBg)
            }
            .frame(width: 540)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(AppTheme.border, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.18), radius: 20, y: 8)
        }
        .onKeyPress(.escape) {
            onDismiss()
            return .handled
        }
    }
}
