import CoreGraphics
import Foundation

/// Lightweight presentation model used by the project browser and editor shell.
struct StudioProject: Identifiable, Hashable {
    let id: UUID
    var title: String
    var updatedLabel: String
    var frameCount: Int
    var frameRate: Int
    var canvasWidth: Int
    var canvasHeight: Int
    var artwork: ArtworkKind

    init(
        id: UUID = UUID(),
        title: String,
        updatedLabel: String = "Только что",
        frameCount: Int = 24,
        frameRate: Int = 12,
        canvasWidth: Int = 1920,
        canvasHeight: Int = 1080,
        artwork: ArtworkKind = .moon
    ) {
        self.id = id
        self.title = title
        self.updatedLabel = updatedLabel
        self.frameCount = frameCount
        self.frameRate = frameRate
        self.canvasWidth = canvasWidth
        self.canvasHeight = canvasHeight
        self.artwork = artwork
    }

    static let samples: [StudioProject] = [
        StudioProject(title: "Лунный поезд", updatedLabel: "Сегодня, 14:32", frameCount: 48, artwork: .moon),
        StudioProject(title: "Тёплый ветер", updatedLabel: "Вчера", frameCount: 32, artwork: .garden),
        StudioProject(title: "Кот и комета", updatedLabel: "8 декабря", frameCount: 76, artwork: .comet)
    ]
}

enum ArtworkKind: String, CaseIterable, Hashable {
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

// MARK: - Future document / renderer boundary
// Kept separate from SwiftUI so the drawing engine can evolve independently.
struct AnimationDocument: Identifiable {
    let id: UUID
    var name: String
    var canvasSize: CGSize
    var framesPerSecond: Int
    var frames: [AnimationFrame]

    init(id: UUID = UUID(), name: String, canvasSize: CGSize, framesPerSecond: Int, frames: [AnimationFrame] = []) {
        self.id = id
        self.name = name
        self.canvasSize = canvasSize
        self.framesPerSecond = framesPerSecond
        self.frames = frames
    }
}

struct AnimationFrame: Identifiable {
    let id: UUID
    var layers: [AnimationLayer]

    init(id: UUID = UUID(), layers: [AnimationLayer] = []) {
        self.id = id
        self.layers = layers
    }
}

struct AnimationLayer: Identifiable {
    let id: UUID
    var name: String
    var isVisible: Bool
    var opacity: Double

    init(id: UUID = UUID(), name: String, isVisible: Bool = true, opacity: Double = 1) {
        self.id = id
        self.name = name
        self.isVisible = isVisible
        self.opacity = opacity
    }
}

struct MotionKeyframe {
    var frameIndex: Int
    var position: CGPoint
    var rotationRadians: CGFloat
    var scale: CGFloat
}

/// A seam for a future Core Graphics / Metal renderer. No rendering work is done yet.
protocol AnimationRendering {
    func render(document: AnimationDocument, frameIndex: Int, in context: CGContext)
}
