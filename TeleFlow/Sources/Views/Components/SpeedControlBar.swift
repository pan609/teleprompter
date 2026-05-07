import SwiftUI

struct SpeedControlBar: View {
    @Bindable var settings: PrompterSettings

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("速度")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.gray)

                Spacer()

                Text("\(Int(settings.scrollSpeed)) pt/s")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.white)
            }

            Slider(
                value: $settings.scrollSpeed,
                in: 10...200,
                step: 5
            )
            .tint(Color.accentTeal)

            HStack(spacing: 8) {
                ForEach(PrompterSettings.speedPresets, id: \.speed) { preset in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            settings.scrollSpeed = preset.speed
                        }
                    } label: {
                        Text(preset.name)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(
                                abs(settings.scrollSpeed - preset.speed) < 5 ? .white : .gray
                            )
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                abs(settings.scrollSpeed - preset.speed) < 5
                                    ? Color.accentTeal
                                    : Color.surfaceSecondary,
                                in: Capsule()
                            )
                    }
                }
            }
        }
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}

