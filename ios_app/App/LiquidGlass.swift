import SwiftUI

/// Lightweight system grouped background so scrolling stays 120Hz silky smooth
/// and native iOS 26 Liquid Glass TabBar / NavigationBar scroll-edge effects render cleanly.
struct LiquidGlassBackground: View {
    var body: some View {
        Color(.systemGroupedBackground)
            .ignoresSafeArea()
    }
}

/// Unified Liquid Glass button style for interactive controls.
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
                    .stroke(strokeColor, lineWidth: 0.75)
            )
            .shadow(color: Color.black.opacity(0.08), radius: 6, x: 0, y: 3)
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.spring(response: 0.25, dampingFraction: 0.75), value: configuration.isPressed)
    }

    private var strokeColor: Color {
        switch tone {
        case .neutral: return Color.primary.opacity(0.06)
        case .prominent: return Color.white.opacity(0.35)
        }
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
            NeutralGlassFill()
        case .prominent(let color):
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [color, color.opacity(0.84)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        }
    }
}

private struct NeutralGlassFill: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(colorScheme == .dark ? Color(.tertiarySystemGroupedBackground) : Color(white: 0.965))
    }
}
