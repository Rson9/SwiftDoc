import SwiftUI
import AppKit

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

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let store else { return .terminateNow }
        return store.confirmQuitIfNeeded() ? .terminateNow : .terminateCancel
    }
}

@main
struct SwiftDocApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @State private var store = WorkspaceStore()

    init() {
        // Ensure out-of-process macOS panels (NSOpenPanel/NSSavePanel) inherit Chinese when launched via `swift run`
        if let firstLang = Locale.preferredLanguages.first, firstLang.hasPrefix("zh") {
            UserDefaults.standard.set([firstLang], forKey: "AppleLanguages")
        }
    }

    var body: some Scene {
        WindowGroup("SwiftDoc") {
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
                Button("新建 DOCX 文档") {
                    _ = store.createNewDocx()
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("打开文件...") {
                    store.openFilePanel()
                }
                .keyboardShortcut("o", modifiers: .command)

                Menu("最近打开") {
                    if store.recentDocuments.isEmpty {
                        Text("无历史记录")
                    } else {
                        ForEach(store.recentDocuments) { recent in
                            Button(recent.name) {
                                store.openRecent(recent)
                            }
                        }
                        Divider()
                        Button("清空历史记录") {
                            store.clearRecentDocuments()
                        }
                    }
                }

                Button("粘贴剪贴板图片") {
                    _ = store.pasteImageFromClipboard()
                }
                .keyboardShortcut("v", modifiers: [.command, .shift])

                Divider()

                Button("关闭文档") {
                    store.closeSelectedDocument()
                }
                .keyboardShortcut("w", modifiers: .command)
                .disabled(store.selectedDocument == nil)
            }

            CommandGroup(replacing: .saveItem) {
                Button("保存") {
                    _ = store.saveCurrentDocument()
                }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(store.selectedDocument == nil)

                Button("另存为...") {
                    _ = store.saveCurrentDocumentAs()
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(store.selectedDocument == nil)
            }

            CommandGroup(replacing: .printItem) {
                Button("打印...") {
                    store.printCurrentDocument()
                }
                .keyboardShortcut("p", modifiers: .command)
                .disabled(store.selectedDocument == nil)
            }

            CommandMenu("文档") {
                Button("命令面板...") {
                    store.showCommandPalette.toggle()
                }
                .keyboardShortcut("k", modifiers: .command)

                Divider()

                Button("上一份文档") {
                    store.selectNextDocument(offset: -1)
                }
                .keyboardShortcut("[", modifiers: .command)

                Button("下一份文档") {
                    store.selectNextDocument(offset: 1)
                }
                .keyboardShortcut("]", modifiers: .command)

                Divider()

                Button("批量图片转 PDF...") {
                    store.showImageToPDFSheet = true
                }
                .disabled(store.imageDocuments.isEmpty)

                Button("合并所有 PDF...") {
                    store.mergeAllPDFsWithSavePanel()
                }
                .disabled(store.pdfDocuments.count < 2)
            }
        }
    }
}
