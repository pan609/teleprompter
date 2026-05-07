import SwiftUI

struct PrompterView: View {
    let script: Script

    @Environment(\.dismiss) private var dismiss
    @State private var settings = PrompterSettings()
    @State private var viewModel: PrompterViewModel?
    @State private var showControls = true
    @State private var showSettings = false
    @State private var hideControlsTask: Task<Void, Never>?
    @State private var dragStartProgress: CGFloat?
    @State private var isEditingTextArea = false
    @State private var dragEdge: DragEdge?

    var body: some View {
        ZStack {
            // 1) 背景
            settings.backgroundColor.ignoresSafeArea()

            // 2) 提词文字（受字幕区域设置约束）
            GeometryReader { geometry in
                if let vm = viewModel {
                    let areaHeight = geometry.size.height * settings.textAreaRatio
                    let areaTop = geometry.size.height * settings.textAreaTopRatio

                    prompterContent(vm: vm, areaHeight: areaHeight)
                        .frame(height: areaHeight, alignment: .top)
                        .clipped()
                        .offset(y: areaTop)
                        .onAppear {
                            vm.viewportHeight = areaHeight
                        }
                        .onChange(of: settings.textAreaRatio) { _, _ in
                            vm.viewportHeight = geometry.size.height * settings.textAreaRatio
                        }
                }
            }
            .allowsHitTesting(false)

            // 3) 焦点渐变遮罩
            if settings.focusLineEnabled {
                FocusGradientOverlay(
                    backgroundColor: settings.backgroundColor,
                    focusPosition: settings.focusLinePosition,
                    intensity: settings.fadeIntensity
                )
                .ignoresSafeArea()
                .allowsHitTesting(false)
            }

            // 4) 倒计时
            if let vm = viewModel, case .countdown(let count) = vm.playState {
                CountdownOverlay(count: count)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }

            // 5) 控件层
            controlsView

            // 6) 字幕区域手柄（最顶层，确保接收触摸）
            GeometryReader { geo in
                textAreaFrame(screenH: geo.size.height)
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 20)
                .onChanged { value in
                    guard let vm = viewModel, !isEditingTextArea else { return }
                    if dragStartProgress == nil {
                        dragStartProgress = vm.progress
                    }
                    let base = dragStartProgress ?? 0
                    let delta = -value.translation.height / max(1, vm.maxScrollOffset)
                    vm.seekTo(progress: base + delta)
                }
                .onEnded { _ in
                    dragStartProgress = nil
                }
        )
        .scaleEffect(x: settings.isMirrored ? -1 : 1, y: 1)
        .onAppear {
            settings.load()
            viewModel = PrompterViewModel(script: script, settings: settings)
        }
        .onDisappear {
            viewModel?.reset()
            hideControlsTask?.cancel()
        }
        .sheet(isPresented: $showSettings) {
            PrompterSettingsSheet(settings: settings)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
    }

    // MARK: - Prompter Content

    @ViewBuilder
    private func prompterContent(vm: PrompterViewModel, areaHeight: CGFloat) -> some View {
        let topPadding = areaHeight * settings.focusLinePosition

        VStack(spacing: 0) {
            Color.clear.frame(height: topPadding)

            scriptTextView(vm: vm)
                .font(.system(size: settings.fontSize, weight: .medium))
                .lineSpacing(settings.lineSpacing)
                .multilineTextAlignment(settings.textAlignment)
                .padding(.horizontal, settings.horizontalPadding)
                .fixedSize(horizontal: false, vertical: true)
                .background(
                    GeometryReader { textGeo in
                        Color.clear
                            .onAppear {
                                vm.totalContentHeight = textGeo.size.height
                            }
                            .onChange(of: textGeo.size.height) { _, newH in
                                vm.totalContentHeight = newH
                            }
                    }
                )

            Spacer(minLength: 0)
        }
        .offset(y: -vm.scrollOffset)
    }

    private func scriptTextView(vm: PrompterViewModel) -> Text {
        if settings.isVoiceSyncEnabled && vm.speechService.matchedPosition > 0 {
            let pos = min(vm.speechService.matchedPosition, script.content.count)
            let read = String(script.content.prefix(pos))
            let unread = String(script.content.dropFirst(pos))
            return Text(read).foregroundColor(Color.accentTeal) +
                   Text(unread).foregroundColor(settings.textColor.opacity(0.5))
        }
        return Text(script.content).foregroundColor(settings.textColor)
    }

    // MARK: - Controls

    @ViewBuilder
    private var controlsView: some View {
        if showControls {
            if let vm = viewModel {
                VStack(spacing: 0) {
                    // 顶栏
                    topBar(vm: vm)
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                        .padding(.bottom, 12)
                        .background(
                            LinearGradient(
                                colors: [settings.backgroundColor.opacity(0.6), .clear],
                                startPoint: .top, endPoint: .bottom
                            ).ignoresSafeArea()
                        )

                    // 中间区域：点击隐藏控件
                    Spacer()
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation(.easeInOut(duration: 0.25)) { showControls = false }
                        }

                    // 底栏
                    bottomBar(vm: vm)
                        .padding(.horizontal, 20)
                        .padding(.top, 12)
                        .padding(.bottom, 24)
                        .background(
                            LinearGradient(
                                colors: [.clear, settings.backgroundColor.opacity(0.8)],
                                startPoint: .top, endPoint: .bottom
                            ).ignoresSafeArea()
                        )
                }
                .transition(.opacity)
            }
        } else {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.25)) { showControls = true }
                    scheduleHideControls()
                }
        }
    }

    // MARK: - Top Bar

    private func topBar(vm: PrompterViewModel) -> some View {
        HStack(spacing: 16) {
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.white)
            }
            .scaleEffect(x: settings.isMirrored ? -1 : 1)

            Spacer()

            if settings.isVoiceSyncEnabled {
                let listening = vm.speechService.state == .listening
                HStack(spacing: 6) {
                    Circle().fill(listening ? Color.green : Color.orange).frame(width: 8, height: 8)
                    Text(listening ? "跟读中" : "跟读就绪")
                        .font(.caption).foregroundStyle(.white.opacity(0.7))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.ultraThinMaterial, in: Capsule())
                .scaleEffect(x: settings.isMirrored ? -1 : 1)
            }

            Spacer()

            Button {
                settings.isVoiceSyncEnabled.toggle()
                settings.save()
                if !settings.isVoiceSyncEnabled { vm.speechService.stop() }
            } label: {
                Image(systemName: settings.isVoiceSyncEnabled ? "waveform.circle.fill" : "waveform.circle")
                    .font(.title2)
                    .foregroundStyle(settings.isVoiceSyncEnabled ? Color.accentTeal : .white.opacity(0.8))
            }
            .scaleEffect(x: settings.isMirrored ? -1 : 1)

            Button { showSettings = true } label: {
                Image(systemName: "gearshape.fill")
                    .font(.title2)
                    .foregroundStyle(.white.opacity(0.9))
            }
            .scaleEffect(x: settings.isMirrored ? -1 : 1)
        }
    }

    // MARK: - Bottom Bar

    private func bottomBar(vm: PrompterViewModel) -> some View {
        VStack(spacing: 14) {
            ProgressView(value: vm.progress)
                .tint(Color.accentTeal)
                .scaleEffect(y: 2)

            HStack(spacing: 28) {
                Button { vm.reset() } label: {
                    Image(systemName: "backward.end.fill")
                        .font(.title3)
                        .foregroundStyle(.white.opacity(0.8))
                }
                .scaleEffect(x: settings.isMirrored ? -1 : 1)

                Button { vm.cycleSpeedDown() } label: {
                    Image(systemName: "chevron.left.circle.fill")
                        .font(.title2)
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(.white)
                }
                .scaleEffect(x: settings.isMirrored ? -1 : 1)

                Button {
                    vm.togglePlayPause()
                    scheduleHideControls()
                } label: {
                    Image(systemName: playIcon(for: vm))
                        .font(.system(size: 44))
                        .foregroundStyle(Color.accentTeal)
                }
                .scaleEffect(x: settings.isMirrored ? -1 : 1)

                Button { vm.cycleSpeedUp() } label: {
                    Image(systemName: "chevron.right.circle.fill")
                        .font(.title2)
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(.white)
                }
                .scaleEffect(x: settings.isMirrored ? -1 : 1)

                Button {
                    settings.isMirrored.toggle()
                    settings.save()
                } label: {
                    Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                        .font(.title3)
                        .foregroundStyle(settings.isMirrored ? Color.accentTeal : .white.opacity(0.8))
                }
                .scaleEffect(x: settings.isMirrored ? -1 : 1)
            }

            Text(vm.currentSpeedName)
                .font(.caption.bold())
                .foregroundStyle(.gray)
                .scaleEffect(x: settings.isMirrored ? -1 : 1)
        }
    }

    // MARK: - Text Area Frame

    @ViewBuilder
    private func textAreaFrame(screenH: CGFloat) -> some View {
        let topY = screenH * settings.textAreaTopRatio
        let areaH = screenH * settings.textAreaRatio

        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.white.opacity(isEditingTextArea ? 0.6 : 0.2), lineWidth: isEditingTextArea ? 2 : 1)
                .frame(height: areaH)
                .position(x: UIScreen.main.bounds.width / 2, y: UIScreen.main.bounds.width > 0 ? topY + areaH / 2 : 0)

            edgeHandleButton(icon: "chevron.up", isActive: isEditingTextArea && dragEdge == .top)
                .position(x: UIScreen.main.bounds.width / 2, y: topY)
                .highPriorityGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            isEditingTextArea = true
                            dragEdge = .top
                            let oldAreaH = screenH * settings.textAreaRatio
                            let newTop = max(0, value.location.y) / screenH
                            let bottomY = settings.textAreaTopRatio + settings.textAreaRatio
                            if bottomY - newTop >= 0.15 {
                                settings.textAreaTopRatio = newTop
                                settings.textAreaRatio = bottomY - newTop
                            }
                            let newAreaH = screenH * settings.textAreaRatio
                            if let vm = viewModel {
                                vm.scrollOffset += (newAreaH - oldAreaH) * settings.focusLinePosition
                                vm.scrollOffset = max(0, vm.scrollOffset)
                            }
                        }
                        .onEnded { _ in
                            isEditingTextArea = false
                            dragEdge = nil
                            settings.save()
                            if let vm = viewModel {
                                vm.viewportHeight = screenH * settings.textAreaRatio
                            }
                        }
                )

            edgeHandleButton(icon: "chevron.down", isActive: isEditingTextArea && dragEdge == .bottom)
                .position(x: UIScreen.main.bounds.width / 2, y: topY + areaH)
                .highPriorityGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            isEditingTextArea = true
                            dragEdge = .bottom
                            let oldAreaH = screenH * settings.textAreaRatio
                            let newBottom = min(screenH, value.location.y) / screenH
                            if newBottom - settings.textAreaTopRatio >= 0.15 {
                                settings.textAreaRatio = newBottom - settings.textAreaTopRatio
                            }
                            let newAreaH = screenH * settings.textAreaRatio
                            if let vm = viewModel {
                                vm.scrollOffset += (newAreaH - oldAreaH) * settings.focusLinePosition
                                vm.scrollOffset = max(0, vm.scrollOffset)
                            }
                        }
                        .onEnded { _ in
                            isEditingTextArea = false
                            dragEdge = nil
                            settings.save()
                            if let vm = viewModel {
                                vm.viewportHeight = screenH * settings.textAreaRatio
                            }
                        }
                )
        }
    }

    private func edgeHandleButton(icon: String, isActive: Bool) -> some View {
        ZStack {
            Circle()
                .fill(.ultraThinMaterial)
                .frame(width: 32, height: 32)

            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white.opacity(0.9))
        }
        .scaleEffect(isActive ? 1.2 : 1.0)
        .animation(.easeOut(duration: 0.15), value: isActive)
        .frame(width: 60, height: 60)
        .contentShape(Rectangle())
    }

    private enum DragEdge { case top, bottom }

    // MARK: - Helpers

    private func playIcon(for vm: PrompterViewModel) -> String {
        switch vm.playState {
        case .idle, .paused, .finished: return "play.circle.fill"
        case .countdown: return "stop.circle.fill"
        case .playing: return "pause.circle.fill"
        }
    }

    private func scheduleHideControls() {
        hideControlsTask?.cancel()
        hideControlsTask = Task {
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            if case .playing = viewModel?.playState {
                await MainActor.run {
                    withAnimation(.easeInOut(duration: 0.25)) { showControls = false }
                }
            }
        }
    }
}
