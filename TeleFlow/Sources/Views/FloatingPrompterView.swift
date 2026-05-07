import SwiftUI

struct FloatingPrompterView: View {
    let script: Script

    @Environment(\.dismiss) private var dismiss
    @State private var pipService = PiPPrompterService()
    @State private var settings = PrompterSettings()
    @State private var selectedSpeedIndex = 2

    private let speedOptions = PrompterSettings.speedPresets

    var body: some View {
        ZStack {
            Color(white: 0.08).ignoresSafeArea()

            VStack(spacing: 0) {
                topBar

                ScrollView {
                    VStack(spacing: 20) {
                        previewCard
                        speedPicker
                        instructionsCard
                        debugPanel
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                }

                if let error = pipService.errorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 6)
                }

                startButton
                    .padding(.horizontal, 20)
                    .padding(.bottom, 30)
            }
        }
        .onAppear {
            settings.load()
            selectedSpeedIndex = closestSpeedIndex()
            pipService.configure(
                script: script.content,
                speed: speedOptions[selectedSpeedIndex].speed,
                fontSize: 18
            )
        }
        .onDisappear {
            pipService.stop()
        }
        .statusBarHidden(true)
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.white)
            }
            Spacer()
            Text("悬浮提词")
                .font(.headline)
                .foregroundStyle(.white)
            Spacer()
            Color.clear.frame(width: 28)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    // MARK: - Preview

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("实时预览")
                    .font(.subheadline.bold())
                    .foregroundStyle(.gray)
                Spacer()
                statusBadge
            }

            PiPLayerHost(service: pipService)
                .frame(height: 160)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                )

            Text("上方即为悬浮窗实际显示效果")
                .font(.caption)
                .foregroundStyle(.gray)
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        if pipService.isPiPReady {
            HStack(spacing: 4) {
                Circle().fill(.green).frame(width: 6, height: 6)
                Text("就绪").font(.caption2).foregroundStyle(.green)
            }
        } else {
            HStack(spacing: 4) {
                ProgressView().scaleEffect(0.6).tint(.orange)
                Text("准备中...").font(.caption2).foregroundStyle(.orange)
            }
        }
    }

    // MARK: - Speed

    private var speedPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("滚动速度")
                .font(.subheadline.bold())
                .foregroundStyle(.gray)

            HStack(spacing: 0) {
                ForEach(speedOptions.indices, id: \.self) { idx in
                    Button {
                        selectedSpeedIndex = idx
                        pipService.setSpeed(speedOptions[idx].speed)
                    } label: {
                        Text(speedOptions[idx].name)
                            .font(.subheadline.bold())
                            .foregroundStyle(selectedSpeedIndex == idx ? .black : .white.opacity(0.7))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(
                                selectedSpeedIndex == idx ? Color.accentTeal : Color.white.opacity(0.08),
                                in: RoundedRectangle(cornerRadius: 8)
                            )
                    }
                }
            }
            .padding(3)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    // MARK: - Instructions

    private var instructionsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("使用说明")
                .font(.subheadline.bold())
                .foregroundStyle(.gray)

            VStack(alignment: .leading, spacing: 8) {
                instructionRow(step: "1", text: "点击下方按钮启动画中画悬浮窗")
                instructionRow(step: "2", text: "切换到抖音/微信等App录制视频")
                instructionRow(step: "3", text: "提词文字悬浮在屏幕上方滚动")
                instructionRow(step: "4", text: "可拖动、缩放悬浮窗位置和大小")
            }
            .padding(14)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private func instructionRow(step: String, text: String) -> some View {
        HStack(spacing: 12) {
            Text(step)
                .font(.caption.bold())
                .foregroundStyle(.black)
                .frame(width: 22, height: 22)
                .background(Color.accentTeal, in: Circle())
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.8))
        }
    }

    // MARK: - Button

    private var startButton: some View {
        Group {
            if pipService.isPiPActive {
                Button {
                    pipService.stopPiP()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "pip.exit").font(.title3)
                        Text("停止悬浮").font(.headline)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Color.red.opacity(0.8), in: RoundedRectangle(cornerRadius: 14))
                }
            } else {
                Button {
                    pipService.startPiP()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "pip.enter").font(.title3)
                        Text("启动悬浮提词").font(.headline)
                    }
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Color.accentTeal, in: RoundedRectangle(cornerRadius: 14))
                }
            }
        }
    }

    private var debugPanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("调试日志")
                .font(.caption.bold())
                .foregroundStyle(.orange)
            Text(pipService.debugLog.isEmpty ? "(等待日志...)" : pipService.debugLog)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.green.opacity(0.8))
                .textSelection(.enabled)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 8))
    }

    private func closestSpeedIndex() -> Int {
        let current = settings.scrollSpeed
        return speedOptions.enumerated().min(by: {
            abs($0.element.speed - current) < abs($1.element.speed - current)
        })?.offset ?? 2
    }
}
