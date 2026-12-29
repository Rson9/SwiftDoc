<p align="center">
  <img src="Sources/SwiftDoc/Resources/AppIcon.png" width="128" height="128" alt="SwiftDoc Icon" />
</p>

<h1 align="center">SwiftDoc</h1>

<p align="center">
  macOS 文档与图片处理工具<br/>
  看图 · 图片转 PDF · PDF 处理 · Word (DOCX) · 打印 · 离线 OCR · AI 助手
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Platform-macOS%2014%2B-2B2924?style=flat-square" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.0" />
  <img src="https://img.shields.io/badge/Dependencies-Zero-3A7D44?style=flat-square" alt="Zero Dependencies" />
  <img src="https://img.shields.io/badge/License-MIT-555555?style=flat-square" alt="MIT License" />
</p>

---

## 简介

**SwiftDoc** 是一款面向 macOS 的文档与图片处理工具，基于系统原生框架开发、无第三方依赖。提供图片预览与编辑、批量图片转 PDF、PDF 阅读与页面管理、DOCX 富文本编辑、系统打印与分享、本地离线 OCR 以及支持工具调用的 AI 助手。

---

## 功能概览

### 1. 图片预览与编辑
* 支持 PNG / JPG / HEIC / WebP / TIFF / GIF / BMP 等常见图片格式，支持 `⇧⌘V` 直接粘贴剪贴板图片。
* 支持手型拖拽平移、双指捏合缩放、`⌘ + 滚轮` 缩放、双击切换 200% / 适应窗口，以及方向键 `←` / `→` 切换文件。
* 内存非破坏性编辑：支持旋转、水平翻转、框选裁剪、等比调整尺寸，提供 20 步撤销 / 重做（`⌘Z` / `⇧⌘Z`），按 `⌘S` 后原子写回磁盘。
* 批量图片转 PDF：支持勾选参与合并的图片、调整顺序，并自定义纸张尺寸（A4 / Letter / 适应原图）、方向、边距与画质。

### 2. PDF 阅读与处理
* 基于 `PDFKit` 渲染，支持文本选择 / 手型拖拽切换、缩放、可折叠缩略图栏、`⌘F` 页内搜索高亮及点击页码跳转。
* 内存页面编辑（支持撤销 / 重做）：旋转当前页、删除当前页、划词添加高亮批注、添加斜向文字水印。
* 导出与安全：按页码范围提取页面（如 `1-3, 5`）、合并多份 PDF、逐页导出 PNG 图片、提取文字（扫描页自动 OCR）转为 DOCX 草稿、设置打开密码加密导出 PDF。

### 3. DOCX 文档编辑
* 居中纸张式富文本编辑，支持段落样式（正文 / 标题 1~3）、字号、加粗 / 斜体 / 下划线、对齐方式、无序列表、插入图片、`⌘F` 查找替换与导出 PDF。
* 统一的草稿与保存机制：新建文档和粘贴的剪贴板图片先保留在内存中，首次 `⌘S` 时选择路径落盘；`⇧⌘S` 另存为支持在系统面板底部切换格式；关闭或退出时对未保存更改进行确认。

### 4. 离线 OCR 与 AI 助手
* 内置 Apple `Vision` 框架进行本地中英文文字识别，无需联网即可提取图片与扫描版 PDF 文本。
* 兼容 OpenAI API 格式（支持各类云端接口及本地 Ollama），支持 SSE 流式输出、随时停止生成、Markdown 渲染、代码块复制以及将回复一键写入 DOCX。
* 支持 Function Calling，可直接通过自然语言调用以下内置操作：

| 工具 | 说明 |
| :--- | :--- |
| `ocr_current_document` | 对当前图片或 PDF 执行本地 Vision 文字识别 |
| `images_to_pdf` | 将当前打开的图片按指定参数合并导出为 PDF |
| `rotate_current_image` | 旋转当前查看的图片 |
| `print_current_document` | 调用 macOS 系统打印面板打印当前文档 |
| `read_current_docx` / `write_docx` | 读取、追加、改写或新建 DOCX 文档 |
| `export_docx_to_pdf` | 将当前 DOCX 导出为 PDF |
| `pdf_to_docx` | 提取当前 PDF 文字（含扫描页 OCR）并生成 DOCX 草稿 |
| `merge_pdfs` / `extract_pdf_pages` / `delete_pdf_pages` | 合并 PDF、提取指定页码、删除指定页码 |

### 5. 工作区与系统集成
* 单文档视图配合顶部居中文件切换器，点击可展开带缩略图的多文件管理列表；工具栏保留高频动作，低频工具收纳至 `⋯` 分组菜单。
* 全局命令面板（`⌘K`）：支持按名称快速检索并执行命令或切换已打开文件。
* 集成 macOS 系统打印（`NSPrintOperation`）、系统分享菜单（`NSSharingServicePicker`，未保存草稿自动生成快照）、历史打开记录，以及拖入窗口或拖至 Dock 图标打开文件。

---

## 环境要求

* macOS 14.0+
* Xcode 16+ 或 Swift 6.0+

---

## 下载安装

前往 [GitHub Releases](https://github.com/Rson9/SwiftDoc/releases) 下载最新版本的 `.dmg`（或 `.zip`）安装包：

1. 双击打开 `SwiftDoc-x.y.z-macos-arm64.dmg`，将 `SwiftDoc.app` 拖入 `Applications`。
2. 当前构建采用本地 ad-hoc 签名（未经过 Apple 公证），首次打开如提示「已损坏」或无法验证开发者，在终端执行一次即可：

```bash
xattr -cr /Applications/SwiftDoc.app
```

---

## 本地开发与构建

### 开发运行

`run.sh` 会执行增量编译并组装本地 `.build/SwiftDoc.app`（包含完整中文面板配置与应用图标）：

```bash
git clone git@github.com:Rson9/SwiftDoc.git
cd SwiftDoc
./run.sh
```

也可直接用 Xcode 打开 `Package.swift` 进行调试。

### 本地生产打包

执行构建脚本生成 Release 版本的 `.app`、`.dmg`、`.zip` 及 `SHA256SUMS.txt`（输出在 `dist/` 目录）：

```bash
./scripts/build-release.sh 0.1.0
```

### 发布到 GitHub Releases

项目已配置 `.github/workflows/release.yml`，推送 `v*` 格式标签后会自动在 macOS Runner 上编译并将 `.dmg`、`.zip` 与校验文件上传至 GitHub Release Assets：

```bash
git tag v0.1.0
git push origin v0.1.0
```

---

## 快捷键

| 快捷键 | 功能 |
| :--- | :--- |
| `⌘K` | 打开命令面板 |
| `⌘O` / `⌘N` | 打开文件 / 新建 DOCX 草稿 |
| `⇧⌘V` | 粘贴剪贴板图片 |
| `⌘S` / `⇧⌘S` | 保存 / 另存为 |
| `⌘P` | 打印当前文档 |
| `⌘W` | 关闭当前文档 |
| `⌘Z` / `⇧⌘Z` | 撤销 / 重做（图片、PDF、DOCX） |
| `⌘+` / `⌘-` / `⌘0` | 放大 / 缩小 / 适应窗口 |
| `⌘F` | PDF 页内搜索 / DOCX 查找替换 |
| `⌘[` / `⌘]` | 切换上一份 / 下一份文档 |
| `⌥⌘S` | 切换左侧文件栏 |

---

## 项目结构

```text
SwiftDoc/
├── Package.swift                        # SwiftPM 配置
├── Info.plist                           # 应用元信息、本地化与文件类型关联
├── run.sh                               # 本地开发增量构建与启动脚本
├── scripts/
│   └── build-release.sh                 # Release .app / .dmg / .zip 打包脚本
├── .github/workflows/
│   └── release.yml                      # GitHub Releases 自动构建发布工作流
├── Assets/
│   └── AppIcon.icns                     # macOS 应用图标包
└── Sources/SwiftDoc/
    ├── SwiftDocApp.swift                # 应用入口、菜单栏命令与生命周期管理
    ├── Models/
    │   └── DocumentModels.swift         # 文档、历史记录、导出与 AI 配置模型
    ├── Store/
    │   └── WorkspaceStore.swift         # 工作区状态、保存逻辑与 AI 工具执行
    ├── Services/
    │   ├── PDFAndImageService.swift     # 图片/PDF 转换、裁剪、水印、加密与 DOCX 读写
    │   ├── OCRService.swift             # Apple Vision 本地 OCR
    │   ├── PrintService.swift           # macOS 打印服务
    │   └── AIService.swift              # OpenAI 兼容 SSE 流式客户端与工具定义
    ├── Views/
    │   ├── Theme.swift                  # 配色主题、工具栏按钮、浮动提示与分享按钮
    │   ├── ContentView.swift            # 主窗口、文件切换器与历史列表
    │   ├── ImageViewerView.swift        # 图片查看与编辑视图
    │   ├── PDFViewerView.swift          # PDF 阅读与工具视图
    │   ├── DocxEditorView.swift         # DOCX 富文本编辑视图
    │   ├── AISidebarView.swift          # AI 侧边栏与配置弹窗
    │   ├── MarkdownMessageView.swift    # 轻量 Markdown 渲染组件
    │   ├── ImageToPDFSheet.swift        # 批量图片转 PDF 配置弹窗
    │   └── CommandPaletteView.swift     # 全局 ⌘K 命令面板
    └── Resources/
        ├── AppIcon.png
        └── zh-Hans.lproj/Localizable.strings
```

---

## 计划

- [x] 图片预览与编辑（拖拽、缩放、旋转、翻转、裁剪、尺寸调整、撤销 / 重做）
- [x] 批量图片转 PDF（勾选、排序、纸张与画质设置）
- [x] PDF 阅读、搜索、高亮、页面操作、水印、加密、导出 PNG、转 DOCX
- [x] DOCX 富文本编辑、导出 PDF、统一保存 / 另存为与未保存提醒
- [x] 本地 Vision OCR、流式 AI 助手与 Function Calling 工具调用
- [x] 系统打印、系统分享、历史记录与 `⌘K` 命令面板
- [x] Release `.dmg` / `.zip` 打包、系统文件类型关联与 GitHub Releases 自动分发
- [ ] 轻量 PPT 演示文稿支持
- [ ] 更多本地模型接入优化

---

## 许可证

本项目采用 [MIT License](LICENSE) 许可协议。
