import SwiftUI
import AVFoundation
import Photos

struct RecordingPrompterView: View {
    let script: Script

    @Environment(\.dismiss) private var dismiss
    @State private var settings = PrompterSettings()
    @State private var viewModel: PrompterViewModel?
    @State private var cameraService = CameraService()
    @State private var showControls = true
    @State private var showSettings = false
    @State private var showSavedAlert = false
    @State private var savedMessage = ""
    @State private var hideControlsTask: Task<Void, Never>?
    @State private var cameraAuthorized = false
    @State private var micAuthorized = false
    @State private var pulsePhase = false
    @State private var dragStartProgress: CGFloat?

    // 字幕区域编辑
    @State private var isEditingTextArea = false
    @State private var editingEdge: Edge? = nil
    enum Edge { case top, bottom }

    var body: some View {
        GeometryReader { geometry in
            let screenH = geometry.size.height

            ZStack {
                // 1) 相机预览
                CameraPreviewView(session: cameraService.session) { devicePoint in
                    cameraService.focus(at: devicePoint)
                }
                .ignoresSafeArea()

                // 2) 字幕文字（裁切到指定区域）
                if let vm = viewModel {
                    let areaH = screenH * settings.textAreaRatio
                    let areaTop = screenH * settings.textAreaTopRatio

                    prompterText(vm: vm, areaHeight: areaH)
                        .frame(height: areaH, alignment: .top)
                        .clipped()
                        .scaleEffect(x: settings.isMirrored ? -1 : 1, y: 1)
                        .offset(y: areaTop - (screenH - areaH) / 2)
                        .allowsHitTesting(false)
                }

                // 3) 倒计时
                if let vm = viewModel, case .countdown(let count) = vm.playState {
                    CountdownOverlay(count: count)
                        .allowsHitTesting(false)
                }

                // 4) 录制指示
                if cameraService.isRecording {
                    recordingBadge
                }

                // 5) 变焦倍率
                if abs(cameraService.currentZoomFactor - 1.0) > 0.05 {
                    zoomLabel
                }

                // 6) 控件
                controlsLayer(screenH: screenH)

                // 7) 字幕区域手柄（最顶层，确保接收触摸）
                textAreaFrame(screenH: screenH)
            }
            // 全局拖拽：单指调整字幕进度（始终可用）
            .simultaneousGesture(scrollDragGesture(screenH: screenH))
            // 全局捏合：变焦
            .simultaneousGesture(pinchZoomGesture)
        }
        .onAppear {
            settings.load()
            settings.backgroundColorHex = "#000000"
            settings.textColorHex = "#FFFFFF"
            settings.isVoiceSyncEnabled = false
            viewModel = PrompterViewModel(script: script, settings: settings)
            requestPermissions()
        }
        .onDisappear {
            cameraService.stop()
            viewModel?.reset()
            hideControlsTask?.cancel()
        }
        .onChange(of: cameraService.recordedVideoURL) { _, url in
            if let url { saveToPhotoLibrary(url: url) }
        }
        .sheet(isPresented: $showSettings) {
            PrompterSettingsSheet(settings: settings)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .alert("提示", isPresented: $showSavedAlert) {
            Button("好的") {}
        } message: {
            Text(savedMessage)
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
    }

    // MARK: - Global Scroll Drag

    private func scrollDragGesture(screenH: CGFloat) -> some Gesture {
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
    }

    // MARK: - Pinch Zoom

    private var pinchZoomGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                cameraService.handlePinchChanged(scale: value.magnification)
            }
            .onEnded { _ in
                cameraService.handlePinchEnded()
            }
    }

    // MARK: - Prompter Text

    @ViewBuilder
    private func prompterText(vm: PrompterViewModel, areaHeight: CGFloat) -> some View {
        let topPad = areaHeight * settings.focusLinePosition

        VStack(spacing: 0) {
            Color.clear.frame(height: topPad)

            Text(script.content)
                .font(.system(size: settings.fontSize, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .shadow(color: .black.opacity(0.8), radius: 4, x: 0, y: 2)
                .lineSpacing(settings.lineSpacing)
                .multilineTextAlignment(settings.textAlignment)
                .padding(.horizontal, settings.horizontalPadding)
                .fixedSize(horizontal: false, vertical: true)
                .background(
                    GeometryReader { textGeo in
                        Color.clear
                            .onAppear { vm.totalContentHeight = textGeo.size.height }
                            .onChange(of: textGeo.size.height) { _, h in vm.totalContentHeight = h }
                    }
                )

            Spacer(minLength: 0)
        }
        .offset(y: -vm.scrollOffset)
    }

    // MARK: - Text Area Frame (draggable edges)

    @ViewBuilder
    private func textAreaFrame(screenH: CGFloat) -> some View {
        let topY = screenH * settings.textAreaTopRatio
        let areaH = screenH * settings.textAreaRatio

        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.white.opacity(isEditingTextArea ? 0.6 : 0.2), lineWidth: isEditingTextArea ? 2 : 1)
                .frame(height: areaH)
                .position(x: UIScreen.main.bounds.width / 2, y: topY + areaH / 2)

            edgeHandleButton(icon: "chevron.up", isActive: editingEdge == .top)
                .position(x: UIScreen.main.bounds.width / 2, y: topY)
                .highPriorityGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            isEditingTextArea = true
                            editingEdge = .top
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
                            editingEdge = nil
                            settings.save()
                            if let vm = viewModel {
                                vm.viewportHeight = screenH * settings.textAreaRatio
                            }
                        }
                )

            edgeHandleButton(icon: "chevron.down", isActive: editingEdge == .bottom)
                .position(x: UIScreen.main.bounds.width / 2, y: topY + areaH)
                .highPriorityGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            isEditingTextArea = true
                            editingEdge = .bottom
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
                            editingEdge = nil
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

    // MARK: - Controls

    @ViewBuilder
    private func controlsLayer(screenH: CGFloat) -> some View {
        if showControls {
            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
                    .background(
                        LinearGradient(colors: [.black.opacity(0.5), .clear],
                                       startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea()
                    )

                // 中间：点击隐藏
                Spacer()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.25)) { showControls = false }
                    }

                // 底栏：单一开始按钮
                bottomBar
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                    .background(
                        LinearGradient(colors: [.clear, .black.opacity(0.7)],
                                       startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea()
                    )
            }
            .transition(.opacity)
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

    private var topBar: some View {
        HStack(spacing: 16) {
            Button {
                if cameraService.isRecording { cameraService.stopRecording() }
                viewModel?.reset()
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.white)
            }

            Spacer()

            Button {
                settings.isMirrored.toggle()
                settings.save()
            } label: {
                Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                    .font(.title3)
                    .foregroundStyle(settings.isMirrored ? Color.accentTeal : .white.opacity(0.9))
            }

            Button { cameraService.switchCamera() } label: {
                Image(systemName: "camera.rotate.fill")
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.9))
            }

            Button { showSettings = true } label: {
                Image(systemName: "gearshape.fill")
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.9))
            }
        }
    }

    // MARK: - Bottom Bar (single button)

    private var bottomBar: some View {
        VStack(spacing: 10) {
            if let vm = viewModel {
                ProgressView(value: vm.progress)
                    .tint(Color.accentTeal)
                    .scaleEffect(y: 2)

                HStack(spacing: 12) {
                    Button { vm.cycleSpeedDown() } label: {
                        Image(systemName: "chevron.left.circle.fill")
                            .font(.title3)
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(.white)
                    }
                    Text(vm.currentSpeedName)
                        .font(.subheadline.bold())
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(width: 50)
                    Button { vm.cycleSpeedUp() } label: {
                        Image(systemName: "chevron.right.circle.fill")
                            .font(.title3)
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(.white)
                    }
                    Spacer()
                }

                mainActionButton(vm: vm)
            }
        }
    }

    @ViewBuilder
    private func mainActionButton(vm: PrompterViewModel) -> some View {
        let isActive = cameraService.isRecording

        Button {
            if isActive {
                // 停止
                cameraService.stopRecording()
                vm.reset()
            } else {
                // 开始：倒计时 → 自动录制 + 滚动
                startCountdownThenRecord(vm: vm)
            }
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .stroke(.white, lineWidth: 3)
                        .frame(width: 44, height: 44)

                    if isActive {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(.red)
                            .frame(width: 18, height: 18)
                    } else {
                        Circle()
                            .fill(.red)
                            .frame(width: 34, height: 34)
                    }
                }

                Text(isActive ? "停止录制" : "开始录制")
                    .font(.headline)
                    .foregroundStyle(.white)

                if isActive {
                    Text(formatDuration(cameraService.recordingDuration))
                        .font(.subheadline.monospacedDigit().bold())
                        .foregroundStyle(.red)
                }

                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(
                (isActive ? Color.red.opacity(0.2) : Color.white.opacity(0.1)),
                in: RoundedRectangle(cornerRadius: 16)
            )
        }
    }

    private func startCountdownThenRecord(vm: PrompterViewModel) {
        vm.reset()
        // 使用 PrompterViewModel 自带的倒计时
        // 倒计时结束后会调用 startPlaying()，我们在那时同步开始录制
        vm.startWithCountdownThen { [self] in
            cameraService.startRecording()
        }
        scheduleHideControls()
    }

    // MARK: - Indicators

    private var recordingBadge: some View {
        VStack {
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(.red)
                        .frame(width: 10, height: 10)
                        .opacity(pulsePhase ? 1.0 : 0.3)
                        .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: pulsePhase)
                        .onAppear { pulsePhase = true }

                    Text("REC \(formatDuration(cameraService.recordingDuration))")
                        .font(.caption.bold().monospacedDigit())
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.red.opacity(0.7), in: Capsule())
                Spacer()
            }
            .padding(.leading, 20)
            .padding(.top, 56)
            Spacer()
        }
        .allowsHitTesting(false)
    }

    private var zoomLabel: some View {
        VStack {
            Spacer()
            Text(String(format: "%.1fx", cameraService.currentZoomFactor))
                .font(.caption.bold().monospacedDigit())
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(.black.opacity(0.5), in: Capsule())
                .padding(.bottom, 160)
        }
        .allowsHitTesting(false)
    }

    // MARK: - Helpers

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let mins = Int(seconds) / 60
        let secs = Int(seconds) % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    private func scheduleHideControls() {
        hideControlsTask?.cancel()
        hideControlsTask = Task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.25)) { showControls = false }
            }
        }
    }

    private func requestPermissions() {
        Task {
            let camStatus = AVCaptureDevice.authorizationStatus(for: .video)
            if camStatus == .authorized {
                cameraAuthorized = true
            } else if camStatus == .notDetermined {
                cameraAuthorized = await AVCaptureDevice.requestAccess(for: .video)
            }

            let micStatus = AVCaptureDevice.authorizationStatus(for: .audio)
            if micStatus == .authorized {
                micAuthorized = true
            } else if micStatus == .notDetermined {
                micAuthorized = await AVCaptureDevice.requestAccess(for: .audio)
            }

            if cameraAuthorized {
                cameraService.configure()
                cameraService.start()
            }
        }
    }

    private func saveToPhotoLibrary(url: URL) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async {
                    savedMessage = "无法保存视频，请在设置中授权相册访问权限"
                    showSavedAlert = true
                }
                return
            }
            PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: url, options: nil)
            } completionHandler: { success, error in
                DispatchQueue.main.async {
                    savedMessage = success ? "视频已保存到相册" : "保存失败: \(error?.localizedDescription ?? "未知错误")"
                    showSavedAlert = true
                }
            }
        }
    }
}
