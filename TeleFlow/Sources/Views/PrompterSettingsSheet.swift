import SwiftUI

struct PrompterSettingsSheet: View {
    @Bindable var settings: PrompterSettings
    @Environment(\.dismiss) private var dismiss

    private let colorOptions: [(name: String, hex: String)] = [
        ("白色", "#FFFFFF"),
        ("柔白", "#F5F5DC"),
        ("浅灰", "#CCCCCC"),
        ("浅蓝", "#87CEEB"),
        ("浅绿", "#90EE90"),
        ("浅黄", "#FFFACD"),
    ]

    private let bgColorOptions: [(name: String, hex: String)] = [
        ("纯黑", "#000000"),
        ("深灰", "#1C1C1E"),
        ("深蓝", "#0D1B2A"),
        ("深绿", "#0B3D0B"),
        ("深紫", "#1A0A2E"),
        ("深红", "#2D0A0A"),
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                Color.prompterBackground.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 24) {
                        speedSection
                        fontSection
                        colorSection
                        modeSection
                        focusSection
                        textAreaSection
                    }
                    .padding(16)
                }
            }
            .navigationTitle("提词设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        settings.save()
                        dismiss()
                    }
                    .foregroundStyle(Color.accentTeal)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Sections

    private var speedSection: some View {
        settingsCard(title: "滚动速度") {
            SpeedControlBar(settings: settings)
        }
    }

    private var fontSection: some View {
        settingsCard(title: "文字") {
            VStack(spacing: 16) {
                settingsRow(label: "字体大小", value: "\(Int(settings.fontSize))") {
                    Slider(value: $settings.fontSize, in: 16...72, step: 2)
                        .tint(Color.accentTeal)
                }

                settingsRow(label: "行间距", value: "\(Int(settings.lineSpacing))") {
                    Slider(value: $settings.lineSpacing, in: 0...40, step: 2)
                        .tint(Color.accentTeal)
                }

                settingsRow(label: "边距", value: "\(Int(settings.horizontalPadding))") {
                    Slider(value: $settings.horizontalPadding, in: 8...80, step: 4)
                        .tint(Color.accentTeal)
                }

                HStack {
                    Text("对齐方式")
                        .font(.subheadline)
                        .foregroundStyle(.white)

                    Spacer()

                    Picker("对齐", selection: $settings.textAlignment) {
                        Image(systemName: "text.alignleft").tag(TextAlignment.leading)
                        Image(systemName: "text.aligncenter").tag(TextAlignment.center)
                        Image(systemName: "text.alignright").tag(TextAlignment.trailing)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 160)
                }
            }
        }
    }

    private var colorSection: some View {
        settingsCard(title: "颜色") {
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("文字颜色")
                        .font(.subheadline)
                        .foregroundStyle(.white)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 8) {
                        ForEach(colorOptions, id: \.hex) { option in
                            colorCircle(
                                hex: option.hex,
                                isSelected: settings.textColorHex == option.hex
                            ) {
                                settings.textColorHex = option.hex
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("背景颜色")
                        .font(.subheadline)
                        .foregroundStyle(.white)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 8) {
                        ForEach(bgColorOptions, id: \.hex) { option in
                            colorCircle(
                                hex: option.hex,
                                isSelected: settings.backgroundColorHex == option.hex
                            ) {
                                settings.backgroundColorHex = option.hex
                            }
                        }
                    }
                }

                previewBox
            }
        }
    }

    private var modeSection: some View {
        settingsCard(title: "模式") {
            VStack(spacing: 12) {
                Toggle(isOn: $settings.isMirrored) {
                    Label("镜像模式", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                        .font(.subheadline)
                        .foregroundStyle(.white)
                }
                .tint(Color.accentTeal)

                Toggle(isOn: $settings.isVoiceSyncEnabled) {
                    Label("AI语音跟读", systemImage: "waveform")
                        .font(.subheadline)
                        .foregroundStyle(.white)
                }
                .tint(Color.accentTeal)

                settingsRow(label: "倒计时", value: "\(settings.countdownSeconds)秒") {
                    Stepper("", value: $settings.countdownSeconds, in: 0...10)
                        .labelsHidden()
                }
            }
        }
    }

    private var focusSection: some View {
        settingsCard(title: "焦点区域") {
            VStack(spacing: 16) {
                Toggle(isOn: $settings.focusLineEnabled) {
                    Text("启用焦点淡出")
                        .font(.subheadline)
                        .foregroundStyle(.white)
                }
                .tint(Color.accentTeal)

                if settings.focusLineEnabled {
                    settingsRow(label: "焦点位置", value: "\(Int(settings.focusLinePosition * 100))%") {
                        Slider(value: $settings.focusLinePosition, in: 0.1...0.8, step: 0.05)
                            .tint(Color.accentTeal)
                    }

                    settingsRow(label: "淡出强度", value: "\(Int(settings.fadeIntensity * 100))%") {
                        Slider(value: $settings.fadeIntensity, in: 0...1, step: 0.05)
                            .tint(Color.accentTeal)
                    }
                }
            }
        }
    }

    private var textAreaSection: some View {
        settingsCard(title: "字幕区域") {
            VStack(spacing: 16) {
                settingsRow(label: "区域高度", value: "\(Int(settings.textAreaRatio * 100))%") {
                    Slider(value: $settings.textAreaRatio, in: 0.15...1.0, step: 0.05)
                        .tint(Color.accentTeal)
                }

                if settings.textAreaRatio < 0.99 {
                    settingsRow(label: "顶部偏移", value: "\(Int(settings.textAreaTopRatio * 100))%") {
                        Slider(
                            value: $settings.textAreaTopRatio,
                            in: 0...(1.0 - settings.textAreaRatio),
                            step: 0.05
                        )
                        .tint(Color.accentTeal)
                    }
                }

                Text("调整字幕在屏幕中占据的区域\n在边录边提模式中，可拖拽分隔线快速调整")
                    .font(.caption)
                    .foregroundStyle(.gray)
            }
        }
    }

    // MARK: - Components

    private func settingsCard(title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.white)

            content()
        }
        .padding(16)
        .background(Color.surfaceElevated, in: RoundedRectangle(cornerRadius: 16))
    }

    private func settingsRow(label: String, value: String, @ViewBuilder control: () -> some View) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text(label)
                    .font(.subheadline)
                    .foregroundStyle(.white)
                Spacer()
                Text(value)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.gray)
            }
            control()
        }
    }

    private func colorCircle(hex: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Circle()
                .fill(Color(hex: hex))
                .frame(width: 36, height: 36)
                .overlay(
                    Circle()
                        .stroke(isSelected ? Color.accentTeal : Color.clear, lineWidth: 3)
                )
                .overlay(
                    Circle()
                        .stroke(Color.white.opacity(0.2), lineWidth: 1)
                )
        }
    }

    private var previewBox: some View {
        VStack {
            Text("预览效果")
                .font(.caption)
                .foregroundStyle(.gray)

            Text("这是一段提词器预览文字\n用来展示当前的颜色搭配")
                .font(.system(size: settings.fontSize * 0.5, weight: .medium))
                .foregroundStyle(settings.textColor)
                .lineSpacing(settings.lineSpacing * 0.5)
                .multilineTextAlignment(settings.textAlignment)
                .padding(12)
                .frame(maxWidth: .infinity)
                .background(settings.backgroundColor, in: RoundedRectangle(cornerRadius: 10))
        }
    }
}
