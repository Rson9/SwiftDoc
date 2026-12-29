import SwiftUI
import SwiftDocCore

struct ImageToPDFSheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss

    @State private var orderedIDs: [UUID] = []
    @State private var selectedIDs: Set<UUID> = []

    private var orderedImages: [WorkspaceDocument] {
        let byID = Dictionary(uniqueKeysWithValues: store.imageDocuments.map { ($0.id, $0) })
        return orderedIDs.compactMap { byID[$0] }
    }

    private var activeOrderedIDs: [UUID] {
        orderedIDs.filter { selectedIDs.contains($0) }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text(L10n.t("Images to PDF", "图片转 PDF"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppTheme.primaryText)
                Spacer()
                Text("\(activeOrderedIDs.count) / \(orderedImages.count)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(AppTheme.secondaryText)
            }
            .padding(.horizontal, 16)
            .frame(height: 38)
            .background(AppTheme.sidebarBg)

            HairlineDivider()

            VStack(alignment: .leading, spacing: 14) {
                // Reorderable & selectable image list
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(orderedImages.enumerated()), id: \.element.id) { index, img in
                            let isChecked = selectedIDs.contains(img.id)
                            HStack(spacing: 8) {
                                Button {
                                    if isChecked {
                                        selectedIDs.remove(img.id)
                                    } else {
                                        selectedIDs.insert(img.id)
                                    }
                                } label: {
                                    Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                                        .font(.system(size: 12))
                                        .foregroundStyle(isChecked ? AppTheme.accent : AppTheme.tertiaryText)
                                }
                                .buttonStyle(.plain)

                                Text("\(index + 1)")
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(AppTheme.tertiaryText)
                                    .frame(width: 18, alignment: .trailing)

                                Text(img.name)
                                    .font(.system(size: 12))
                                    .foregroundStyle(isChecked ? AppTheme.primaryText : AppTheme.tertiaryText)
                                    .lineLimit(1)

                                Spacer()

                                if img.rotationDegrees != 0 {
                                    Text("\(img.rotationDegrees)°")
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(AppTheme.secondaryText)
                                }

                                HStack(spacing: 2) {
                                    Button {
                                        moveItem(from: index, offset: -1)
                                    } label: {
                                        Image(systemName: "chevron.up")
                                            .font(.system(size: 10))
                                            .foregroundStyle(index == 0 ? AppTheme.tertiaryText.opacity(0.4) : AppTheme.secondaryText)
                                            .frame(width: 18, height: 18)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(index == 0)

                                    Button {
                                        moveItem(from: index, offset: 1)
                                    } label: {
                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 10))
                                            .foregroundStyle(index == orderedImages.count - 1 ? AppTheme.tertiaryText.opacity(0.4) : AppTheme.secondaryText)
                                            .frame(width: 18, height: 18)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(index == orderedImages.count - 1)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            HairlineDivider()
                        }
                    }
                }
                .frame(height: 150)
                .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(AppTheme.border, lineWidth: 1)
                )

                // Preset selector
                VStack(alignment: .leading, spacing: 5) {
                    Text(L10n.t("Paper Size", "纸张"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(AppTheme.secondaryText)
                    HStack(spacing: 2) {
                        ForEach(PDFPagePreset.allCases) { preset in
                            let active = store.imageToPDFOptions.preset == preset
                            Button(preset.displayName) {
                                store.imageToPDFOptions.preset = preset
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 11.5, weight: active ? .medium : .regular))
                            .foregroundStyle(active ? AppTheme.primaryText : AppTheme.secondaryText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(
                                active ? AppTheme.activeSelection : Color.clear,
                                in: RoundedRectangle(cornerRadius: 3, style: .continuous)
                            )
                        }
                    }
                    .padding(2)
                    .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .stroke(AppTheme.border, lineWidth: 1)
                    )
                }

                if store.imageToPDFOptions.preset != .fitImage {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(L10n.t("Orientation", "方向"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(AppTheme.secondaryText)
                        HStack(spacing: 2) {
                            ForEach(PDFOrientation.allCases) { orient in
                                let active = store.imageToPDFOptions.orientation == orient
                                Button(orient.displayName) {
                                    store.imageToPDFOptions.orientation = orient
                                }
                                .buttonStyle(.plain)
                                .font(.system(size: 11.5, weight: active ? .medium : .regular))
                                .foregroundStyle(active ? AppTheme.primaryText : AppTheme.secondaryText)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5)
                                .background(
                                    active ? AppTheme.activeSelection : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 3, style: .continuous)
                                )
                            }
                        }
                        .padding(2)
                        .background(AppTheme.paperBg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .stroke(AppTheme.border, lineWidth: 1)
                        )
                    }

                    HStack {
                        Text(L10n.t("Margin", "边距"))
                            .font(.system(size: 11.5))
                            .foregroundStyle(AppTheme.secondaryText)
                        Slider(value: $store.imageToPDFOptions.marginPoints, in: 0...72, step: 4)
                            .tint(AppTheme.accent)
                        Text("\(Int(store.imageToPDFOptions.marginPoints))pt")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(AppTheme.secondaryText)
                            .frame(width: 34, alignment: .trailing)
                    }
                }

                HStack {
                    Text(L10n.t("Quality", "质量"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(AppTheme.secondaryText)
                    Slider(value: $store.imageToPDFOptions.jpegQuality, in: 0.4...1.0, step: 0.05)
                        .tint(AppTheme.accent)
                    Text("\(Int(store.imageToPDFOptions.jpegQuality * 100))%")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(AppTheme.secondaryText)
                        .frame(width: 34, alignment: .trailing)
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
                EditorBarButton(L10n.t("Export PDF", "导出 PDF"), isPrimary: true, isDisabled: activeOrderedIDs.isEmpty) {
                    let idsToExport = activeOrderedIDs
                    dismiss()
                    store.convertImagesToPDFWithSavePanel(imageIDs: idsToExport)
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 42)
            .background(AppTheme.sidebarBg)
        }
        .frame(width: 420)
        .background(AppTheme.windowBg)
        .foregroundStyle(AppTheme.primaryText)
        .onAppear {
            let ids = store.imageDocuments.map(\.id)
            orderedIDs = ids
            selectedIDs = Set(ids)
        }
    }

    private func moveItem(from index: Int, offset: Int) {
        let target = index + offset
        guard target >= 0 && target < orderedIDs.count else { return }
        orderedIDs.swapAt(index, target)
    }
}
