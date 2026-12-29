import SwiftUI

struct PaletteCommand: Identifiable {
    let id: String
    let title: String
    let category: String
    let icon: String
    let shortcut: String?
    let action: () -> Void
}

struct CommandPaletteView: View {
    @Bindable var store: WorkspaceStore
    @Binding var isPresented: Bool

    @State private var query: String = ""
    @State private var selectedIndex: Int = 0
    @FocusState private var isSearchFocused: Bool

    private var allCommands: [PaletteCommand] {
        var list: [PaletteCommand] = [
            PaletteCommand(id: "open", title: L10n.t("Open File", "打开文件"), category: L10n.t("File", "文件"), icon: "folder", shortcut: "⌘O") {
                store.openFilePanel()
            },
            PaletteCommand(id: "new_docx", title: L10n.t("New Word Document", "新建 Word 文档"), category: L10n.t("File", "文件"), icon: "doc.badge.plus", shortcut: "⌘N") {
                _ = store.createNewDocx()
            },
            PaletteCommand(id: "paste_img", title: L10n.t("Paste Image from Clipboard", "粘贴剪贴板图片"), category: L10n.t("File", "文件"), icon: "doc.on.clipboard", shortcut: "⇧⌘V") {
                _ = store.pasteImageFromClipboard()
            }
        ]

        if let doc = store.selectedDocument {
            list.append(PaletteCommand(id: "save", title: L10n.t("Save Current Document", "保存当前文档"), category: L10n.t("File", "文件"), icon: "square.and.arrow.down", shortcut: "⌘S") {
                _ = store.saveCurrentDocument()
            })
            list.append(PaletteCommand(id: "save_as", title: L10n.t("Save As...", "另存为..."), category: L10n.t("File", "文件"), icon: "square.and.arrow.down.on.square", shortcut: "⇧⌘S") {
                _ = store.saveCurrentDocumentAs()
            })
            list.append(PaletteCommand(id: "share", title: L10n.t("Share Current Document...", "分享当前文档..."), category: L10n.t("File", "文件"), icon: "square.and.arrow.up", shortcut: nil) {
                store.presentSystemShareSheet(for: doc)
            })
            list.append(PaletteCommand(id: "print", title: L10n.t("Print Current Document", "打印当前文档"), category: L10n.t("File", "文件"), icon: "printer", shortcut: "⌘P") {
                store.printCurrentDocument()
            })
            list.append(PaletteCommand(id: "close", title: L10n.t("Close Current Document", "关闭当前文档"), category: L10n.t("File", "文件"), icon: "xmark", shortcut: "⌘W") {
                store.closeSelectedDocument()
            })

            switch doc.kind {
            case .image:
                list.append(PaletteCommand(id: "img_rot_r", title: L10n.t("Rotate Clockwise 90°", "顺时针旋转 90°"), category: L10n.t("Image", "图片"), icon: "rotate.right", shortcut: nil) {
                    store.rotateSelectedImage(by: 90)
                })
                list.append(PaletteCommand(id: "img_rot_l", title: L10n.t("Rotate Counterclockwise 90°", "逆时针旋转 90°"), category: L10n.t("Image", "图片"), icon: "rotate.left", shortcut: nil) {
                    store.rotateSelectedImage(by: -90)
                })
                list.append(PaletteCommand(id: "img_flip", title: L10n.t("Flip Horizontal", "水平翻转图片"), category: L10n.t("Image", "图片"), icon: "arrow.left.and.right.righttriangle.left.righttriangle.right", shortcut: nil) {
                    store.flipSelectedImage(horizontal: true)
                })
                list.append(PaletteCommand(id: "img_copy", title: L10n.t("Copy Image to Clipboard", "复制图片到剪贴板"), category: L10n.t("Image", "图片"), icon: "doc.on.doc", shortcut: nil) {
                    store.copySelectedImageToClipboard()
                })
                list.append(PaletteCommand(id: "img_pdf", title: L10n.t("Convert Image to PDF", "此图转为 PDF"), category: L10n.t("Image", "图片"), icon: "doc.richtext", shortcut: nil) {
                    store.convertImagesToPDFWithSavePanel(imageIDs: [doc.id])
                })
                list.append(PaletteCommand(id: "img_ocr", title: L10n.t("Offline OCR (Vision)", "离线 OCR 识别图片文字"), category: "AI", icon: "text.viewfinder", shortcut: nil) {
                    Task {
                        let text = await store.runOCROnSelectedDocument()
                        store.chatMessages.append(ChatMessage(role: .tool, content: text, toolName: "OCR"))
                    }
                })

            case .pdf:
                list.append(PaletteCommand(id: "pdf_word", title: L10n.t("Convert PDF to Word (DOCX)", "PDF 转为 Word (DOCX)"), category: "PDF", icon: "doc.text", shortcut: nil) {
                    Task { await store.convertSelectedPDFToDocx() }
                })
                list.append(PaletteCommand(id: "pdf_png", title: L10n.t("Export PDF as PNG Images", "PDF 导出为 PNG 图片"), category: "PDF", icon: "photo.stack", shortcut: nil) {
                    store.exportSelectedPDFToImages()
                })
                list.append(PaletteCommand(id: "pdf_ocr", title: L10n.t("Extract Text / Offline OCR", "PDF 提取全文 / 离线 OCR"), category: "AI", icon: "text.viewfinder", shortcut: nil) {
                    Task {
                        let text = await store.runOCROnSelectedDocument()
                        store.chatMessages.append(ChatMessage(role: .tool, content: text, toolName: "OCR"))
                    }
                })
                list.append(PaletteCommand(id: "pdf_sum", title: L10n.t("AI Summarize Current PDF", "AI 总结当前 PDF"), category: "AI", icon: "sparkles", shortcut: nil) {
                    store.sendUserMessage(L10n.t("Extract text from the current PDF and summarize key points.", "请先提取当前 PDF 的文字内容，然后帮我总结核心要点"))
                })

            case .docx:
                list.append(PaletteCommand(id: "docx_pdf", title: L10n.t("Export Word as PDF", "Word 导出为 PDF"), category: "Word", icon: "doc.richtext", shortcut: nil) {
                    store.exportSelectedDocxToPDF()
                })
            }
        }

        if !store.imageDocuments.isEmpty {
            list.append(PaletteCommand(id: "batch_img_pdf", title: L10n.t("Batch Images to PDF (\(store.imageDocuments.count))", "批量图片转 PDF (\(store.imageDocuments.count) 张)"), category: L10n.t("Batch", "批量"), icon: "doc.richtext", shortcut: nil) {
                store.showImageToPDFSheet = true
            })
        }

        if store.pdfDocuments.count >= 2 {
            list.append(PaletteCommand(id: "merge_pdfs", title: L10n.t("Merge All Open PDFs (\(store.pdfDocuments.count))", "合并所有已打开 PDF (\(store.pdfDocuments.count) 份)"), category: L10n.t("Batch", "批量"), icon: "doc.on.doc", shortcut: nil) {
                store.mergeAllPDFsWithSavePanel()
            })
        }

        list.append(PaletteCommand(id: "ai_config", title: L10n.t("AI Model & API Key Settings", "AI 模型与 API Key 配置"), category: L10n.t("Settings", "设置"), icon: "slider.horizontal.3", shortcut: nil) {
            store.showAISettings = true
        })

        for doc in store.documents where doc.id != store.selectedDocumentID {
            list.append(PaletteCommand(id: "switch_\(doc.id.uuidString)", title: L10n.t("Switch to: \(doc.name)", "切换到：\(doc.name)"), category: L10n.t("Switch", "切换"), icon: AppTheme.iconName(for: doc.kind), shortcut: nil) {
                store.selectedDocumentID = doc.id
                store.imageZoom = 1.0
            })
        }

        return list
    }

    private var filteredCommands: [PaletteCommand] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return allCommands }
        return allCommands.filter {
            $0.title.localizedCaseInsensitiveContains(q) ||
            $0.category.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.18)
                .ignoresSafeArea()
                .onTapGesture {
                    isPresented = false
                }

            VStack(spacing: 0) {
                // Search Input
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13))
                        .foregroundStyle(AppTheme.secondaryText)
                    TextField(L10n.t("Type a command or filename...", "输入命令或文件名..."), text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13.5))
                        .foregroundStyle(AppTheme.primaryText)
                        .focused($isSearchFocused)
                        .onSubmit {
                            runSelected()
                        }
                    Text("ESC")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(AppTheme.tertiaryText)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(AppTheme.sidebarBg, in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(AppTheme.paperBg)

                HairlineDivider()

                // Filtered Command List
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(filteredCommands.enumerated()), id: \.element.id) { idx, cmd in
                            let isSelected = idx == selectedIndex
                            HStack(spacing: 10) {
                                Image(systemName: cmd.icon)
                                    .font(.system(size: 12))
                                    .foregroundStyle(isSelected ? AppTheme.primaryText : AppTheme.secondaryText)
                                    .frame(width: 18)

                                Text(cmd.title)
                                    .font(.system(size: 12.5, weight: isSelected ? .medium : .regular))
                                    .foregroundStyle(AppTheme.primaryText)
                                    .lineLimit(1)

                                Spacer()

                                Text(cmd.category)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(AppTheme.tertiaryText)

                                if let shortcut = cmd.shortcut {
                                    Text(shortcut)
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(AppTheme.secondaryText)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(AppTheme.sidebarBg, in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(
                                isSelected ? AppTheme.activeSelection : Color.clear,
                                in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                            )
                            .contentShape(Rectangle())
                            .onTapGesture {
                                isPresented = false
                                cmd.action()
                            }
                        }
                    }
                    .padding(6)
                }
                .frame(maxHeight: 320)
                .background(AppTheme.windowBg)
            }
            .frame(width: 460)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(AppTheme.border, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.18), radius: 20, y: 8)
            .padding(.top, 72)
        }
        .onAppear {
            isSearchFocused = true
            selectedIndex = 0
        }
        .onChange(of: query) { _, _ in
            selectedIndex = 0
        }
        .onKeyPress(.upArrow) {
            guard !filteredCommands.isEmpty else { return .ignored }
            selectedIndex = (selectedIndex - 1 + filteredCommands.count) % filteredCommands.count
            return .handled
        }
        .onKeyPress(.downArrow) {
            guard !filteredCommands.isEmpty else { return .ignored }
            selectedIndex = (selectedIndex + 1) % filteredCommands.count
            return .handled
        }
        .onKeyPress(.escape) {
            isPresented = false
            return .handled
        }
    }

    private func runSelected() {
        guard selectedIndex >= 0 && selectedIndex < filteredCommands.count else { return }
        let cmd = filteredCommands[selectedIndex]
        isPresented = false
        cmd.action()
    }
}
