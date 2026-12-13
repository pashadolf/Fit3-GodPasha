import SwiftUI

/// Ambient backdrop behind Liquid Glass cards so translucent materials show subtle depth.
struct LiquidGlassBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color(red: 0.05, green: 0.07, blue: 0.14), Color(red: 0.08, green: 0.10, blue: 0.18), Color(red: 0.04, green: 0.06, blue: 0.11)]
                    : [Color(red: 0.92, green: 0.95, blue: 0.99), Color(red: 0.95, green: 0.96, blue: 0.99), Color(red: 0.90, green: 0.94, blue: 0.98)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [Color.blue.opacity(colorScheme == .dark ? 0.20 : 0.14), .clear],
                center: .topTrailing,
                startRadius: 20,
                endRadius: 380
            )
            RadialGradient(
                colors: [Color.mint.opacity(colorScheme == .dark ? 0.14 : 0.12), .clear],
                center: .bottomLeading,
                startRadius: 20,
                endRadius: 360
            )
        }
        .ignoresSafeArea()
    }
}

/// Unified Apple Liquid Glass button style compatible with iOS 17+ (no iOS 26+ APIs).
struct LiquidGlassButtonStyle: ButtonStyle {
    enum Tone {
        case neutral
        case prominent(Color)
    }

    var tone: Tone = .neutral

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .foregroundStyle(foregroundColor)
            .background(backgroundView)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [.white.opacity(0.45), .white.opacity(0.10)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.08), radius: 6, x: 0, y: 3)
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.spring(response: 0.25, dampingFraction: 0.75), value: configuration.isPressed)
    }

    private var foregroundColor: Color {
        switch tone {
        case .neutral: return .primary
        case .prominent: return .white
        }
    }

    @ViewBuilder
    private var backgroundView: some View {
        switch tone {
        case .neutral:
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.regularMaterial)
        case .prominent(let color):
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [color, color.opacity(0.82)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        }
    }
}
