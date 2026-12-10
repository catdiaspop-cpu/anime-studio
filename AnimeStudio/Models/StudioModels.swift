import Combine
import CoreGraphics
import Foundation

struct StudioProject: Identifiable, Hashable, Codable {
    var id: UUID
    var title: String
    var updatedLabel: String
    var frameRate: Int
    var canvasWidth: Int
    var canvasHeight: Int
    var artwork: ArtworkKind
    var frames: [AnimationFrame]
    var motionTween: MotionTween?

    var frameCount: Int { max(frames.count, 1) }

    init(
        id: UUID = UUID(),
        title: String,
        updatedLabel: String = "Только что",
        frameCount: Int = 24,
        frameRate: Int = 12,
        canvasWidth: Int = 1920,
        canvasHeight: Int = 1080,
        artwork: ArtworkKind = .moon,
        frames: [AnimationFrame]? = nil,
        motionTween: MotionTween? = nil
    ) {
        self.id = id
        self.title = title
        self.updatedLabel = updatedLabel
        self.frameRate = frameRate
        self.canvasWidth = canvasWidth
        self.canvasHeight = canvasHeight
        self.artwork = artwork
        self.frames = frames ?? (0..<max(frameCount, 1)).map { _ in AnimationFrame() }
        self.motionTween = motionTween
    }

    static let samples: [StudioProject] = [
        StudioProject(title: "Лунный поезд", updatedLabel: "Сегодня, 14:32", frameCount: 48, artwork: .moon),
        StudioProject(title: "Тёплый ветер", updatedLabel: "Вчера", frameCount: 32, artwork: .garden),
        StudioProject(title: "Кот и комета", updatedLabel: "8 декабря", frameCount: 76, artwork: .comet)
    ]
}

enum ArtworkKind: String, CaseIterable, Hashable, Codable {
    case moon, garden, comet, blank
}

enum CanvasTool: String, CaseIterable, Identifiable {
    case brush = "Кисть"
    case eraser = "Ластик"
    case select = "Выделение"
    case fill = "Заливка"
    case layers = "Слои"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .brush: "paintbrush.pointed.fill"
        case .eraser: "eraser.fill"
        case .select: "lasso"
        case .fill: "drop.fill"
        case .layers: "square.3.layers.3d"
        }
    }
}

enum CanvasPreset: String, CaseIterable, Identifiable {
    case landscape = "16:9"
    case portrait = "9:16"
    case square = "1:1"

    var id: String { rawValue }

    var pixelSize: (width: Int, height: Int) {
        switch self {
        case .landscape: (1920, 1080)
        case .portrait: (1080, 1920)
        case .square: (1080, 1080)
        }
    }
}

struct AnimationFrame: Identifiable, Hashable, Codable {
    var id: UUID
    var strokes: [DrawingStroke]

    init(id: UUID = UUID(), strokes: [DrawingStroke] = []) {
        self.id = id
        self.strokes = strokes
    }
}

struct DrawingStroke: Identifiable, Hashable, Codable {
    var id: UUID
    var points: [NormalizedPoint]
    var colorHex: UInt32
    var width: Double

    init(id: UUID = UUID(), points: [NormalizedPoint], colorHex: UInt32 = 0x28253A, width: Double = 0.006) {
        self.id = id
        self.points = points
        self.colorHex = colorHex
        self.width = width
    }
}

struct NormalizedPoint: Hashable, Codable {
    var x: Double
    var y: Double

    init(x: Double, y: Double) {
        self.x = min(max(x, 0), 1)
        self.y = min(max(y, 0), 1)
    }

    func translated(by delta: NormalizedPoint) -> NormalizedPoint {
        NormalizedPoint(x: x + delta.x, y: y + delta.y)
    }
}

enum MotionEasing: String, CaseIterable, Identifiable, Codable {
    case linear = "Ровно"
    case easeInOut = "Плавно"
    case easeIn = "Разгон"
    case easeOut = "Торможение"

    var id: String { rawValue }

    func apply(to value: Double) -> Double {
        let t = min(max(value, 0), 1)
        switch self {
        case .linear: return t
        case .easeInOut: return t * t * (3 - 2 * t)
        case .easeIn: return t * t
        case .easeOut: return 1 - (1 - t) * (1 - t)
        }
    }
}

struct MotionTween: Hashable, Codable {
    var startFrame: Int
    var endFrame: Int
    var path: MotionPath
    var easing: MotionEasing

    static func starter(from frame: Int = 0, to totalFrames: Int = 12, startAt: NormalizedPoint = NormalizedPoint(x: 0.5, y: 0.5)) -> MotionTween {
        MotionTween(
            startFrame: frame,
            endFrame: max(frame + 1, min(frame + 8, totalFrames - 1)),
            path: MotionPath(
                start: startAt,
                control1: NormalizedPoint(x: min(startAt.x + 0.12, 0.92), y: max(startAt.y - 0.28, 0.08)),
                control2: NormalizedPoint(x: max(startAt.x + 0.48, 0.08), y: min(startAt.y + 0.24, 0.92)),
                end: NormalizedPoint(x: min(startAt.x + 0.30, 0.92), y: max(startAt.y - 0.16, 0.08))
            ),
            easing: .easeInOut
        )
    }

    func position(at framePosition: Double) -> NormalizedPoint {
        let span = max(endFrame - startFrame, 1)
        let raw = (framePosition - Double(startFrame)) / Double(span)
        let t = easing.apply(to: raw)
        let u = 1 - t
        let x = u * u * u * path.start.x
            + 3 * u * u * t * path.control1.x
            + 3 * u * t * t * path.control2.x
            + t * t * t * path.end.x
        let y = u * u * u * path.start.y
            + 3 * u * u * t * path.control1.y
            + 3 * u * t * t * path.control2.y
            + t * t * t * path.end.y
        return NormalizedPoint(x: x, y: y)
    }
}

struct MotionPath: Hashable, Codable {
    var start: NormalizedPoint
    var control1: NormalizedPoint
    var control2: NormalizedPoint
    var end: NormalizedPoint
}

/// Renderer seam: UI/document work stays independent from a future Core Graphics or Metal backend.
protocol AnimationRendering {
    func render(project: StudioProject, framePosition: Double, in context: CGContext)
}

@MainActor
final class StudioProjectStore: ObservableObject {
    @Published private(set) var projects: [StudioProject]

    private let fileURL: URL
    private let persistenceQueue = DispatchQueue(label: "studio.koma.persistence", qos: .utility)
    private var pendingSave: DispatchWorkItem?

    init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        fileURL = documents.appendingPathComponent("KomaProjects.json")
        if let data = try? Data(contentsOf: fileURL), let decoded = try? JSONDecoder().decode([StudioProject].self, from: data) {
            projects = decoded
        } else {
            projects = StudioProject.samples
            persist()
        }
    }

    func add(_ project: StudioProject) {
        projects.insert(project, at: 0)
        persist()
    }

    func update(_ project: StudioProject) {
        guard let index = projects.firstIndex(where: { $0.id == project.id }) else { return }
        projects[index] = project
        persist()
    }

    func duplicate(_ project: StudioProject) {
        var copy = project
        copy.id = UUID()
        copy.title += " — копия"
        copy.updatedLabel = "Только что"
        copy.frames = project.frames.map { AnimationFrame(strokes: $0.strokes) }
        projects.insert(copy, at: 0)
        persist()
    }

    func delete(_ project: StudioProject) {
        projects.removeAll { $0.id == project.id }
        persist()
    }

    private func persist() {
        let snapshot = projects
        let destination = fileURL
        pendingSave?.cancel()
        let save = DispatchWorkItem {
            do {
                let data = try JSONEncoder().encode(snapshot)
                try data.write(to: destination, options: .atomic)
            } catch {
                NSLog("KOMA project save failed: %@", String(describing: error))
            }
        }
        pendingSave = save
        persistenceQueue.asyncAfter(deadline: .now() + 0.2, execute: save)
    }
}
