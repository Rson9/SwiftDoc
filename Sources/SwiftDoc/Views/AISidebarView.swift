import SwiftUI

struct AISidebarView: View {
    @Bindable var store: WorkspaceStore
    @State private var inputText: String = ""
    @State private var hoveredMsgID: UUID?
    @State private var expandedToolIDs: Set<UUID> = []

    var body: some View {
        VStack(spacing: 0) {
            // Minimal header
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11.5))
                    .foregroundStyle(AppTheme.secondaryText)
                Text("AI")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppTheme.primaryText)

                Spacer()

                if !store.chatMessages.isEmpty {
                    EditorBarButton(systemImage: "trash", tooltip: L10n.t("Clear Chat", "清空对话")) {
                        store.chatMessages.removeAll()
                    }
                }

                Button {
                    store.showAISettings = true
                } label: {
                    HStack(spacing: 4) {
                        Text(store.aiConfig.model)
                            .font(.system(size: 11))
                            .foregroundStyle(AppTheme.secondaryText)
                            .lineLimit(1)
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 10.5))
                            .foregroundStyle(AppTheme.secondaryText)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(AppTheme.surfaceHover.opacity(0.6), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                .buttonStyle(.plain)
                .help(L10n.t("AI Settings", "模型配置"))
            }
            .padding(.horizontal, 12)
            .frame(height: 33)
            .background(AppTheme.sidebarBg)
            .zIndex(10)

            HairlineDivider()

            // Chat area (clean empty state when no messages)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(store.chatMessages) { msg in
                            messageRow(msg)
                                .id(msg.id)
                        }

                        if store.isAIWorking {
                            ProgressView()
                                .controlSize(.small)
                                .padding(.top, 2)
                        }
                    }
                    .padding(14)
                }
                .onChange(of: store.chatMessages.count) { _, _ in
                    if let last = store.chatMessages.last {
                        withAnimation(.easeOut(duration: 0.15)) {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }

            HairlineDivider()

            // Compact quick triggers + composer
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    quickLink(L10n.t("To PDF", "图转 PDF")) {
                        store.sendUserMessage(L10n.t(
                            "Merge all open images in the workspace into an A4 PDF with auto orientation.",
                            "请把当前工作区里的所有图片按 A4 自动方向合并转成一个 PDF"
                        ))
                    }
                    quickLink("OCR") {
                        store.sendUserMessage(L10n.t(
                            "Run OCR on the current document and summarize the key points.",
                            "请先对当前文档执行 OCR 提取文字，然后帮我总结核心要点"
                        ))
                    }
                    quickLink(L10n.t("To Word", "写 Word")) {
                        store.sendUserMessage(L10n.t(
                            "Extract the current document content, write a structured summary, and save it in a new DOCX.",
                            "请提取当前文档内容，整理成结构化摘要，并新建一个 DOCX 文档保存"
                        ))
                    }
                    quickLink(L10n.t("Print", "打印")) {
                        store.sendUserMessage(L10n.t(
                            "Print the currently selected document.",
                            "请帮我打印当前选中的文件"
                        ))
                    }
                    Spacer(minLength: 0)
                }

                HStack(alignment: .bottom, spacing: 6) {
                    TextField(L10n.t("Ask AI or run a command...", "输入指令..."), text: $inputText, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .foregroundStyle(AppTheme.primaryText)
                        .lineLimit(1...5)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 4)
                        .onSubmit {
                            submit()
                        }

                    if store.isAIWorking {
                        Button {
                            store.stopAIGeneration()
                        } label: {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 9.5))
                                .foregroundStyle(AppTheme.paperBg)
                                .frame(width: 22, height: 22)
                                .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .help("停止生成")
                    } else {
                        Button {
                            submit()
                        } label: {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(AppTheme.paperBg)
                                .frame(width: 22, height: 22)
                                .background(
                                    inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                        ? AppTheme.tertiaryText
                                        : AppTheme.accent,
                                    in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .padding(6)
                .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .stroke(AppTheme.border, lineWidth: 1)
                )
            }
            .padding(10)
            .background(AppTheme.sidebarBg)
        }
        .background(AppTheme.windowBg)
        .sheet(isPresented: $store.showAISettings) {
            AISettingsSheet(store: store)
        }
    }

    private func submit() {
        let text = inputText
        inputText = ""
        store.sendUserMessage(text)
    }

    private func quickLink(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.system(size: 11))
            .foregroundStyle(AppTheme.secondaryText)
            .disabled(store.isAIWorking)
    }

    @ViewBuilder
    private func messageRow(_ msg: ChatMessage) -> some View {
        switch msg.role {
        case .user:
            Text(msg.content)
                .font(.system(size: 12.5))
                .foregroundStyle(AppTheme.primaryText)
                .textSelection(.enabled)
                .padding(9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AppTheme.sidebarBg, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .stroke(AppTheme.border, lineWidth: 1)
                )

        case .assistant, .system:
            ZStack(alignment: .topTrailing) {
                MarkdownMessageView(text: msg.content)

                if hoveredMsgID == msg.id {
                    HStack(spacing: 4) {
                        Button {
                            store.insertTextIntoDocx(msg.content)
                        } label: {
                            Image(systemName: "doc.badge.plus")
                                .font(.system(size: 10))
                                .foregroundStyle(AppTheme.secondaryText)
                                .padding(4)
                                .background(AppTheme.sidebarBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .stroke(AppTheme.border, lineWidth: 0.8)
                                )
                        }
                        .buttonStyle(.plain)
                        .help("写入 DOCX")

                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(msg.content, forType: .string)
                            store.statusMessage = "已复制回复"
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 10))
                                .foregroundStyle(AppTheme.secondaryText)
                                .padding(4)
                                .background(AppTheme.sidebarBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .stroke(AppTheme.border, lineWidth: 0.8)
                                )
                        }
                        .buttonStyle(.plain)
                        .help("复制")
                    }
                }
            }
            .onHover { hovering in
                hoveredMsgID = hovering ? msg.id : (hoveredMsgID == msg.id ? nil : hoveredMsgID)
            }

        case .tool:
            let isExpanded = expandedToolIDs.contains(msg.id)
            let isLong = msg.content.count > 260 || msg.content.filter({ $0 == "\n" }).count > 8
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Image(systemName: "terminal")
                        .font(.system(size: 10))
                        .foregroundStyle(AppTheme.tertiaryText)
                    Text(msg.toolName ?? "tool")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(AppTheme.secondaryText)
                    Spacer()
                    Button {
                        store.insertTextIntoDocx(msg.content)
                    } label: {
                        Image(systemName: "doc.badge.plus")
                            .font(.system(size: 10))
                            .foregroundStyle(AppTheme.secondaryText)
                    }
                    .buttonStyle(.plain)
                    .help(L10n.t("Insert into DOCX", "写入 DOCX"))

                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(msg.content, forType: .string)
                        store.statusMessage = L10n.t("Copied", "已复制")
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 10))
                            .foregroundStyle(AppTheme.secondaryText)
                    }
                    .buttonStyle(.plain)
                    .help(L10n.t("Copy", "复制"))
                }

                Text(msg.content)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(AppTheme.secondaryText)
                    .textSelection(.enabled)
                    .lineLimit(isExpanded ? nil : 10)

                if isLong {
                    Button(isExpanded ? L10n.t("Collapse", "收起") : L10n.t("Show All (\(msg.content.count) chars)", "展开全部（共 \(msg.content.count) 字）")) {
                        if isExpanded {
                            expandedToolIDs.remove(msg.id)
                        } else {
                            expandedToolIDs.insert(msg.id)
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(AppTheme.primaryText)
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .stroke(AppTheme.border, lineWidth: 1)
            )
        }
    }
}

struct AISettingsSheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text(L10n.t("AI Settings", "AI 配置"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppTheme.primaryText)
                Spacer()
            }
            .padding(.horizontal, 16)
            .frame(height: 38)
            .background(AppTheme.sidebarBg)

            HairlineDivider()

            // Fields
            VStack(alignment: .leading, spacing: 14) {
                fieldRow(label: "Base URL") {
                    TextField("https://api.openai.com/v1", text: $store.aiConfig.baseURL)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5, design: .monospaced))
                }

                fieldRow(label: "API Key") {
                    SecureField("sk-...", text: $store.aiConfig.apiKey)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5, design: .monospaced))
                }

                fieldRow(label: "Model") {
                    TextField("gpt-4o-mini", text: $store.aiConfig.model)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5, design: .monospaced))
                }
            }
            .padding(16)
            .background(AppTheme.windowBg)

            HairlineDivider()

            // Footer
            HStack(spacing: 8) {
                Spacer()
                EditorBarButton(L10n.t("Cancel", "取消")) {
                    dismiss()
                }
                EditorBarButton(L10n.t("Save", "保存"), isPrimary: true) {
                    store.aiConfig.save()
                    dismiss()
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 42)
            .background(AppTheme.sidebarBg)
        }
        .frame(width: 400)
        .background(AppTheme.windowBg)
        .foregroundStyle(AppTheme.primaryText)
    }

    private func fieldRow<Content: View>(label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(AppTheme.secondaryText)
            content()
                .foregroundStyle(AppTheme.primaryText)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(AppTheme.border, lineWidth: 1)
                )
        }
    }
}
