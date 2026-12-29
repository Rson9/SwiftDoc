<p align="center">
  <img src="Sources/SwiftDoc/Resources/AppIcon.png" width="128" height="128" alt="SwiftDoc Icon" />
</p>

<h1 align="center">SwiftDoc</h1>

<p align="center">
  轻量简洁的 macOS 文档与图片处理工具及 CLI，支持看图、图片转 PDF、PDF 处理、Word (DOCX)、打印与离线 OCR，原生支持 AI Agent Skill 操控。
</p>

<p align="center">
  <a href="README.md">English</a> · <strong>简体中文</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Platform-macOS%2014%2B-2B2924?style=flat-square" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.0" />
  <img src="https://img.shields.io/badge/License-MIT-555555?style=flat-square" alt="MIT License" />
</p>

---

## 下载安装

前往 [GitHub Releases](https://github.com/Rson9/SwiftDoc/releases) 下载最新 `.dmg` 安装包，将 **SwiftDoc.app** 拖入 **Applications** 即可使用。

> 首次打开如遇 macOS 未验证开发者提示，在终端执行一次即可：
> ```bash
> xattr -cr /Applications/SwiftDoc.app
> ```

---

## 接入 AI 助手（Skill + CLI）

SwiftDoc 内置了 `swiftdoc` 命令行工具（`/Applications/SwiftDoc.app/Contents/MacOS/swiftdoc-cli`）与标准 Agent Skill（[`skills/swiftdoc/SKILL.md`](skills/swiftdoc/SKILL.md)）。无需内置聊天框或重复配置 API Key，直接把本项目发给你常用的 AI 助手（Claude Code、Cursor、Antigravity、Codex 等），让它帮你完成安装并直接操控本地文档和打印机。

```bash
# 1. 链接内置命令行工具
ln -sf /Applications/SwiftDoc.app/Contents/MacOS/swiftdoc-cli /usr/local/bin/swiftdoc

# 2. 安装 Agent Skill
npx skills add Rson9/SwiftDoc
```

安装完成后，直接对你的 AI 助手说话即可：
* *“把桌面上这几张截图按 A4 合并成 PDF 并用 SwiftDoc 打开。”*
* *“把 `contract.pdf` 第 2 到 5 页做离线 OCR，总结条款后写入 `summary.docx`。”*
* *“给 `draft.pdf` 加上「仅供审核」水印、设好打开密码，并帮我打印一份。”*

---

## 功能概览

### 图片
* 支持 PNG / JPG / HEIC / WebP / TIFF / GIF / BMP 格式，支持 `⇧⌘V` 直接粘贴剪贴板图片。
* 手型拖拽平移、双指捏合缩放、`⌘ + 滚轮` 缩放、双击切换 200% / 适应窗口，以及方向键 `←` / `→` 切换文件。
* 内存非破坏性编辑（旋转、水平翻转、框选裁剪、等比调整尺寸），提供 20 步撤销 / 重做（`⌘Z` / `⇧⌘Z`），按 `⌘S` 后原子写回磁盘。
* 批量图片转 PDF，支持勾选图片、调整顺序，并自定义纸张尺寸（A4 / Letter / 适应原图）、方向、边距与画质。

### PDF
* 基于 `PDFKit` 渲染，支持文本选择 / 手型拖拽切换、缩放、可折叠缩略图栏、`⌘F` 页内搜索高亮与点击页码直跳。
* 内存页面编辑（支持撤销 / 重做）：旋转当前页、删除当前页、划词高亮批注、添加斜向文字水印。
* 支持按页码范围提取页面（如 `1-3, 5`）、合并多份 PDF、逐页导出 PNG、提取文字（扫描页自动 OCR）转为 DOCX 草稿，以及加密导出 PDF。
* 内置 Apple `Vision` 本地离线中英文 OCR，支持按当前页、全部页面或指定页码范围识别。

### Word (DOCX)
* 居中纸张式富文本编辑，支持段落样式（正文 / 标题 1~3）、字号、加粗 / 斜体 / 下划线、对齐、无序列表、插入图片、`⌘F` 查找替换与导出 PDF。
* 统一草稿与保存流：新建文档与粘贴截图先保留在内存，首次 `⌘S` 时选路径落盘；`⇧⌘S` 另存为支持在系统面板底部切换格式；关闭或退出时提供未保存提醒。

### 工作区体验
* 单文档专注视图配合顶部居中多文件切换浮层、精简工具栏 + `⋯` 分组菜单，以及全局 `⌘K` 命令面板。
* 集成 macOS 系统打印（`⌘P`）、系统分享菜单（隔空投送 / 微信 / 邮件等）、历史文档记录，并支持中英文界面切换（`文档 -> 语言`）。

---

## 常用快捷键

| 快捷键 | 功能 |
| :--- | :--- |
| `⌘K` | 打开命令面板 |
| `⌘O` / `⌘N` | 打开文件 / 新建 DOCX 草稿 |
| `⇧⌘V` | 粘贴剪贴板图片 |
| `⌘S` / `⇧⌘S` | 保存 / 另存为 |
| `⌘P` | 打印 |
| `⌘W` | 关闭当前文档 |
| `⌘Z` / `⇧⌘Z` | 撤销 / 重做（图片、PDF、DOCX） |
| `⌘+` / `⌘-` / `⌘0` | 放大 / 缩小 / 适应窗口 |
| `⌘F` | PDF 页内搜索 / DOCX 查找替换 |
| `⌘[` / `⌘]` | 切换上一份 / 下一份文档 |
| `⌥⌘S` | 切换左侧文件栏 |

---

## 从源码运行

需要 **macOS 14.0+** 和 **Swift 6.0+**（Xcode 16+）：

```bash
git clone git@github.com:Rson9/SwiftDoc.git
cd SwiftDoc
./run.sh
```

---

## 许可证

本项目采用 [MIT License](LICENSE) 许可协议。
