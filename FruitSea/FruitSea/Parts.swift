import Foundation
import simd

/// Rotate a vector: roll (Z) first, then pitch (X), then yaw (Y).
func rotated(_ v: SIMD3<Float>, yaw: Float, pitch: Float, roll: Float) -> SIMD3<Float> {
    var x = v.x
    var y = v.y
    var z = v.z
    let cz = cos(roll)
    let sz = sin(roll)
    let x1 = x * cz - y * sz
    let y1 = x * sz + y * cz
    x = x1
    y = y1
    let cx = cos(pitch)
    let sx = sin(pitch)
    let y2 = y * cx - z * sx
    let z2 = y * sx + z * cx
    y = y2
    z = z2
    let cy = cos(yaw)
    let sy = sin(yaw)
    let x3 = x * cy + z * sy
    let z3 = -x * sy + z * cy
    return SIMD3<Float>(x3, y, z3)
}

/// A dynamic (per-frame rebuilt) box part with full rotation. This is the basis
/// of the parts constructor: every model in the game is assembled from parts.
func addPartBox(
    center: SIMD3<Float>,
    size: SIMD3<Float>,
    color: SIMD3<Float>,
    yaw: Float = 0,
    pitch: Float = 0,
    roll: Float = 0,
    into vertices: inout [Vertex]
) {
    let hx = size.x * 0.5
    let hy = size.y * 0.5
    let hz = size.z * 0.5
    func corner(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> {
        center + rotated(SIMD3<Float>(x, y, z), yaw: yaw, pitch: pitch, roll: roll)
    }
    let bfl = corner(-hx, -hy, hz)
    let bfr = corner(hx, -hy, hz)
    let bbr = corner(hx, -hy, -hz)
    let bbl = corner(-hx, -hy, -hz)
    let tfl = corner(-hx, hy, hz)
    let tfr = corner(hx, hy, hz)
    let tbr = corner(hx, hy, -hz)
    let tbl = corner(-hx, hy, -hz)
    MeshBuilder.appendQuad(bfl, bfr, tfr, tfl, color: color, into: &vertices)
    MeshBuilder.appendQuad(bbr, bbl, tbl, tbr, color: color, into: &vertices)
    MeshBuilder.appendQuad(bfr, bbr, tbr, tfr, color: color, into: &vertices)
    MeshBuilder.appendQuad(bbl, bfl, tfl, tbl, color: color, into: &vertices)
    MeshBuilder.appendQuad(tbl, tfl, tfr, tbr, color: color, into: &vertices)
    MeshBuilder.appendQuad(bfl, bbl, bbr, bfr, color: color, into: &vertices)
}

/// Fake ground shadow: a flat dark quad (no shadow maps in this renderer).
/// `alpha` 0...1 blends from barely-there to a solid contact shadow.
func addBlobShadow(center: SIMD3<Float>, radius: Float, alpha: Float, into vertices: inout [Vertex]) {
    let light = SIMD3<Float>(0.34, 0.36, 0.40)
    let dark = SIMD3<Float>(0.04, 0.045, 0.06)
    let col = light + (dark - light) * alpha
    let r = radius
    MeshBuilder.appendQuad(
        SIMD3<Float>(center.x - r, center.y, center.z - r),
        SIMD3<Float>(center.x - r, center.y, center.z + r),
        SIMD3<Float>(center.x + r, center.y, center.z + r),
        SIMD3<Float>(center.x + r, center.y, center.z - r),
        color: col, into: &vertices)
}

/// Wireframe-ish cube outline made of thin edge boxes — used for the
/// block-placement ghost preview in build/survival modes.
func addCubeEdges(center: SIMD3<Float>, half: Float, thickness: Float, color: SIMD3<Float>, into vertices: inout [Vertex]) {
    let h = half
    let t = thickness
    let signs: [Float] = [-1.0, 1.0]
    for sx in signs {
        for sz in signs {
            addPartBox(center: center + SIMD3<Float>(sx * h, 0, sz * h),
                       size: SIMD3<Float>(t, h * 2, t), color: color, into: &vertices)
        }
    }
    for sy in signs {
        addPartBox(center: center + SIMD3<Float>(0, sy * h, -h),
                   size: SIMD3<Float>(h * 2, t, t), color: color, into: &vertices)
        addPartBox(center: center + SIMD3<Float>(0, sy * h, h),
                   size: SIMD3<Float>(h * 2, t, t), color: color, into: &vertices)
        addPartBox(center: center + SIMD3<Float>(-h, sy * h, 0),
                   size: SIMD3<Float>(t, t, h * 2), color: color, into: &vertices)
        addPartBox(center: center + SIMD3<Float>(h, sy * h, 0),
                   size: SIMD3<Float>(t, t, h * 2), color: color, into: &vertices)
    }
}
