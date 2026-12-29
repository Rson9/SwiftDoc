<p align="center">
  <img src="Sources/SwiftDoc/Resources/AppIcon.png" width="128" height="128" alt="SwiftDoc Icon" />
</p>

<h1 align="center">SwiftDoc</h1>

<p align="center">
  100% 原生 Swift 打造的 macOS 轻量办公与 AI 文档工作台<br/>
  看图 · 批量图转 PDF · PDF 处理 · DOCX 编辑 · 原生打印 · 离线 OCR · 可执行操作的 AI 助手
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Platform-macOS%2014%2B-2B2924?style=flat-square" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.0" />
  <img src="https://img.shields.io/badge/Dependencies-Zero-3A7D44?style=flat-square" alt="Zero Dependencies" />
  <img src="https://img.shields.io/badge/License-MIT-555555?style=flat-square" alt="MIT License" />
</p>

---

## 为什么做 SwiftDoc？

日常在 macOS 上处理文档与图片时，传统办公套件（如 WPS）往往存在广告多、看图体验割裂、图片转 PDF / PDF 转 Word / 水印加密等基础功能频繁收费、AI 无法真正操作本地文件等痛点。

**SwiftDoc** 坚持 **100% 原生 Swift（SwiftUI + AppKit）且零第三方依赖**，直接利用 Apple 原生框架（`PDFKit`、`Vision`、`CoreGraphics`、`ImageIO`、`NSTextView`、`NSSharingServicePicker`），以克制的**暖米白纸感单文档界面**，将日常最高频的办公能力与真正能调用工具的 AI 融为一体。

---

## 核心特性

### 1. 极速看图与轻量编辑
* 支持 PNG / JPG / HEIC / WebP / TIFF / GIF / BMP 等常见格式，支持直接 **`⇧⌘V` 粘贴剪贴板截图**。
* **手型拖拽平移**、触控板双指捏合缩放、`⌘ + 滚轮` 缩放、双击切换 200% / 适应窗口、方向键 `←` / `→` 切图。
* **非破坏性内存编辑**：支持旋转、水平翻转、交互式拖框裁剪、等比调整尺寸，带 **20 步撤销 / 重做（`⌘Z` / `⇧⌘Z`）**，按 `⌘S` 才安全落盘，不误改原图。
* **批量图片转 PDF**：支持勾选图片、调整合并顺序、配置纸张（A4 / Letter / 适应原图）、方向、页边距与压缩画质。

### 2. PDF 阅读与实用工具（零会员限制）
* 原生 `PDFKit` 渲染，支持**文本选择 / 手型拖拽切换**、缩放、可折叠页面缩略图、`⌘F` 页内搜索高亮与页码直跳。
* **内存无损页面编辑（支持撤销 / 重做）**：旋转当前页、删除当前页、划词添加原生高亮批注、添加斜向文字水印。
* **进阶导出与安全**：提取指定页码（如 `1-3, 5`）、合并多份 PDF、导出高清 PNG 图片、**一键 PDF 转 Word（DOCX）**（扫描页自动走 Apple Vision 离线 OCR）、设置打开密码加密导出 PDF。

### 3. DOCX 富文本编辑
* 居中暖白纸张画布，支持段落样式（正文 / 标题 1~3）、字号、加粗/斜体/下划线、对齐、无序列表、插入图片、原生 `⌘F` 查找替换条与一键导出 PDF。
* **统一草稿与保存流**：新建文档与剪贴板截图均为内存草稿，首次 `⌘S` 才选择路径落盘；`⇧⌘S` 另存为支持在系统面板底部直接切换导出格式；关闭或退出时具备未保存保护。

### 4. 本地离线 OCR & 真·可操作文档的 AI 助手
* **免费离线 OCR**：内置 Apple `Vision` 框架中英文高精度文字识别，跑在本地神经网络引擎，断网可用。
* **OpenAI 兼容接口（BYOK / 本地 Ollama）**：支持实时 **SSE 流式输出**、随时停止生成、原生 Markdown 渲染（含代码块一键复制）与一键写入 DOCX。
* **Function Calling 工具调用**：AI 不只是聊天框，可以直接操作你的工作区文件：

| 工具名 | 能力说明 |
| :--- | :--- |
| `ocr_current_document` | 对当前图片或 PDF 执行本地 Vision 离线文字识别 |
| `images_to_pdf` | 将当前打开的图片按指定纸张与方向合并转换为 PDF |
| `rotate_current_image` | 旋转当前正在查看的图片 |
| `print_current_document` | 呼出 macOS 原生系统打印面板 |
| `read_current_docx` / `write_docx` | 读取、追加、改写或新建 DOCX 文档 |
| `export_docx_to_pdf` | 将当前 DOCX 导出为 PDF |
| `pdf_to_docx` | 将当前 PDF（含扫描件）提取文字并转为 DOCX 草稿 |
| `merge_pdfs` / `extract_pdf_pages` / `delete_pdf_pages` | 合并 PDF、提取指定页码、删除指定页码 |

### 5. macOS 原生工作流体验
* **单文档专注视图 + 居中多文件切换器**：抛弃杂乱的多标签页，顶部居中显示当前文档与 `当前/总数`，点击展开带缩略图的多文件管理浮层。
* **全局命令面板（`⌘K`）**：一键搜索并执行所有工具命令或快速切换文件。
* **系统集成**：原生 `NSPrintOperation` 打印、原生 `NSSharingServicePicker` 分享（AirDrop / 微信 / 邮件等，草稿自动快照）、历史文档记录、支持拖入窗口或拖到 Dock 图标打开。

---

## 环境要求

* **macOS 14.0+**（Apple Silicon / Intel 均可）
* **Xcode 16+** 或 **Swift 6.0+** 工具链

---

## 快速开始

### 方式一：使用内置脚本启动（推荐）

使用 `run.sh` 会自动增量编译并组装本地 `.build/SwiftDoc.app`（包含完整的中文系统面板配置与 App 图标）：

```bash
git clone git@github.com:Rson9/SwiftDoc.git
cd SwiftDoc
./run.sh
```

### 方式二：使用 SwiftPM 或 Xcode

```bash
swift build
swift run
```

或者直接用 Xcode 打开 `Package.swift` 进行调试与运行。

---

## 常用快捷键

| 快捷键 | 功能 |
| :--- | :--- |
| `⌘K` | 打开全局命令面板 |
| `⌘O` / `⌘N` | 打开文件 / 新建 Word 草稿 |
| `⇧⌘V` | 粘贴剪贴板图片到工作区 |
| `⌘S` / `⇧⌘S` | 保存 / 另存为（支持切换导出格式） |
| `⌘P` | macOS 原生打印 |
| `⌘W` | 关闭当前文档（带未保存提醒） |
| `⌘Z` / `⇧⌘Z` | 撤销 / 重做（图片、PDF、DOCX 全支持） |
| `⌘+` / `⌘-` / `⌘0` | 放大 / 缩小 / 适应窗口 |
| `⌘F` | PDF 页内搜索 / DOCX 查找替换 |
| `⌘[` / `⌘]` | 切换上一份 / 下一份文档 |
| `⌥⌘S` | 切换左侧文件栏 |

---

## 项目结构

```text
SwiftDoc/
├── Package.swift                        # SwiftPM 配置（零外部依赖）
├── Info.plist                           # macOS 应用元信息与中文本地化声明
├── run.sh                               # 本地增量构建与 .app 启动脚本
├── Assets/
│   └── AppIcon.icns                     # macOS 全尺寸应用图标包
└── Sources/SwiftDoc/
    ├── SwiftDocApp.swift                # 应用入口、菜单栏快捷键、Dock 打开与退出保护
    ├── Models/
    │   └── DocumentModels.swift         # 文档、历史记录、PDF 导出与 AI 配置模型
    ├── Store/
    │   └── WorkspaceStore.swift         # 核心工作区状态、统一保存流与 AI 工具执行器
    ├── Services/
    │   ├── PDFAndImageService.swift     # 图片/PDF 转换、裁剪、水印、加密、合并与 DOCX 读写
    │   ├── OCRService.swift             # Apple Vision 本地离线 OCR 服务
    │   ├── PrintService.swift           # macOS 原生 NSPrintOperation 打印服务
    │   └── AIService.swift              # OpenAI 兼容 SSE 流式客户端与工具定义
    ├── Views/
    │   ├── Theme.swift                  # 暖米白纸感配色、工具栏按钮、浮动提示与原生分享按钮
    │   ├── ContentView.swift            # 主窗口、居中多文件切换器、空白启动页与历史列表
    │   ├── ImageViewerView.swift        # 看图画布、手型拖拽、缩放与交互式裁剪
    │   ├── PDFViewerView.swift          # PDF 阅读、缩略图、搜索、高亮、水印与加密
    │   ├── DocxEditorView.swift         # 暖白纸张 DOCX 富文本编辑器
    │   ├── AISidebarView.swift          # AI 侧边栏与配置弹窗
    │   ├── MarkdownMessageView.swift    # 纯 Swift 轻量 Markdown 渲染器
    │   ├── ImageToPDFSheet.swift        # 批量图片勾选、排序与转 PDF 弹窗
    │   └── CommandPaletteView.swift     # 全局 ⌘K 命令面板
    └── Resources/
        ├── AppIcon.png
        └── zh-Hans.lproj/Localizable.strings
```

---

## 路线图

- [x] 看图（手型拖拽、缩放、旋转、翻转、裁剪、尺寸调整、撤销/重做）
- [x] 批量图片转 PDF（排序、勾选、纸张与画质控制）
- [x] PDF 阅读、搜索、高亮批注、页码操作、水印、加密、导出 PNG、转 Word
- [x] DOCX 富文本编辑、导出 PDF、统一保存/另存为与防误关保护
- [x] 本地 Apple Vision OCR + 流式 AI 助手 + Function Calling 工具调用
- [x] macOS 原生打印、系统分享、历史记录与全局 `⌘K` 命令面板
- [ ] 一键打包签名 Release `.dmg` 与系统文件类型默认关联
- [ ] 轻量原生 PPT 演示文稿生成与预览
- [ ] 更多本地模型（MLX / Ollama）快捷集成

---

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。
