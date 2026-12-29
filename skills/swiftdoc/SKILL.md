---
name: swiftdoc
description: Native macOS CLI & desktop workspace for images, PDF, Word (DOCX), offline Apple Vision OCR, and printing. Use whenever the user asks to view/open documents, convert images to PDF, OCR images or PDFs, merge/extract/delete/watermark/encrypt PDFs, convert PDF to PNG or DOCX, read/write/export DOCX files, edit images (rotate/flip/resize), or print files on macOS.
---

# SwiftDoc Skill

Operate local macOS documents, images, PDFs, Word (`.docx`) files, offline OCR, and system printing via the `swiftdoc` CLI bundled with **SwiftDoc.app**.

## Prerequisite Check

Verify `swiftdoc` is available in `PATH` (or inside `/Applications/SwiftDoc.app`):

```bash
which swiftdoc || /Applications/SwiftDoc.app/Contents/MacOS/swiftdoc-cli --version
```

If `swiftdoc` is not in `PATH` but `/Applications/SwiftDoc.app` is installed, invoke `/Applications/SwiftDoc.app/Contents/MacOS/swiftdoc-cli` directly or symlink it:

```bash
ln -sf /Applications/SwiftDoc.app/Contents/MacOS/swiftdoc-cli /usr/local/bin/swiftdoc
```

## Core Commands

All commands support `--json` for structured machine-readable output and `--open` to immediately preview the output file in `SwiftDoc.app`.

### 1. Open & Print
```bash
# Open one or more files in SwiftDoc.app
swiftdoc open <file1> [file2 ...]

# Open macOS Print dialog for an image, PDF, or DOCX
swiftdoc print <file>

# Print directly to the default printer without showing a dialog
swiftdoc print <file> --direct
```

### 2. Offline OCR (Apple Vision — Chinese & English, no API cost)
```bash
# OCR an image or all pages of a PDF
swiftdoc ocr <image-or-pdf>

# OCR specific pages of a PDF (1-indexed ranges)
swiftdoc ocr document.pdf --pages 1-3,5 --json
```

### 3. Images
```bash
# Batch convert images into a single PDF
swiftdoc images-to-pdf img1.png img2.jpg -o merged.pdf \
  --paper a4 --orientation auto --margin 24 --quality 0.88 --open
# --paper: a4 | letter | fit

# Rotate, flip, or resize an image
swiftdoc image-edit photo.png -o edited.png --rotate 90 --flip h --resize 1200 --open
```

### 4. PDF Toolbox
```bash
# Merge multiple PDFs
swiftdoc pdf-merge a.pdf b.pdf -o combined.pdf --open

# Extract pages
swiftdoc pdf-extract report.pdf --pages 1-3,7 -o excerpt.pdf --open

# Delete pages
swiftdoc pdf-delete report.pdf --pages 2,4 -o cleaned.pdf --open

# Add diagonal repeating text watermark
swiftdoc pdf-watermark contract.pdf --text "CONFIDENTIAL" --opacity 0.18 -o marked.pdf --open

# Encrypt PDF with an open password
swiftdoc pdf-encrypt contract.pdf --password "secret" -o locked.pdf

# Export PDF pages as high-res PNGs
swiftdoc pdf-to-png slides.pdf -o ./slides_png --scale 2.0

# Convert PDF (including scanned pages via Vision OCR) to editable DOCX
swiftdoc pdf-to-docx scan.pdf -o scan.docx --pages 1-5 --open
```

### 5. Word (DOCX)
```bash
# Read plain text from a DOCX file
swiftdoc docx-read notes.docx --json

# Create a DOCX file from inline text or a text/markdown file
swiftdoc docx-write -o summary.docx --text "Hello world" --open
swiftdoc docx-write -o summary.docx --from-file summary.txt --open

# Export DOCX to PDF
swiftdoc docx-to-pdf report.docx -o report.pdf --open
```

## Common Agent Workflows

1. **Screenshots → A4 PDF → Print**:
   Run `swiftdoc images-to-pdf ~/Desktop/*.png -o ~/Desktop/bundle.pdf --paper a4`, then `swiftdoc print ~/Desktop/bundle.pdf`.
2. **Scanned PDF → OCR → Summary DOCX**:
   Run `swiftdoc ocr scan.pdf --pages 1-5`, synthesize the summary yourself, write it to a temp `.txt` file, and run `swiftdoc docx-write -o summary.docx --from-file /tmp/summary.txt --open`.
3. **Contract Delivery**:
   Run `swiftdoc pdf-watermark draft.pdf --text "FOR REVIEW ONLY" -o marked.pdf`, then `swiftdoc pdf-encrypt marked.pdf --password "..." -o final.pdf`.
