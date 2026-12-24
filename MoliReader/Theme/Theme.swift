import SwiftUI

enum MoliTheme {
    // White & Red Palette
    static let crimson = Color(hex: 0xE12536)
    static let crimsonDeep = Color(hex: 0xC81E2E)
    static let crimsonDark = Color(hex: 0xFF4252)
    static let crimsonSoft = Color(hex: 0xE12536).opacity(0.10)

    static let canvasLight = Color(hex: 0xF7F7F9)
    static let surfaceLight = Color(hex: 0xFFFFFF)
    static let inkPrimary = Color(hex: 0x18181B)
    static let inkSecondary = Color(hex: 0x6B7280)
    static let inkTertiary = Color(hex: 0x9CA3AF)
}

extension Color {
    init(hex: UInt, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

/// Liquid Glass chrome strictly for L1-L3 floating bars, docks, popovers & sheets (NEVER L0 prose canvas).
struct LiquidGlassModifier: ViewModifier {
    var cornerRadius: CGFloat = 22
    var reduceTransparency: Bool = false
    var isDark: Bool = false

    func body(content: Content) -> some View {
        content
            .background {
                if reduceTransparency {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(isDark ? Color(hex: 0x1E2028) : Color.white)
                } else {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                        .overlay {
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .fill(isDark ? Color.black.opacity(0.28) : Color.white.opacity(0.55))
                        }
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                isDark ? Color.white.opacity(0.22) : Color.white.opacity(0.88),
                                isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.08)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.75
                    )
            }
            .shadow(color: Color.black.opacity(isDark ? 0.35 : 0.08), radius: 14, x: 0, y: 6)
    }
}

extension View {
    func liquidGlass(cornerRadius: CGFloat = 22, reduceTransparency: Bool = false, isDark: Bool = false) -> some View {
        modifier(LiquidGlassModifier(cornerRadius: cornerRadius, reduceTransparency: reduceTransparency, isDark: isDark))
    }
}

/// P2-9: 0ms Tactile press feedback (apple-design + csuyincs Tactile archetype)
struct TactileButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.97
    var haptic: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1.0)
            .opacity(configuration.isPressed ? 0.88 : 1.0)
            .animation(.easeOut(duration: 0.10), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed && haptic {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
            }
    }
}
