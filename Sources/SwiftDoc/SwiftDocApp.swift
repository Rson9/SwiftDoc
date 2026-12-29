import SwiftUI
import AppKit
import SwiftDocCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var store: WorkspaceStore? {
        didSet {
            if let store, !pendingOpenURLs.isEmpty {
                let urls = pendingOpenURLs
                pendingOpenURLs.removeAll()
                store.addFiles(urls: urls)
            }
        }
    }
    private var pendingOpenURLs: [URL] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        if let icnsURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let iconImage = NSImage(contentsOf: icnsURL) {
            NSApp.applicationIconImage = iconImage
        } else if let iconURL = Bundle.module.url(forResource: "AppIcon", withExtension: "png"),
                  let iconImage = NSImage(contentsOf: iconURL) {
            NSApp.applicationIconImage = iconImage
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if let store {
            store.addFiles(urls: urls)
        } else {
            pendingOpenURLs.append(contentsOf: urls)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let store else { return .terminateNow }
        return store.confirmQuitIfNeeded() ? .terminateNow : .terminateCancel
    }
}

@main
struct SwiftDocApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @State private var store = WorkspaceStore()

    var body: some Scene {
        let _ = L10n.shared.language
        return WindowGroup("SwiftDoc") {
            ContentView(store: store)
                .frame(minWidth: 1060, minHeight: 680)
                .ignoresSafeArea(.all, edges: .top)
                .preferredColorScheme(.light)
                .onAppear {
                    appDelegate.store = store
                }
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(L10n.t("New Word Document", "新建 Word 文档")) {
                    _ = store.createNewDocx()
                }
                .keyboardShortcut("n", modifiers: .command)

                Button(L10n.t("Open...", "打开文件...")) {
                    store.openFilePanel()
                }
                .keyboardShortcut("o", modifiers: .command)

                Menu(L10n.t("Open Recent", "最近打开")) {
                    if store.recentDocuments.isEmpty {
                        Text(L10n.t("No Recent Files", "无历史记录"))
                    } else {
                        ForEach(store.recentDocuments) { recent in
                            Button(recent.name) {
                                store.openRecent(recent)
                            }
                        }
                        Divider()
                        Button(L10n.t("Clear History", "清空历史记录")) {
                            store.clearRecentDocuments()
                        }
                    }
                }

                Button(L10n.t("Paste Image from Clipboard", "粘贴剪贴板图片")) {
                    _ = store.pasteImageFromClipboard()
                }
                .keyboardShortcut("v", modifiers: [.command, .shift])

                Divider()

                Button(L10n.t("Close", "关闭")) {
                    if store.activeTool != nil {
                        store.activeTool = nil
                    } else {
                        store.closeSelectedDocument()
                    }
                }
                .keyboardShortcut("w", modifiers: .command)
                .disabled(store.selectedDocument == nil && store.activeTool == nil)
            }

            CommandGroup(replacing: .saveItem) {
                Button(L10n.t("Save", "保存")) {
                    _ = store.saveCurrentDocument()
                }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(store.selectedDocument == nil)

                Button(L10n.t("Save As...", "另存为...")) {
                    _ = store.saveCurrentDocumentAs()
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(store.selectedDocument == nil)
            }

            CommandGroup(replacing: .printItem) {
                Button(L10n.t("Print...", "打印...")) {
                    store.printCurrentDocument()
                }
                .keyboardShortcut("p", modifiers: .command)
                .disabled(store.selectedDocument == nil)
            }

            CommandMenu(L10n.t("Document", "文档")) {
                Button(L10n.t("Command Palette...", "命令面板...")) {
                    store.showCommandPalette.toggle()
                }
                .keyboardShortcut("k", modifiers: .command)

                Divider()

                Button(L10n.t("Previous Document", "上一份文档")) {
                    store.selectNextDocument(offset: -1)
                }
                .keyboardShortcut("[", modifiers: .command)

                Button(L10n.t("Next Document", "下一份文档")) {
                    store.selectNextDocument(offset: 1)
                }
                .keyboardShortcut("]", modifiers: .command)

                Divider()

                Button(L10n.t("Images to PDF...", "图片转 PDF...")) {
                    store.showImageToPDFSheet = true
                }

                Button(L10n.t("Merge PDFs...", "合并 PDF...")) {
                    store.mergeAllPDFsWithSavePanel()
                }

                Button(L10n.t("PDF to Word...", "PDF 转 Word...")) {
                    store.runPDFToWordTool()
                }

                Button(L10n.t("Word to PDF...", "Word 转 PDF...")) {
                    store.runWordToPDFTool()
                }

                Button(L10n.t("Compress PDF / Image...", "压缩 PDF / 图片...")) {
                    store.showCompressSheet = true
                }

                Divider()

                Menu(L10n.t("Language", "语言 / Language")) {
                    ForEach(AppLanguage.allCases) { lang in
                        Button {
                            L10n.shared.language = lang
                        } label: {
                            HStack {
                                Text(lang.displayName)
                                if L10n.shared.language == lang {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
