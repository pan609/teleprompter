import SwiftUI
import SwiftData

struct ScriptListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Script.updatedAt, order: .reverse) private var scripts: [Script]
    @State private var viewModel = ScriptListViewModel()
    @State private var showingNewScript = false
    @State private var scriptToEdit: Script?
    @State private var scriptToPrompt: Script?
    @State private var scriptToRecord: Script?
    @State private var scriptToFloat: Script?
    @State private var showModeSheet = false
    @State private var pendingScript: Script?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.prompterBackground.ignoresSafeArea()

                if scripts.isEmpty {
                    emptyStateView
                } else {
                    scriptListContent
                }
            }
            .navigationTitle("TeleFlow")
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    sortMenu
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingNewScript = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(Color.accentTeal)
                    }
                }
            }
            .searchable(text: $viewModel.searchText, prompt: "搜索脚本")
            .sheet(isPresented: $showingNewScript) {
                ScriptEditorView(mode: .create)
            }
            .sheet(item: $scriptToEdit) { script in
                ScriptEditorView(mode: .edit(script))
            }
            .fullScreenCover(item: $scriptToPrompt) { script in
                PrompterView(script: script)
            }
            .fullScreenCover(item: $scriptToRecord) { script in
                RecordingPrompterView(script: script)
            }
            .fullScreenCover(item: $scriptToFloat) { script in
                FloatingPrompterView(script: script)
            }
            .confirmationDialog("选择提词模式", isPresented: $showModeSheet, presenting: pendingScript) { script in
                Button {
                    scriptToPrompt = script
                } label: {
                    Label("纯提词模式", systemImage: "text.alignleft")
                }

                Button {
                    scriptToRecord = script
                } label: {
                    Label("边录边提模式", systemImage: "video.fill")
                }

                Button {
                    scriptToFloat = script
                } label: {
                    Label("悬浮提词模式", systemImage: "pip.enter")
                }

                Button("取消", role: .cancel) {}
            } message: { _ in
                Text("纯提词 — 全屏滚动文字\n边录边提 — 摄像头录制 + 文字叠加\n悬浮提词 — 画中画悬浮在其他App上")
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Subviews

    private var sortMenu: some View {
        Menu {
            ForEach(ScriptListViewModel.SortOrder.allCases, id: \.self) { order in
                Button {
                    viewModel.sortOrder = order
                } label: {
                    HStack {
                        Text(order.rawValue)
                        if viewModel.sortOrder == order {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down.circle")
                .foregroundStyle(Color.accentTeal)
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 24) {
            Image(systemName: "doc.text.fill")
                .font(.system(size: 64))
                .foregroundStyle(.gray.opacity(0.4))

            VStack(spacing: 8) {
                Text("还没有脚本")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                Text("点击右上角 + 创建你的第一个脚本")
                    .font(.subheadline)
                    .foregroundStyle(.gray)
            }

            Button {
                showingNewScript = true
            } label: {
                Label("创建脚本", systemImage: "plus")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 32)
                    .padding(.vertical, 14)
                    .background(Color.accentTeal, in: Capsule())
            }
        }
    }

    private var scriptListContent: some View {
        let filtered = viewModel.filteredScripts(scripts)
        let folders = viewModel.folders(from: scripts)

        return ScrollView {
            LazyVStack(spacing: 0) {
                if folders.count > 1 {
                    folderFilterBar(folders: folders)
                }

                ForEach(filtered) { script in
                    ScriptRowView(
                        script: script,
                        formattedDuration: viewModel.formatDuration(script.estimatedDuration),
                        onTap: {
                            pendingScript = script
                            showModeSheet = true
                        },
                        onEdit: { scriptToEdit = script },
                        onDelete: { deleteScript(script) },
                        onToggleFavorite: { script.isFavorite.toggle() }
                    )
                }
            }
            .padding(.top, 8)
        }
    }

    private func folderFilterBar(folders: [String]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                folderChip(title: "全部", isSelected: viewModel.selectedFolder == nil) {
                    viewModel.selectedFolder = nil
                }
                ForEach(folders, id: \.self) { folder in
                    folderChip(title: folder, isSelected: viewModel.selectedFolder == folder) {
                        viewModel.selectedFolder = folder
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }

    private func folderChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(isSelected ? .white : .gray)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(
                    isSelected ? Color.accentTeal : Color.surfaceElevated,
                    in: Capsule()
                )
        }
    }

    private func deleteScript(_ script: Script) {
        modelContext.delete(script)
    }
}

// MARK: - Script Row

struct ScriptRowView: View {
    let script: Script
    let formattedDuration: String
    let onTap: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onToggleFavorite: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(script.title.isEmpty ? "无标题" : script.title)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    Spacer()

                    if script.isFavorite {
                        Image(systemName: "star.fill")
                            .foregroundStyle(.yellow)
                            .font(.caption)
                    }
                }

                Text(script.content)
                    .font(.subheadline)
                    .foregroundStyle(.gray)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 16) {
                    Label("\(script.wordCount)字", systemImage: "character.cursor.ibeam")
                    Label(formattedDuration, systemImage: "clock")
                    Label(script.folder, systemImage: "folder")

                    Spacer()

                    Text(script.updatedAt.formatted(.relative(presentation: .named)))
                }
                .font(.caption)
                .foregroundStyle(.gray.opacity(0.7))
            }
            .padding(16)
            .background(Color.surfaceElevated, in: RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
        }
        .contextMenu {
            Button { onTap() } label: {
                Label("开始提词", systemImage: "play.fill")
            }
            Button { onEdit() } label: {
                Label("编辑", systemImage: "pencil")
            }
            Button { onToggleFavorite() } label: {
                Label(
                    script.isFavorite ? "取消收藏" : "收藏",
                    systemImage: script.isFavorite ? "star.slash" : "star"
                )
            }
            Divider()
            Button(role: .destructive) { onDelete() } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }
}
