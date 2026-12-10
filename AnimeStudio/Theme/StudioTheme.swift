import SwiftUI

enum StudioTheme {
    static let background = Color(hex: 0x101116)
    static let surface = Color(hex: 0x191A21)
    static let raised = Color(hex: 0x22232B)
    static let border = Color.white.opacity(0.075)
    static let text = Color(hex: 0xF4F1F7)
    static let secondary = Color(hex: 0x92919D)
    static let muted = Color(hex: 0x656570)
    static let accent = Color(hex: 0xC8F36A)
    static let violet = Color(hex: 0xA899FF)
    static let pink = Color(hex: 0xFF91B9)
    static let canvas = Color(hex: 0xF4EFE8)
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

extension View {
    func studioCard() -> some View {
        background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(StudioTheme.border, lineWidth: 1))
    }
}
