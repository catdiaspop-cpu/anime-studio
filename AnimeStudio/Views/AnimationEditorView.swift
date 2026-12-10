import Combine
import SwiftUI

struct AnimationEditorView: View {
    @State private var project: StudioProject
    @State private var selectedFrame = 0
    @State private var selectedTool: CanvasTool = .brush
    @State private var isPlaying = false
    @State private var showingTween = false
    @State private var showingLayerPanel = false
    @State private var undoStack: [StudioProject] = []
    @State private var playbackTicks = 0

    @Environment(\.dismiss) private var dismiss
    private let playbackTimer = Timer.publish(every: 1.0 / 24.0, on: .main, in: .common).autoconnect()
    let onUpdate: (StudioProject) -> Void

    init(project: StudioProject, onUpdate: @escaping (StudioProject) -> Void) {
        _project = State(initialValue: project)
        self.onUpdate = onUpdate
    }

    private var clampedFrame: Int {
        min(max(selectedFrame, 0), max(project.frames.count - 1, 0))
    }

    private var tweenSourceFrame: Int? {
        guard let tween = project.motionTween,
              selectedFrame >= tween.startFrame,
              selectedFrame <= tween.endFrame else { return nil }
        return min(max(tween.startFrame, 0), max(project.frames.count - 1, 0))
    }

    private var visibleStrokes: [DrawingStroke] {
        guard let source = tweenSourceFrame, project.frames.indices.contains(source) else {
            return project.frames[safe: clampedFrame]?.strokes ?? []
        }
        return project.frames[source].strokes
    }

    private var motionTranslation: NormalizedPoint {
        guard let tween = project.motionTween, tweenSourceFrame != nil else {
            return NormalizedPoint(x: 0, y: 0)
        }
        let position = tween.position(at: Double(selectedFrame))
        return NormalizedPoint(x: position.x - tween.path.start.x, y: position.y - tween.path.start.y)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                StudioTheme.background.ignoresSafeArea()
                if geometry.size.width > geometry.size.height {
                    landscapeLayout
                } else {
                    portraitLayout
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onReceive(playbackTimer) { _ in
            guard isPlaying else { playbackTicks = 0; return }
            playbackTicks += 1
            let ticksPerFrame = max(1, 24 / max(project.frameRate, 1))
            guard playbackTicks >= ticksPerFrame else { return }
            playbackTicks = 0
            selectedFrame = (clampedFrame + 1) % max(project.frames.count, 1)
        }
        .sheet(isPresented: $showingTween) {
            MotionControlsSheet(
                tween: project.motionTween ?? makeStarterTween(),
                frameCount: project.frames.count,
                onApply: { tween in
                    var updated = project
                    updated.motionTween = tween
                    commit(updated)
                }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingLayerPanel) {
            LayerPanelSheet(strokeCount: project.frames[safe: clampedFrame]?.strokes.count ?? 0)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
    }

    private var portraitLayout: some View {
        VStack(spacing: 0) {
            EditorHeader(project: project) { dismiss() }
                .padding(.horizontal, 16)
                .padding(.top, 4)
            canvas
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, 8)
            ToolDock(selectedTool: $selectedTool, onUndo: undo) { tool in
                if tool == .layers { showingLayerPanel = true }
            }
            .padding(.vertical, 5)
            TimelineStrip(
                project: project,
                selectedFrame: $selectedFrame,
                select: selectFrame,
                add: addFrame,
                duplicate: duplicateFrame,
                delete: deleteFrame
            )
            .frame(height: 105)
            PlaybackBar(
                selectedFrame: $selectedFrame,
                frameCount: project.frames.count,
                isPlaying: $isPlaying,
                openMotion: openMotion,
                addFrame: addFrame
            )
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 7)
        }
    }

    /// In landscape the timeline lives above the canvas, so the canvas gets the full useful width.
    private var landscapeLayout: some View {
        VStack(spacing: 0) {
            EditorHeader(project: project) { dismiss() }
                .padding(.horizontal, 16)
                .frame(height: 46)
            TimelineStrip(
                project: project,
                selectedFrame: $selectedFrame,
                compact: true,
                select: selectFrame,
                add: addFrame,
                duplicate: duplicateFrame,
                delete: deleteFrame
            )
            .frame(height: 81)
            HStack(spacing: 10) {
                VStack(spacing: 5) {
                    canvas.frame(maxWidth: .infinity, maxHeight: .infinity)
                    ToolDock(selectedTool: $selectedTool, onUndo: undo) { tool in
                        if tool == .layers { showingLayerPanel = true }
                    }
                    .frame(height: 43)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                LandscapeControlRail(
                    selectedFrame: $selectedFrame,
                    frameCount: project.frames.count,
                    isPlaying: $isPlaying,
                    openMotion: openMotion,
                    addFrame: addFrame
                )
                .frame(width: 94)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
    }

    private var canvas: some View {
        CanvasStage(
            project: project,
            selectedFrame: clampedFrame,
            isPlaying: isPlaying,
            strokes: visibleStrokes,
            motionTranslation: motionTranslation,
            activeTool: (selectedTool == .brush || selectedTool == .eraser) ? selectedTool : nil,
            onStroke: commitStroke,
            onErase: eraseStrokes
        )
    }

    private func commit(_ updated: StudioProject, registerUndo: Bool = true) {
        guard updated != project else { return }
        if registerUndo {
            undoStack.append(project)
            if undoStack.count > 30 { undoStack.removeFirst() }
        }
        project = updated
        onUpdate(updated)
    }

    private func undo() {
        guard let previous = undoStack.popLast() else { return }
        commit(previous, registerUndo: false)
    }

    private func selectFrame(_ index: Int) {
        selectedFrame = min(max(index, 0), max(project.frames.count - 1, 0))
    }

    private func addFrame() {
        var updated = project
        let insertionIndex = min(clampedFrame + 1, updated.frames.count)
        updated.frames.insert(AnimationFrame(), at: insertionIndex)
        shiftTweenFrames(afterInsertingAt: insertionIndex, in: &updated)
        selectedFrame = insertionIndex
        commit(updated)
    }

    private func duplicateFrame() {
        guard project.frames.indices.contains(clampedFrame) else { return }
        let copiedStrokes: [DrawingStroke]
        if tweenSourceFrame != nil {
            copiedStrokes = visibleStrokes.map { stroke in
                var copy = stroke
                copy.points = stroke.points.map { $0.translated(by: motionTranslation) }
                return copy
            }
        } else {
            copiedStrokes = project.frames[clampedFrame].strokes
        }
        var updated = project
        let insertionIndex = clampedFrame + 1
        updated.frames.insert(AnimationFrame(strokes: copiedStrokes), at: insertionIndex)
        shiftTweenFrames(afterInsertingAt: insertionIndex, in: &updated)
        selectedFrame = insertionIndex
        commit(updated)
    }

    private func deleteFrame() {
        guard project.frames.count > 1 else { return }
        var updated = project
        updated.frames.remove(at: clampedFrame)
        if var tween = updated.motionTween {
            if tween.startFrame == clampedFrame || tween.endFrame == clampedFrame {
                updated.motionTween = nil
            } else {
                if clampedFrame < tween.startFrame { tween.startFrame -= 1 }
                if clampedFrame < tween.endFrame { tween.endFrame -= 1 }
                updated.motionTween = tween
            }
        }
        selectedFrame = min(clampedFrame, updated.frames.count - 1)
        commit(updated)
    }

    private func shiftTweenFrames(afterInsertingAt index: Int, in project: inout StudioProject) {
        guard var tween = project.motionTween else { return }
        if index <= tween.startFrame { tween.startFrame += 1 }
        if index <= tween.endFrame { tween.endFrame += 1 }
        project.motionTween = tween
    }

    private func commitStroke(_ points: [NormalizedPoint]) {
        guard points.count > 1, project.frames.indices.contains(clampedFrame) else { return }
        var updated = project
        updated.frames[clampedFrame].strokes.append(DrawingStroke(points: points))
        commit(updated)
    }

    private func eraseStrokes(along points: [NormalizedPoint]) {
        guard project.frames.indices.contains(clampedFrame), !points.isEmpty else { return }
        var updated = project
        let radius = 0.035
        updated.frames[clampedFrame].strokes.removeAll { stroke in
            stroke.points.contains { strokePoint in
                points.contains { erasePoint in
                    let dx = strokePoint.x - erasePoint.x
                    let dy = strokePoint.y - erasePoint.y
                    return dx * dx + dy * dy < radius * radius
                }
            }
        }
        commit(updated)
    }

    private func makeStarterTween(in document: StudioProject? = nil) -> MotionTween {
        let sourceProject = document ?? project
        let source = sourceProject.frames[safe: clampedFrame]?.strokes ?? []
        let points = source.flatMap(\.points)
        let anchor: NormalizedPoint
        if points.isEmpty {
            anchor = NormalizedPoint(x: 0.5, y: 0.5)
        } else {
            anchor = NormalizedPoint(
                x: points.map(\.x).reduce(0, +) / Double(points.count),
                y: points.map(\.y).reduce(0, +) / Double(points.count)
            )
        }
        return MotionTween.starter(from: clampedFrame, to: sourceProject.frames.count, startAt: anchor)
    }

    private func openMotion() {
        var updated = project
        let end = clampedFrame + 8
        if updated.frames.count <= end {
            updated.frames.append(contentsOf: (updated.frames.count...end).map { _ in AnimationFrame() })
        }
        commit(updated)
        showingTween = true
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
                    Text("Автосохранение включено")
                        .font(.system(size: 9, weight: .medium))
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
    let strokes: [DrawingStroke]
    let motionTranslation: NormalizedPoint
    let activeTool: CanvasTool?
    let onStroke: ([NormalizedPoint]) -> Void
    let onErase: ([NormalizedPoint]) -> Void

    var body: some View {
        GeometryReader { proxy in
            let ratio = CGFloat(project.canvasWidth) / CGFloat(max(project.canvasHeight, 1))
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(StudioTheme.canvas)
                    .shadow(color: .black.opacity(0.25), radius: 18, y: 8)
                ZStack {
                    if project.artwork != .blank {
                        ArtworkPreview(kind: project.artwork)
                    } else {
                        CanvasGrid()
                    }
                    DrawingCanvas(
                        strokes: strokes,
                        translation: motionTranslation,
                        activeTool: activeTool,
                        onStroke: onStroke,
                        onErase: onErase
                    )
                }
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

/// One immediate-mode drawing surface: strokes are rendered in a single Canvas pass, not as per-point SwiftUI views.
private struct DrawingCanvas: View {
    let strokes: [DrawingStroke]
    let translation: NormalizedPoint
    let activeTool: CanvasTool?
    let onStroke: ([NormalizedPoint]) -> Void
    let onErase: ([NormalizedPoint]) -> Void

    @State private var draft: [NormalizedPoint] = []

    var body: some View {
        GeometryReader { proxy in
            Canvas { context, size in
                StrokeRenderer.draw(strokes, in: &context, size: size, translation: translation)
                if activeTool == .brush, draft.count > 1 {
                    let preview = DrawingStroke(points: draft, colorHex: 0x28253A, width: 0.006)
                    StrokeRenderer.draw([preview], in: &context, size: size, translation: NormalizedPoint(x: 0, y: 0))
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard activeTool == .brush || activeTool == .eraser else { return }
                        let point = NormalizedPoint(x: Double(value.location.x / max(proxy.size.width, 1)), y: Double(value.location.y / max(proxy.size.height, 1)))
                        if let last = draft.last {
                            let dx = last.x - point.x
                            let dy = last.y - point.y
                            if dx * dx + dy * dy < 0.00002 { return }
                        }
                        draft.append(point)
                    }
                    .onEnded { _ in
                        guard draft.count > 1 else { draft = []; return }
                        if activeTool == .eraser {
                            onErase(draft)
                        } else {
                            onStroke(draft)
                        }
                        draft = []
                    }
            )
        }
    }
}

private enum StrokeRenderer {
    static func draw(_ strokes: [DrawingStroke], in context: inout GraphicsContext, size: CGSize, translation: NormalizedPoint) {
        for stroke in strokes where !stroke.points.isEmpty {
            var path = Path()
            for (index, point) in stroke.points.enumerated() {
                let translated = point.translated(by: translation)
            let location = CGPoint(x: CGFloat(translated.x) * size.width, y: CGFloat(translated.y) * size.height)
            if index == 0 { path.move(to: location) } else { path.addLine(to: location) }
        }
        let lineWidth = CGFloat(max(1.5, stroke.width * Double(size.width)))
        context.stroke(
            path,
            with: .color(Color(hex: stroke.colorHex)),
            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
            )
        }
    }
}

private struct CanvasGrid: View {
    var body: some View {
        GeometryReader { proxy in
            Canvas { context, size in
                let spacing: CGFloat = 24
                var lines = Path()
                stride(from: 0, through: size.width, by: spacing).forEach { x in
                    lines.move(to: CGPoint(x: x, y: 0)); lines.addLine(to: CGPoint(x: x, y: size.height))
                }
                stride(from: 0, through: size.height, by: spacing).forEach { y in
                    lines.move(to: CGPoint(x: 0, y: y)); lines.addLine(to: CGPoint(x: size.width, y: y))
                }
                context.stroke(lines, with: .color(Color(hex: 0xDCD7CF).opacity(0.34)), lineWidth: 0.5)
            }
            .background(StudioTheme.canvas)
            .overlay {
                VStack(spacing: 5) {
                    Image(systemName: "pencil.tip.crop.circle")
                        .font(.system(size: 19, weight: .light))
                    Text("Нарисуй первый кадр")
                        .font(.system(size: 10, weight: .medium))
                }
                .foregroundStyle(StudioTheme.muted.opacity(0.72))
                .allowsHitTesting(false)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}

private struct ToolDock: View {
    @Binding var selectedTool: CanvasTool
    let onUndo: () -> Void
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
                            Image(systemName: tool.symbol).font(.system(size: 14, weight: .semibold))
                            if tool == selectedTool {
                                Text(tool.rawValue).font(.system(size: 11, weight: .semibold))
                            }
                        }
                        .foregroundStyle(selectedTool == tool ? StudioTheme.background : StudioTheme.secondary)
                        .padding(.horizontal, 12).frame(height: 37)
                        .background(selectedTool == tool ? StudioTheme.accent : StudioTheme.surface, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Rectangle().fill(StudioTheme.border).frame(width: 1, height: 22).padding(.horizontal, 2)
                Button(action: onUndo) {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(StudioTheme.secondary)
                        .frame(width: 36, height: 36)
                        .background(StudioTheme.surface, in: Circle())
                }
                .accessibilityLabel("Отменить")
            }
            .padding(.horizontal, 14)
        }
    }
}

private struct TimelineStrip: View {
    let project: StudioProject
    @Binding var selectedFrame: Int
    var compact = false
    let select: (Int) -> Void
    let add: () -> Void
    let duplicate: () -> Void
    let delete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 6) {
            HStack(spacing: 7) {
                Text("КАДРЫ")
                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                    .tracking(1.4).foregroundStyle(StudioTheme.secondary)
                Text("\(project.frameRate) FPS")
                    .font(.system(size: 8, weight: .bold, design: .rounded))
                    .foregroundStyle(StudioTheme.accent)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(StudioTheme.accent.opacity(0.10), in: Capsule())
                Spacer()
                Text("\(selectedFrame + 1) / \(project.frames.count)")
                    .font(.system(size: 9, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(StudioTheme.secondary)
                Button(action: duplicate) {
                    Image(systemName: "plus.square.on.square")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(StudioTheme.secondary)
                        .frame(width: 26, height: 26)
                }
                .accessibilityLabel("Дублировать кадр")
                Button(action: delete) {
                    Image(systemName: "trash")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(StudioTheme.muted)
                        .frame(width: 24, height: 26)
                }
                .accessibilityLabel("Удалить кадр")
            }
            .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 6) {
                    ForEach(project.frames.indices, id: \.self) { index in
                        FrameTile(index: index, frame: project.frames[index], selected: selectedFrame == index, artwork: project.artwork, compact: compact) {
                            select(index)
                        }
                    }
                    Button(action: add) {
                        Image(systemName: "plus")
                            .font(.system(size: 14, weight: .semibold)).foregroundStyle(StudioTheme.accent)
                            .frame(width: compact ? 42 : 48, height: compact ? 43 : 49)
                            .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(StudioTheme.border, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Добавить кадр")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 2)
            }
        }
    }
}

private struct FrameTile: View {
    let index: Int
    let frame: AnimationFrame
    let selected: Bool
    let artwork: ArtworkKind
    let compact: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                ZStack {
                    if artwork != .blank {
                        ArtworkPreview(kind: artwork)
                    } else {
                        StudioTheme.canvas
                    }
                    Canvas { context, size in
                        StrokeRenderer.draw(frame.strokes, in: &context, size: size, translation: NormalizedPoint(x: 0, y: 0))
                    }
                }
                .frame(width: compact ? 47 : 52, height: compact ? 31 : 39)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                Text(String(format: "%02d", index + 1))
                    .font(.system(size: 8, weight: selected ? .heavy : .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(selected ? StudioTheme.accent : StudioTheme.muted)
            }
            .padding(3)
            .background(selected ? StudioTheme.accent.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(selected ? StudioTheme.accent : .clear, lineWidth: 1.3))
        }
        .buttonStyle(.plain)
    }
}

private struct PlaybackBar: View {
    @Binding var selectedFrame: Int
    let frameCount: Int
    @Binding var isPlaying: Bool
    let openMotion: () -> Void
    let addFrame: () -> Void

    var body: some View {
        HStack(spacing: 13) {
            Button { selectedFrame = max(0, selectedFrame - 1) } label: {
                Image(systemName: "backward.end.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(StudioTheme.secondary)
            }
            Button { selectedFrame = max(0, selectedFrame - 1) } label: {
                Image(systemName: "chevron.left.2").font(.system(size: 13, weight: .semibold)).foregroundStyle(StudioTheme.text)
            }
            Button { isPlaying.toggle() } label: {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 14, weight: .bold)).foregroundStyle(StudioTheme.background)
                    .frame(width: 37, height: 37).background(StudioTheme.accent, in: Circle())
            }
            Button { selectedFrame = min(frameCount - 1, selectedFrame + 1) } label: {
                Image(systemName: "chevron.right.2").font(.system(size: 13, weight: .semibold)).foregroundStyle(StudioTheme.text)
            }
            Spacer(minLength: 3)
            Button(action: openMotion) {
                HStack(spacing: 6) {
                    Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                    Text("Движение")
                }
                .font(.system(size: 11, weight: .bold)).foregroundStyle(StudioTheme.accent)
                .padding(.horizontal, 11).padding(.vertical, 10)
                .background(StudioTheme.accent.opacity(0.09), in: Capsule())
            }
            Button(action: addFrame) {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .bold)).foregroundStyle(StudioTheme.background)
                    .frame(width: 35, height: 35).background(StudioTheme.accent, in: Circle())
            }
            .accessibilityLabel("Добавить кадр")
        }
        .frame(height: 42)
    }
}

private struct LandscapeControlRail: View {
    @Binding var selectedFrame: Int
    let frameCount: Int
    @Binding var isPlaying: Bool
    let openMotion: () -> Void
    let addFrame: () -> Void

    var body: some View {
        VStack(spacing: 9) {
            Text("\(selectedFrame + 1) / \(frameCount)")
                .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(StudioTheme.secondary)
            HStack(spacing: 12) {
                Button { selectedFrame = max(0, selectedFrame - 1) } label: {
                    Image(systemName: "chevron.left").font(.system(size: 13, weight: .semibold)).foregroundStyle(StudioTheme.text)
                }
                Button { isPlaying.toggle() } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 13, weight: .bold)).foregroundStyle(StudioTheme.background)
                        .frame(width: 34, height: 34).background(StudioTheme.accent, in: Circle())
                }
                Button { selectedFrame = min(frameCount - 1, selectedFrame + 1) } label: {
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(StudioTheme.text)
                }
            }
            Button(action: openMotion) {
                VStack(spacing: 4) {
                    Image(systemName: "point.topleft.down.to.point.bottomright.curvepath").font(.system(size: 15, weight: .semibold))
                    Text("Траектория").font(.system(size: 9, weight: .bold))
                }
                .foregroundStyle(StudioTheme.accent)
                .frame(maxWidth: .infinity).padding(.vertical, 9)
                .background(StudioTheme.accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
            }
            Button(action: addFrame) {
                Label("Кадр", systemImage: "plus")
                    .font(.system(size: 10, weight: .bold)).foregroundStyle(StudioTheme.text)
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
                    .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 11))
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(maxHeight: .infinity)
        .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(StudioTheme.border, lineWidth: 1))
    }
}

private struct MotionControlsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var tween: MotionTween
    let frameCount: Int
    let onApply: (MotionTween) -> Void

    init(tween: MotionTween, frameCount: Int, onApply: @escaping (MotionTween) -> Void) {
        _tween = State(initialValue: tween)
        self.frameCount = frameCount
        self.onApply = onApply
    }

    private var endFrameBinding: Binding<Double> {
        Binding(
            get: { Double(tween.endFrame) },
            set: { tween.endFrame = min(max(Int($0.rounded()), tween.startFrame + 1), max(frameCount - 1, tween.startFrame + 1)) }
        )
    }

    var body: some View {
        NavigationStack {
            ZStack {
                StudioTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 11) {
                            Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                                .font(.system(size: 19, weight: .semibold)).foregroundStyle(StudioTheme.accent)
                                .frame(width: 43, height: 43)
                                .background(StudioTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 13))
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Движение рисунка")
                                    .font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(StudioTheme.text)
                                Text("Перетаскивай точки, чтобы задать траекторию")
                                    .font(.system(size: 10, weight: .medium)).foregroundStyle(StudioTheme.secondary)
                            }
                        }
                        MotionPathEditor(path: $tween.path)
                            .frame(height: 166)
                        VStack(spacing: 8) {
                            HStack {
                                Text("ИНТЕРВАЛ")
                                Spacer()
                                Text("\(tween.startFrame + 1) → \(tween.endFrame + 1) · \(max(tween.endFrame - tween.startFrame, 1)) кадров")
                                    .foregroundStyle(StudioTheme.text)
                            }
                            .font(.system(size: 9, weight: .heavy, design: .rounded)).tracking(1.1).foregroundStyle(StudioTheme.secondary)
                            Slider(value: endFrameBinding, in: Double(tween.startFrame + 1)...Double(max(frameCount - 1, tween.startFrame + 1)), step: 1)
                                .tint(StudioTheme.accent)
                            HStack {
                                Label("Старт: кадр \(tween.startFrame + 1)", systemImage: "circle.fill")
                                Spacer()
                                Label("Финиш: кадр \(tween.endFrame + 1)", systemImage: "circle.fill")
                            }
                            .font(.system(size: 9, weight: .medium)).foregroundStyle(StudioTheme.secondary)
                        }
                        VStack(alignment: .leading, spacing: 9) {
                            Text("ПЛАВНОСТЬ ПЕРЕХОДА")
                                .font(.system(size: 9, weight: .heavy, design: .rounded)).tracking(1.1).foregroundStyle(StudioTheme.secondary)
                            HStack(spacing: 7) {
                                ForEach(MotionEasing.allCases) { easing in
                                    Button { tween.easing = easing } label: {
                                        Text(easing.rawValue)
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(tween.easing == easing ? StudioTheme.background : StudioTheme.secondary)
                                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                                            .background(tween.easing == easing ? StudioTheme.accent : StudioTheme.surface, in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        HStack(spacing: 8) {
                            Image(systemName: "info.circle").foregroundStyle(StudioTheme.violet)
                            Text("Переход перемещает рисунок активного слоя. Промежуточное положение вычисляется при воспроизведении; поворот не применяется.")
                                .foregroundStyle(StudioTheme.secondary)
                        }
                        .font(.system(size: 10, weight: .medium))
                        .padding(12)
                        .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 13))
                    }
                    .padding(18)
                }
            }
            .navigationTitle("Траектория")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Отмена") { dismiss() }.foregroundStyle(StudioTheme.secondary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Применить") { onApply(tween); dismiss() }.fontWeight(.bold)
                }
            }
        }
        .tint(StudioTheme.accent)
    }
}

private enum MotionPathHandle: Hashable {
    case start, control1, control2, end
}

private extension MotionPath {
    func point(for handle: MotionPathHandle) -> NormalizedPoint {
        switch handle {
        case .start: start
        case .control1: control1
        case .control2: control2
        case .end: end
        }
    }

    mutating func set(_ point: NormalizedPoint, for handle: MotionPathHandle) {
        switch handle {
        case .start: start = point
        case .control1: control1 = point
        case .control2: control2 = point
        case .end: end = point
        }
    }
}

private struct MotionPathEditor: View {
    @Binding var path: MotionPath
    @State private var draggedHandle: MotionPathHandle?
    @State private var dragOrigin: NormalizedPoint?

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 16).fill(StudioTheme.surface)
                Path { grid in
                    for step in 1..<4 {
                        let x = size.width * CGFloat(step) / 4
                        let y = size.height * CGFloat(step) / 4
                        grid.move(to: CGPoint(x: x, y: 0)); grid.addLine(to: CGPoint(x: x, y: size.height))
                        grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: size.width, y: y))
                    }
                }
                .stroke(StudioTheme.border, lineWidth: 0.7)
                Path { curve in
                    curve.move(to: location(path.start, in: size))
                    curve.addLine(to: location(path.control1, in: size))
                    curve.move(to: location(path.end, in: size))
                    curve.addLine(to: location(path.control2, in: size))
                }
                .stroke(StudioTheme.secondary.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                Path { curve in
                    curve.move(to: location(path.start, in: size))
                    curve.addCurve(to: location(path.end, in: size), control1: location(path.control1, in: size), control2: location(path.control2, in: size))
                }
                .stroke(StudioTheme.violet, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                handle(.start, color: StudioTheme.accent, size: size)
                handle(.control1, color: StudioTheme.violet, size: size)
                handle(.control2, color: StudioTheme.violet, size: size)
                handle(.end, color: StudioTheme.pink, size: size)
                VStack {
                    HStack {
                        Text("ДЕРЖИ И ПЕРЕТАСКИВАЙ ТОЧКИ")
                        Spacer()
                        Image(systemName: "hand.draw")
                    }
                    Spacer()
                }
                .font(.system(size: 8, weight: .heavy, design: .rounded)).tracking(0.8)
                .foregroundStyle(StudioTheme.secondary.opacity(0.8))
                .padding(11)
                .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }

    private func handle(_ handle: MotionPathHandle, color: Color, size: CGSize) -> some View {
        let point = path.point(for: handle)
        let diameter: CGFloat = handle == .control1 || handle == .control2 ? 13 : 17
        return Circle()
            .fill(.clear)
            .frame(width: 32, height: 32)
            .overlay(Circle().fill(color).frame(width: diameter, height: diameter).overlay(Circle().stroke(StudioTheme.background, lineWidth: 2)))
            .position(location(point, in: size))
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if draggedHandle != handle {
                            draggedHandle = handle
                            dragOrigin = path.point(for: handle)
                        }
                        guard let origin = dragOrigin else { return }
                        var updated = path
                        updated.set(
                            NormalizedPoint(
                                x: origin.x + Double(value.translation.width) / Double(max(size.width, 1)),
                                y: origin.y + Double(value.translation.height) / Double(max(size.height, 1))
                            ),
                            for: handle
                        )
                        path = updated
                    }
                    .onEnded { _ in draggedHandle = nil; dragOrigin = nil }
            )
    }

    private func location(_ point: NormalizedPoint, in size: CGSize) -> CGPoint {
        CGPoint(x: CGFloat(point.x) * size.width, y: CGFloat(point.y) * size.height)
    }
}

private struct LayerPanelSheet: View {
    let strokeCount: Int
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                StudioTheme.background.ignoresSafeArea()
                VStack(spacing: 8) {
                    HStack(spacing: 12) {
                        Image(systemName: "scribble.variable")
                            .foregroundStyle(StudioTheme.accent).frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Рисунок")
                                .font(.system(size: 13, weight: .semibold)).foregroundStyle(StudioTheme.text)
                            Text("\(strokeCount) штрихов · текущий кадр")
                                .font(.system(size: 10, weight: .medium)).foregroundStyle(StudioTheme.secondary)
                        }
                        Spacer()
                        Image(systemName: "eye.fill").foregroundStyle(StudioTheme.secondary)
                        Image(systemName: "line.3.horizontal").foregroundStyle(StudioTheme.muted)
                    }
                    .padding(14)
                    .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 13))
                    Button {} label: {
                        Label("Добавить слой", systemImage: "plus")
                            .font(.system(size: 12, weight: .bold)).foregroundStyle(StudioTheme.accent)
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

private extension Collection {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
