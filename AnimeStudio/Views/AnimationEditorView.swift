import SwiftUI

struct AnimationEditorView: View {
    let project: StudioProject
    @Environment(\.dismiss) private var dismiss
    @State private var selectedFrame = 3
    @State private var selectedTool: CanvasTool = .brush
    @State private var isPlaying = false
    @State private var showingTween = false
    @State private var showingLayerPanel = false

    var body: some View {
        GeometryReader { geometry in
            let landscape = geometry.size.width > geometry.size.height
            ZStack {
                StudioTheme.background.ignoresSafeArea()
                if landscape {
                    landscapeLayout
                } else {
                    portraitLayout
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showingTween) {
            TweenControlsSheet()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingLayerPanel) {
            LayerPanelSheet()
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
    }

    private var portraitLayout: some View {
        VStack(spacing: 0) {
            EditorHeader(project: project) { dismiss() }
                .padding(.horizontal, 16)
                .padding(.top, 4)
            CanvasStage(project: project, selectedFrame: selectedFrame, isPlaying: isPlaying)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, 8)
            ToolDock(selectedTool: $selectedTool, vertical: false) { tool in
                if tool == .layers { showingLayerPanel = true }
            }
            .padding(.vertical, 5)
            TimelineStrip(project: project, selectedFrame: $selectedFrame)
                .frame(height: 102)
            PlaybackBar(selectedFrame: $selectedFrame, frameCount: project.frameCount, isPlaying: $isPlaying) {
                showingTween = true
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 8)
        }
    }

    private var landscapeLayout: some View {
        VStack(spacing: 0) {
            EditorHeader(project: project) { dismiss() }
                .padding(.horizontal, 16)
                .frame(height: 48)
            HStack(spacing: 12) {
                VStack(spacing: 6) {
                    CanvasStage(project: project, selectedFrame: selectedFrame, isPlaying: isPlaying)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    ToolDock(selectedTool: $selectedTool, vertical: false) { tool in
                        if tool == .layers { showingLayerPanel = true }
                    }
                    .frame(height: 50)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                VStack(spacing: 8) {
                    Text("КАДРЫ")
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .tracking(1.5)
                        .foregroundStyle(StudioTheme.secondary)
                    VerticalFrameRail(project: project, selectedFrame: $selectedFrame)
                    Rectangle().fill(StudioTheme.border).frame(height: 1)
                    Button { showingTween = true } label: {
                        VStack(spacing: 5) {
                            Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                                .font(.system(size: 16, weight: .semibold))
                            Text("Движение")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .foregroundStyle(StudioTheme.accent)
                        .frame(maxWidth: .infinity).padding(.vertical, 9)
                        .background(StudioTheme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    }
                    PlaybackBar(selectedFrame: $selectedFrame, frameCount: project.frameCount, isPlaying: $isPlaying) {
                        showingTween = true
                    }
                    .frame(width: 104)
                }
                .padding(10)
                .frame(width: 126)
                .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(StudioTheme.border, lineWidth: 1))
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
        }
    }
}

private struct EditorHeader: View {
    let project: StudioProject
    let back: () -> Void

    var body: some View {
        HStack(spacing: 11) {
            Button(action: back) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(StudioTheme.text)
                    .frame(width: 38, height: 38)
                    .background(StudioTheme.surface, in: Circle())
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(project.title)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(StudioTheme.text)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    Circle().fill(StudioTheme.accent).frame(width: 5, height: 5)
                    Text("Сохранено")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(StudioTheme.secondary)
                }
            }
            Spacer(minLength: 4)
            HStack(spacing: 6) {
                Image(systemName: "rectangle.expand.vertical")
                Text("\(project.canvasWidth) × \(project.canvasHeight)")
                    .lineLimit(1)
            }
            .font(.system(size: 9, weight: .semibold, design: .rounded))
            .foregroundStyle(StudioTheme.secondary)
            .padding(.horizontal, 9).padding(.vertical, 7)
            .background(StudioTheme.surface, in: Capsule())
            Button {} label: {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(StudioTheme.text)
                    .frame(width: 36, height: 36)
            }
            .accessibilityLabel("Экспорт")
        }
    }
}

private struct CanvasStage: View {
    let project: StudioProject
    let selectedFrame: Int
    let isPlaying: Bool

    var body: some View {
        GeometryReader { proxy in
            let ratio = CGFloat(project.canvasWidth) / CGFloat(max(project.canvasHeight, 1))
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(StudioTheme.canvas)
                    .shadow(color: .black.opacity(0.25), radius: 18, y: 8)
                ArtworkPreview(kind: project.artwork)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .padding(5)
                VStack(alignment: .leading, spacing: 4) {
                    Text(isPlaying ? "ПРЕДПРОСМОТР" : "КАДР \(String(format: "%02d", selectedFrame + 1))")
                        .font(.system(size: 8, weight: .black, design: .rounded))
                        .tracking(1.3)
                        .foregroundStyle(StudioTheme.text)
                        .padding(.horizontal, 8).padding(.vertical, 6)
                        .background(.black.opacity(0.48), in: Capsule())
                    Spacer()
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                        Text("100%")
                    }
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundStyle(StudioTheme.text)
                    .padding(.horizontal, 8).padding(.vertical, 6)
                    .background(.black.opacity(0.42), in: Capsule())
                }
                .padding(14)
            }
            .frame(width: min(proxy.size.width - 24, proxy.size.height * ratio), height: min(proxy.size.height - 8, (proxy.size.width - 24) / ratio))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct ToolDock: View {
    @Binding var selectedTool: CanvasTool
    let vertical: Bool
    let onSelect: (CanvasTool) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                ForEach(CanvasTool.allCases) { tool in
                    Button {
                        selectedTool = tool
                        onSelect(tool)
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: tool.symbol)
                                .font(.system(size: 14, weight: .semibold))
                            if vertical || tool == selectedTool {
                                Text(tool.rawValue)
                                    .font(.system(size: 11, weight: .semibold))
                            }
                        }
                        .foregroundStyle(selectedTool == tool ? StudioTheme.background : StudioTheme.secondary)
                        .padding(.horizontal, 12).frame(height: 38)
                        .background(selectedTool == tool ? StudioTheme.accent : StudioTheme.surface, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Rectangle().fill(StudioTheme.border).frame(width: 1, height: 22).padding(.horizontal, 2)
                Button {} label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(StudioTheme.secondary)
                        .frame(width: 36, height: 36)
                        .background(StudioTheme.surface, in: Circle())
                }
                .accessibilityLabel("Отменить")
            }
            .padding(.horizontal, 16)
        }
    }
}

private struct TimelineStrip: View {
    let project: StudioProject
    @Binding var selectedFrame: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                HStack(spacing: 7) {
                    Text("ТАЙМЛАЙН")
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .tracking(1.5)
                        .foregroundStyle(StudioTheme.secondary)
                    Text("\(project.frameRate) FPS")
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .foregroundStyle(StudioTheme.accent)
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(StudioTheme.accent.opacity(0.10), in: Capsule())
                }
                Spacer()
                Text("\(project.frameCount) кадров")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(StudioTheme.secondary)
                Button {} label: {
                    Image(systemName: "plus.square.on.square")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(StudioTheme.secondary)
                }
                .accessibilityLabel("Дублировать кадр")
                Button {} label: {
                    Image(systemName: "trash")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(StudioTheme.muted)
                }
                .accessibilityLabel("Удалить кадр")
            }
            .padding(.horizontal, 17)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(0..<8, id: \.self) { index in
                        FrameTile(index: index, selected: selectedFrame == index, artwork: project.artwork) {
                            selectedFrame = index
                        }
                    }
                    Button { selectedFrame += 1 } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(StudioTheme.accent)
                            .frame(width: 48, height: 48)
                            .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(StudioTheme.border, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 2)
            }
        }
    }
}

private struct FrameTile: View {
    let index: Int
    let selected: Bool
    let artwork: ArtworkKind
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                ArtworkPreview(kind: artwork)
                    .frame(width: 49, height: 38)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                    .overlay(alignment: .topTrailing) {
                        if index == 3 || index == 5 {
                            Circle().fill(StudioTheme.violet).frame(width: 5, height: 5).padding(4)
                        }
                    }
                Text(String(format: "%02d", index + 1))
                    .font(.system(size: 8, weight: selected ? .bold : .medium, design: .rounded))
                    .foregroundStyle(selected ? StudioTheme.accent : StudioTheme.muted)
            }
            .padding(4)
            .background(selected ? StudioTheme.accent.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(selected ? StudioTheme.accent : .clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }
}

private struct VerticalFrameRail: View {
    let project: StudioProject
    @Binding var selectedFrame: Int

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: 7) {
                ForEach(0..<8, id: \.self) { index in
                    Button { selectedFrame = index } label: {
                        VStack(spacing: 3) {
                            ArtworkPreview(kind: project.artwork)
                                .frame(width: 68, height: 42)
                                .clipShape(RoundedRectangle(cornerRadius: 7))
                            Text(String(format: "%02d", index + 1))
                                .font(.system(size: 8, weight: .bold, design: .rounded))
                                .foregroundStyle(selectedFrame == index ? StudioTheme.accent : StudioTheme.muted)
                        }
                        .padding(3)
                        .background(selectedFrame == index ? StudioTheme.accent.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 9))
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(selectedFrame == index ? StudioTheme.accent : .clear, lineWidth: 1.3))
                    }
                    .buttonStyle(.plain)
                }
                Button { selectedFrame += 1 } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(StudioTheme.accent)
                        .frame(width: 68, height: 32)
                        .background(StudioTheme.raised, in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct PlaybackBar: View {
    @Binding var selectedFrame: Int
    let frameCount: Int
    @Binding var isPlaying: Bool
    let openTween: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Button { selectedFrame = max(0, selectedFrame - 1) } label: {
                Image(systemName: "backward.end.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(StudioTheme.secondary)
            }
            Button { selectedFrame = max(0, selectedFrame - 1) } label: {
                Image(systemName: "chevron.left.2")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(StudioTheme.text)
            }
            Button { isPlaying.toggle() } label: {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(StudioTheme.background)
                    .frame(width: 38, height: 38)
                    .background(StudioTheme.accent, in: Circle())
            }
            Button { selectedFrame += 1 } label: {
                Image(systemName: "chevron.right.2")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(StudioTheme.text)
            }
            Button { selectedFrame = max(0, frameCount - 1) } label: {
                Image(systemName: "forward.end.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(StudioTheme.secondary)
            }
            Spacer(minLength: 4)
            Button(action: openTween) {
                HStack(spacing: 6) {
                    Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                    Text("Движение")
                }
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(StudioTheme.accent)
                .padding(.horizontal, 11).padding(.vertical, 10)
                .background(StudioTheme.accent.opacity(0.09), in: Capsule())
            }
        }
        .frame(height: 45)
    }
}

private struct TweenControlsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var rotation = 18.0
    @State private var duration = 0.8
    @State private var selectedEase = "Плавно"
    private let easings = ["Ровно", "Плавно", "Разгон", "Отскок"]

    var body: some View {
        NavigationStack {
            ZStack {
                StudioTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 19) {
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 14).fill(StudioTheme.accent.opacity(0.12))
                                Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                                    .font(.system(size: 20, weight: .semibold)).foregroundStyle(StudioTheme.accent)
                            }
                            .frame(width: 46, height: 46)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Переход между кадрами")
                                    .font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(StudioTheme.text)
                                Text("Настрой движение объекта")
                                    .font(.system(size: 11, weight: .medium)).foregroundStyle(StudioTheme.secondary)
                            }
                        }
                        MotionPathPreview()
                            .frame(height: 90)
                        VStack(spacing: 15) {
                            ValueSliderRow(title: "Поворот", value: $rotation, range: -360...360, suffix: "°", icon: "rotate.right")
                            ValueSliderRow(title: "Длительность", value: $duration, range: 0.1...2.0, suffix: "с", icon: "timer")
                        }
                        VStack(alignment: .leading, spacing: 9) {
                            HStack {
                                Text("ПЛАВНОСТЬ")
                                Spacer()
                                Button {} label: {
                                    HStack(spacing: 4) {
                                        Text("Кривая")
                                        Image(systemName: "arrow.up.right")
                                    }
                                    .font(.system(size: 10, weight: .bold)).foregroundStyle(StudioTheme.violet)
                                }
                            }
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .tracking(1.1).foregroundStyle(StudioTheme.secondary)
                            HStack(spacing: 7) {
                                ForEach(easings, id: \.self) { easing in
                                    Button { selectedEase = easing } label: {
                                        Text(easing)
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(selectedEase == easing ? StudioTheme.background : StudioTheme.secondary)
                                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                                            .background(selectedEase == easing ? StudioTheme.accent : StudioTheme.surface, in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        HStack(spacing: 10) {
                            Image(systemName: "info.circle")
                            Text("Промежуточные кадры появятся при предпросмотре. Их можно будет преобразовать в обычные кадры.")
                        }
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(StudioTheme.secondary)
                        .padding(12)
                        .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 13))
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Движение")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }.fontWeight(.semibold)
                }
            }
        }
        .tint(StudioTheme.accent)
    }
}

private struct ValueSliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let suffix: String
    let icon: String

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 7) {
                Image(systemName: icon).foregroundStyle(StudioTheme.accent).frame(width: 16)
                Text(title).foregroundStyle(StudioTheme.text)
                Spacer()
                Text("\(value, specifier: "%.1f")\(suffix)")
                    .monospacedDigit().foregroundStyle(StudioTheme.secondary)
            }
            .font(.system(size: 11, weight: .semibold))
            Slider(value: $value, in: range)
                .tint(StudioTheme.accent)
        }
    }
}

private struct MotionPathPreview: View {
    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            ZStack {
                RoundedRectangle(cornerRadius: 15).fill(StudioTheme.surface)
                Path { path in
                    path.move(to: CGPoint(x: 24, y: height * 0.72))
                    path.addCurve(to: CGPoint(x: width - 28, y: height * 0.30), control1: CGPoint(x: width * 0.35, y: height * 0.14), control2: CGPoint(x: width * 0.62, y: height * 0.92))
                }
                .stroke(StudioTheme.violet.opacity(0.85), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                Circle().fill(StudioTheme.accent).frame(width: 11, height: 11).position(x: 24, y: height * 0.72)
                Circle().fill(StudioTheme.pink).frame(width: 11, height: 11).position(x: width - 28, y: height * 0.30)
                Image(systemName: "circle.fill")
                    .font(.system(size: 11)).foregroundStyle(.white)
                    .position(x: width * 0.52, y: height * 0.42)
                HStack {
                    Text("СТАРТ")
                    Spacer()
                    Text("ФИНИШ")
                }
                .font(.system(size: 8, weight: .heavy, design: .rounded))
                .tracking(1.1).foregroundStyle(StudioTheme.secondary)
                .padding(.horizontal, 14).padding(.bottom, 9)
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
    }
}

private struct LayerPanelSheet: View {
    @Environment(\.dismiss) private var dismiss
    private let layerNames = ["Персонаж", "Передний план", "Фон"]

    var body: some View {
        NavigationStack {
            ZStack {
                StudioTheme.background.ignoresSafeArea()
                VStack(spacing: 8) {
                    ForEach(Array(layerNames.enumerated()), id: \.offset) { item in
                        let index = item.offset
                        let name = item.element
                        HStack(spacing: 12) {
                            Image(systemName: index == 0 ? "person.crop.square" : index == 1 ? "mountain.2" : "sun.max")
                                .foregroundStyle(index == 0 ? StudioTheme.accent : StudioTheme.secondary)
                                .frame(width: 28)
                            Text(name).font(.system(size: 13, weight: .semibold)).foregroundStyle(StudioTheme.text)
                            Spacer()
                            Image(systemName: "eye.fill").foregroundStyle(StudioTheme.secondary)
                            Image(systemName: "line.3.horizontal").foregroundStyle(StudioTheme.muted)
                        }
                        .padding(14)
                        .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 13))
                    }
                    Button {} label: {
                        Label("Добавить слой", systemImage: "plus")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(StudioTheme.accent)
                            .frame(maxWidth: .infinity).padding(.vertical, 13)
                            .background(StudioTheme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 13))
                    }
                    Spacer(minLength: 0)
                }
                .padding(18)
            }
            .navigationTitle("Слои")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Готово") { dismiss() } }
            }
        }
        .tint(StudioTheme.accent)
    }
}
