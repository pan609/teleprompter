import SwiftUI
import SwiftData

struct ScriptEditorView: View {
    enum Mode: Identifiable {
        case create
        case edit(Script)

        var id: String {
            switch self {
            case .create: return "create"
            case .edit(let s): return s.id.uuidString
            }
        }
    }

    let mode: Mode

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var title: String = ""
    @State private var content: String = ""
    @State private var folder: String = "默认"
    @State private var showImportOptions = false

    @FocusState private var isContentFocused: Bool

    private var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.prompterBackground.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 20) {
                        titleSection
                        folderSection
                        contentSection
                        statsSection
                    }
                    .padding(16)
                }
            }
            .navigationTitle(isEditing ? "编辑脚本" : "新建脚本")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .foregroundStyle(.gray)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .foregroundStyle(Color.accentTeal)
                        .fontWeight(.semibold)
                        .disabled(content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                ToolbarItem(placement: .keyboard) {
                    HStack {
                        Spacer()
                        Button("完成") { isContentFocused = false }
                    }
                }
            }
            .onAppear(perform: loadExisting)
            .confirmationDialog("导入脚本", isPresented: $showImportOptions) {
                Button("从剪贴板粘贴") { pasteFromClipboard() }
                Button("取消", role: .cancel) {}
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Sections

    private var titleSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("标题")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.gray)

            TextField("给脚本起个名字", text: $title)
                .textFieldStyle(.plain)
                .font(.title3)
                .foregroundStyle(.white)
                .padding(14)
                .background(Color.surfaceElevated, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private var folderSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("文件夹")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.gray)

            TextField("默认", text: $folder)
                .textFieldStyle(.plain)
                .font(.body)
                .foregroundStyle(.white)
                .padding(14)
                .background(Color.surfaceElevated, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private var contentSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("内容")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.gray)

                Spacer()

                Button {
                    showImportOptions = true
                } label: {
                    Label("导入", systemImage: "square.and.arrow.down")
                        .font(.caption)
                        .foregroundStyle(Color.accentTeal)
                }
            }

            TextEditor(text: $content)
                .focused($isContentFocused)
                .scrollContentBackground(.hidden)
                .font(.body)
                .foregroundStyle(.white)
                .frame(minHeight: 300)
                .padding(14)
                .background(Color.surfaceElevated, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private var statsSection: some View {
        HStack(spacing: 24) {
            Label("\(content.count) 字", systemImage: "character.cursor.ibeam")
            Label(formatDuration(estimatedDuration), systemImage: "clock")
            Spacer()
        }
        .font(.caption)
        .foregroundStyle(.gray.opacity(0.7))
        .padding(.top, 4)
    }

    // MARK: - Actions

    private func loadExisting() {
        if case .edit(let script) = mode {
            title = script.title
            content = script.content
            folder = script.folder
        }
    }

    private func save() {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = trimmedTitle.isEmpty ? generatedTitle : trimmedTitle

        switch mode {
        case .create:
            let script = Script(
                title: finalTitle,
                content: content,
                folder: folder.isEmpty ? "默认" : folder
            )
            modelContext.insert(script)
        case .edit(let script):
            script.title = finalTitle
            script.content = content
            script.folder = folder.isEmpty ? "默认" : folder
            script.updatedAt = Date()
        }

        dismiss()
    }

    private func pasteFromClipboard() {
        if let text = UIPasteboard.general.string, !text.isEmpty {
            content += text
        }
    }

    private var generatedTitle: String {
        let firstLine = content.components(separatedBy: .newlines).first ?? ""
        let trimmed = firstLine.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count > 20 {
            return String(trimmed.prefix(20)) + "..."
        }
        return trimmed.isEmpty ? "无标题脚本" : trimmed
    }

    private var estimatedDuration: TimeInterval {
        Double(content.count) / 300.0 * 60
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let mins = Int(seconds) / 60
        let secs = Int(seconds) % 60
        return mins > 0 ? "约\(mins)分\(secs)秒" : "约\(secs)秒"
    }
}
