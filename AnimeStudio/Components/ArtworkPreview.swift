import SwiftUI

/// Small, vector-only sample artwork for project cards and the editor placeholder.
/// Replace this view with an engine-backed canvas without changing the surrounding UI.
struct ArtworkPreview: View {
    let kind: ArtworkKind

    private var colors: [Color] {
        switch kind {
        case .moon: [Color(hex: 0x26294C), Color(hex: 0x665A93), Color(hex: 0xF3A989)]
        case .garden: [Color(hex: 0xB5D8C3), Color(hex: 0x6D9B84), Color(hex: 0xF4C1A3)]
        case .comet: [Color(hex: 0x273954), Color(hex: 0x5486A7), Color(hex: 0xE3A3A6)]
        case .blank: [Color(hex: 0xF4EFE8), Color(hex: 0xF4EFE8), Color(hex: 0xF4EFE8)]
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                if kind != .blank {
                    Circle()
                        .fill(Color(hex: 0xFFF0D4).opacity(0.82))
                        .frame(width: size.width * 0.28)
                        .position(x: size.width * 0.76, y: size.height * 0.25)
                    Circle().stroke(.white.opacity(0.26), lineWidth: 1)
                        .frame(width: size.width * 0.38)
                        .position(x: size.width * 0.76, y: size.height * 0.25)
                    Image(systemName: kind == .comet ? "sparkle" : "star.fill")
                        .font(.system(size: size.width * 0.045, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .position(x: size.width * 0.22, y: size.height * 0.22)
                    Image(systemName: "sparkle")
                        .font(.system(size: size.width * 0.06, weight: .medium))
                        .foregroundStyle(.white.opacity(0.68))
                        .position(x: size.width * 0.48, y: size.height * 0.15)
                    HillShape()
                        .fill(Color(hex: kind == .garden ? 0x477964 : 0x242642).opacity(0.65))
                        .frame(height: size.height * 0.42)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                    HillShape()
                        .fill(Color(hex: kind == .garden ? 0x315E51 : 0x191B30).opacity(0.7))
                        .scaleEffect(x: -1, y: 0.72, anchor: .bottom)
                        .frame(height: size.height * 0.35)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                    TinyCharacter()
                        .frame(width: size.width * 0.28, height: size.height * 0.54)
                        .position(x: size.width * 0.47, y: size.height * 0.64)
                    if kind == .comet {
                        Capsule().fill(Color.white.opacity(0.78))
                            .frame(width: size.width * 0.24, height: 2)
                            .rotationEffect(.degrees(-27))
                            .position(x: size.width * 0.71, y: size.height * 0.40)
                    }
                } else {
                    Image(systemName: "plus")
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(StudioTheme.muted)
                }
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        }
    }
}

private struct TinyCharacter: View {
    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            ZStack {
                Ellipse().fill(Color(hex: 0x312946)).frame(width: w * 0.56, height: h * 0.37).offset(y: h * 0.30)
                Capsule().fill(Color(hex: 0xE9A68D)).frame(width: w * 0.15, height: h * 0.30).offset(x: -w * 0.13, y: h * 0.31)
                Capsule().fill(Color(hex: 0xE9A68D)).frame(width: w * 0.15, height: h * 0.30).offset(x: w * 0.13, y: h * 0.31)
                Ellipse().fill(Color(hex: 0xF4C9B6)).frame(width: w * 0.76, height: h * 0.56).offset(y: -h * 0.05)
                Ellipse().fill(Color(hex: 0x332841)).frame(width: w * 0.86, height: h * 0.54).offset(y: -h * 0.20)
                Ellipse().fill(Color(hex: 0x332841)).frame(width: w * 0.54, height: h * 0.22).offset(y: -h * 0.38)
                Circle().fill(Color(hex: 0x31243A)).frame(width: w * 0.07).offset(x: -w * 0.14, y: -h * 0.02)
                Circle().fill(Color(hex: 0x31243A)).frame(width: w * 0.07).offset(x: w * 0.14, y: -h * 0.02)
                Capsule().fill(Color(hex: 0xC96F78)).frame(width: w * 0.11, height: h * 0.025).offset(y: h * 0.09)
                Circle().fill(Color(hex: 0xF0A7A5).opacity(0.65)).frame(width: w * 0.12).offset(x: -w * 0.23, y: h * 0.07)
                Circle().fill(Color(hex: 0xF0A7A5).opacity(0.65)).frame(width: w * 0.12).offset(x: w * 0.23, y: h * 0.07)
            }
            .frame(width: w, height: h)
        }
    }
}

private struct HillShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY * 0.48))
        path.addCurve(to: CGPoint(x: rect.maxX, y: rect.maxY * 0.25), control1: CGPoint(x: rect.width * 0.25, y: rect.height * 0.10), control2: CGPoint(x: rect.width * 0.64, y: rect.height * 0.80))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
