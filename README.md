<p align="center">
  <img src="Sources/SwiftDoc/Resources/AppIcon.png" width="128" height="128" alt="SwiftDoc Icon" />
</p>

<h1 align="center">SwiftDoc</h1>

<p align="center">
  A lightweight macOS workspace for images, PDF, Word (DOCX), printing, offline OCR, and AI.
</p>

<p align="center">
  <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Platform-macOS%2014%2B-2B2924?style=flat-square" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.0" />
  <img src="https://img.shields.io/badge/License-MIT-555555?style=flat-square" alt="MIT License" />
</p>

---

## Download

Download the latest `.dmg` installer from [GitHub Releases](https://github.com/Rson9/SwiftDoc/releases), then drag **SwiftDoc.app** into **Applications**.

> If macOS prompts that the app cannot be verified on first launch (unsigned build), run:
> ```bash
> xattr -cr /Applications/SwiftDoc.app
> ```

---

## Features

### Images
* View PNG, JPG, HEIC, WebP, TIFF, GIF, and BMP files, or paste screenshots directly from the clipboard (`⇧⌘V`).
* Hand-tool panning, pinch-to-zoom, `⌘ + Scroll` zoom, double-click zoom toggle, and `←` / `→` file navigation.
* Non-destructive in-memory editing (rotate, flip, interactive crop, resize) with 20-step Undo / Redo (`⌘Z` / `⇧⌘Z`) and atomic save (`⌘S`).
* Batch **Images to PDF** with item selection, page ordering, paper size (A4 / Letter / Fit Image), orientation, margins, and JPEG quality control.

### PDF
* Native `PDFKit` viewing with Text Select / Hand Tool toggle, collapsible thumbnails, `⌘F` in-page search, and click-to-jump page navigation.
* Non-destructive in-memory page edits (with Undo / Redo): rotate page, delete page, text highlight annotations, and diagonal text watermarks.
* Extract page ranges (e.g. `1-3, 5`), merge multiple PDFs, export pages as PNG images, convert PDF to editable DOCX (with automatic OCR on scanned pages), and password-encrypted PDF export.

### Word (DOCX)
* Clean paper-style rich text editor with paragraph styles (Body, Heading 1–3), font size, Bold / Italic / Underline, alignment, bulleted lists, inline images, `⌘F` Find & Replace, and PDF export.
* Unified draft & save flow: new drafts and pasted screenshots stay in memory until saved (`⌘S`), `⇧⌘S` supports format switching directly in the save panel, and unsaved changes are guarded on close or quit.

### Offline OCR & AI Assistant
* Built-in Apple `Vision` offline OCR for Chinese and English text extraction from images and scanned PDFs.
* OpenAI-compatible chat (cloud APIs or local Ollama) with SSE streaming, stop generation, Markdown rendering, one-click insert into DOCX, and Function Calling tools that operate directly on open files (OCR, Image-to-PDF, PDF merge/extract/delete, PDF-to-DOCX, DOCX read/write/export, rotate, and print).

### Workspace
* Focused single-document layout with a centered multi-file switcher popover, grouped `⋯` menus, and a global `⌘K` Command Palette.
* Native macOS printing (`⌘P`), system Share sheet (AirDrop, Mail, Messages, etc.), recent files history, and bilingual UI (**English / 简体中文**).

---

## Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `⌘K` | Command Palette |
| `⌘O` / `⌘N` | Open File / New DOCX Draft |
| `⇧⌘V` | Paste Clipboard Image |
| `⌘S` / `⇧⌘S` | Save / Save As |
| `⌘P` | Print |
| `⌘W` | Close Document |
| `⌘Z` / `⇧⌘Z` | Undo / Redo (Images, PDF, DOCX) |
| `⌘+` / `⌘-` / `⌘0` | Zoom In / Zoom Out / Fit Window |
| `⌘F` | Find in PDF / Find & Replace in DOCX |
| `⌘[` / `⌘]` | Previous / Next Document |
| `⌥⌘S` | Toggle File Sidebar |

---

## Build from Source

Requires **macOS 14.0+** and **Swift 6.0+** (Xcode 16+):

```bash
git clone git@github.com:Rson9/SwiftDoc.git
cd SwiftDoc
./run.sh
```

---

## License

Released under the [MIT License](LICENSE).
