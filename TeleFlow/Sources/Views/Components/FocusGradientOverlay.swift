import SwiftUI

struct FocusGradientOverlay: View {
    let backgroundColor: Color
    let focusPosition: CGFloat
    let intensity: CGFloat

    var body: some View {
        GeometryReader { geo in
            let height = geo.size.height
            let focusY = height * focusPosition
            let bandHeight: CGFloat = 80

            VStack(spacing: 0) {
                LinearGradient(
                    colors: [
                        backgroundColor.opacity(intensity),
                        backgroundColor.opacity(intensity * 0.3),
                        .clear
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: max(0, focusY - bandHeight / 2))

                Color.clear
                    .frame(height: bandHeight)

                LinearGradient(
                    colors: [
                        .clear,
                        backgroundColor.opacity(intensity * 0.3),
                        backgroundColor.opacity(intensity),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: max(0, height - focusY - bandHeight / 2))
            }
        }
        .allowsHitTesting(false)
    }
}
