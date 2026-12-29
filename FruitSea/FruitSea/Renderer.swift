import Foundation
import Metal
import MetalKit
import simd

// MARK: - Vertex

struct Vertex {
    var position: SIMD3<Float>
    var normal: SIMD3<Float>
    var color: SIMD3<Float>
}

// MARK: - Vector helpers

func vecLength(_ v: SIMD3<Float>) -> Float {
    sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
}

func vecNormalized(_ v: SIMD3<Float>) -> SIMD3<Float> {
    let length = vecLength(v)
    if length <= 0 { return SIMD3<Float>(0, 1, 0) }
    return v / length
}

func vecCross(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> {
    SIMD3<Float>(
        a.y * b.z - a.z * b.y,
        a.z * b.x - a.x * b.z,
        a.x * b.y - a.y * b.x
    )
}

func vecDot(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
    a.x * b.x + a.y * b.y + a.z * b.z
}

// MARK: - Matrix helpers (column-major, length 16)

enum Mat4 {
    static var identity: [Float] {
        [1, 0, 0, 0,
         0, 1, 0, 0,
         0, 0, 1, 0,
         0, 0, 0, 1]
    }

    static func perspective(fovy: Float, aspect: Float, near: Float, far: Float) -> [Float] {
        let f = 1 / tan(fovy * 0.5)
        var m = [Float](repeating: 0, count: 16)
        m[0] = f / aspect
        m[5] = f
        m[10] = far / (near - far)
        m[11] = -1
        m[14] = (near * far) / (near - far)
        return m
    }

    static func lookAt(eye: SIMD3<Float>, center: SIMD3<Float>, up: SIMD3<Float>) -> [Float] {
        let forward = vecNormalized(center - eye)
        let side = vecNormalized(vecCross(forward, up))
        let trueUp = vecCross(side, forward)
        return [
            side.x, trueUp.x, -forward.x, 0,
            side.y, trueUp.y, -forward.y, 0,
            side.z, trueUp.z, -forward.z, 0,
            -vecDot(side, eye), -vecDot(trueUp, eye), vecDot(forward, eye), 1
        ]
    }

    static func multiply(_ a: [Float], _ b: [Float]) -> [Float] {
        var result = [Float](repeating: 0, count: 16)
        for col in 0..<4 {
            for row in 0..<4 {
                var sum: Float = 0
                for k in 0..<4 {
                    sum += a[k * 4 + row] * b[col * 4 + k]
                }
                result[col * 4 + row] = sum
            }
        }
        return result
    }
}

// MARK: - Renderer

final class Renderer: NSObject, MTKViewDelegate {
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let pipelineState: MTLRenderPipelineState
    private let vertexBuffer: MTLBuffer
    private let vertexCount: Int
    private let uniformBuffer: MTLBuffer
    private var depthTexture: MTLTexture?
    private let depthStencilState: MTLDepthStencilState
    let game = Game()
    let input = InputState()
    private var dynamicBuffer: MTLBuffer
    private var dynamicCapacity = 120000
    private var reusableDynamicVertices: [Vertex] = []
    private var reusableUniforms: [Float] = [Float](repeating: 0, count: 60)
    private var lastTimestamp: Double = 0

    private var yaw: Float = 0.7
    private var pitch: Float = 0.42
    private var distance: Float = 70
    private let target = SIMD3<Float>(0, 3, 0)

    func addCameraDelta(dx: Float, dy: Float) {
        yaw -= dx * 0.006
        pitch += dy * 0.005
        pitch = min(max(pitch, 0.05), 1.35)
    }

    init(device: MTLDevice) {
        self.device = device
        guard let queue = device.makeCommandQueue() else {
            fatalError("Failed to create Metal command queue")
        }
        self.commandQueue = queue

        let library = device.makeDefaultLibrary()!
        let vertexFunction = library.makeFunction(name: "vertex_main")!
        let fragmentFunction = library.makeFunction(name: "fragment_main")!

        let vertexDescriptor = MTLVertexDescriptor()
        vertexDescriptor.attributes[0].format = .float3
        vertexDescriptor.attributes[0].offset = MemoryLayout<Vertex>.offset(of: \Vertex.position)!
        vertexDescriptor.attributes[0].bufferIndex = 0
        vertexDescriptor.attributes[1].format = .float3
        vertexDescriptor.attributes[1].offset = MemoryLayout<Vertex>.offset(of: \Vertex.normal)!
        vertexDescriptor.attributes[1].bufferIndex = 0
        vertexDescriptor.attributes[2].format = .float3
        vertexDescriptor.attributes[2].offset = MemoryLayout<Vertex>.offset(of: \Vertex.color)!
        vertexDescriptor.attributes[2].bufferIndex = 0
        vertexDescriptor.layouts[0].stride = MemoryLayout<Vertex>.stride
        vertexDescriptor.layouts[0].stepRate = 1
        vertexDescriptor.layouts[0].stepFunction = .perVertex

        let pipelineDescriptor = MTLRenderPipelineDescriptor()
        pipelineDescriptor.vertexFunction = vertexFunction
        pipelineDescriptor.fragmentFunction = fragmentFunction
        pipelineDescriptor.vertexDescriptor = vertexDescriptor
        pipelineDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipelineDescriptor.depthAttachmentPixelFormat = .depth32Float
        self.pipelineState = try! device.makeRenderPipelineState(descriptor: pipelineDescriptor)

        let depthStencilDescriptor = MTLDepthStencilDescriptor()
        depthStencilDescriptor.depthCompareFunction = .less
        depthStencilDescriptor.isDepthWriteEnabled = true
        self.depthStencilState = device.makeDepthStencilState(descriptor: depthStencilDescriptor)!

        let vertices = MeshBuilder.build()
        self.vertexCount = vertices.count
        self.vertexBuffer = device.makeBuffer(
            bytes: vertices,
            length: vertices.count * MemoryLayout<Vertex>.stride,
            options: []
        )!
        self.uniformBuffer = device.makeBuffer(
            length: 60 * MemoryLayout<Float>.size,
            options: [.storageModeShared]
        )!
        self.dynamicBuffer = device.makeBuffer(
            length: 120000 * MemoryLayout<Vertex>.stride,
            options: [.storageModeShared]
        )!
        super.init()
    }

    @MainActor func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        let descriptor = MTLTextureDescriptor()
        descriptor.textureType = .type2D
        descriptor.pixelFormat = .depth32Float
        descriptor.width = max(1, Int(size.width))
        descriptor.height = max(1, Int(size.height))
        descriptor.storageMode = .private
        descriptor.usage = .renderTarget
        depthTexture = device.makeTexture(descriptor: descriptor)
    }

    @MainActor func draw(in view: MTKView) {
        guard let drawable = view.currentDrawable, let depthTexture else { return }
        // Game update for this frame
        let now = Date().timeIntervalSince1970
        let rawDt: Float = lastTimestamp == 0 ? 0.016 : Float(min(max(now - lastTimestamp, 0), 0.05))
        lastTimestamp = now
        var dt = rawDt
        if game.hitstopTimer > 0 {
            game.hitstopTimer -= rawDt
            dt = rawDt * 0.15
        }
        game.update(dt: dt, input: input)

        reusableDynamicVertices.removeAll(keepingCapacity: true)
        if reusableDynamicVertices.capacity < 8192 {
            reusableDynamicVertices.reserveCapacity(8192)
        }
        game.buildDynamicVertices(into: &reusableDynamicVertices)
        let dynamicVertices = reusableDynamicVertices
        if dynamicVertices.count > dynamicCapacity {
            dynamicCapacity = max(dynamicVertices.count, dynamicCapacity * 2)
            dynamicBuffer = device.makeBuffer(
                length: dynamicCapacity * MemoryLayout<Vertex>.stride,
                options: [.storageModeShared]
            )!
        }
        if !dynamicVertices.isEmpty {
            dynamicVertices.withUnsafeBytes { source in
                if let baseAddress = source.baseAddress {
                    dynamicBuffer.contents().copyMemory(
                        from: baseAddress,
                        byteCount: dynamicVertices.count * MemoryLayout<Vertex>.stride
                    )
                }
            }
        }

        let aspect = Float(view.drawableSize.width) / max(1, Float(view.drawableSize.height))
        var fovy: Float = 1.0
        if game.jetMounted, let j = game.jet {
            fovy += min(0.22, vecLength(j.vel) * 0.004)
        }
        let projection = Mat4.perspective(fovy: fovy, aspect: aspect, near: 0.1, far: 500)
        var eye = game.cameraEye()
        if game.shakeAmount > 0.003 {
            let shT = game.elapsed
            let sh = game.shakeAmount
            eye.x += sin(shT * 71.3) * sh
            eye.y += sin(shT * 83.7 + 1.3) * sh * 0.7
            eye.z += cos(shT * 67.9) * sh
        }
        let viewMatrix = Mat4.lookAt(eye: eye, center: game.cameraTarget(), up: SIMD3<Float>(0, 1, 0))
        let mvp = Mat4.multiply(projection, viewMatrix)

        let sky = computeSky(mode: game.mode, cycle: game.survivalCycle)
        let flashPos = game.playerPosition() + SIMD3<Float>(0, 1.5, 0)
        let flashDir = game.forwardDir(game.playerYaw)
        reusableUniforms.replaceSubrange(0..<16, with: mvp)
        reusableUniforms.replaceSubrange(16..<32, with: Mat4.identity)
        reusableUniforms[32] = eye.x
        reusableUniforms[33] = eye.y
        reusableUniforms[34] = eye.z
        reusableUniforms[35] = sky.fogDensity
        reusableUniforms[36] = sky.sunDir.x
        reusableUniforms[37] = sky.sunDir.y
        reusableUniforms[38] = sky.sunDir.z
        reusableUniforms[39] = sky.sunIntensity
        reusableUniforms[40] = sky.sunColor.x
        reusableUniforms[41] = sky.sunColor.y
        reusableUniforms[42] = sky.sunColor.z
        reusableUniforms[43] = sky.ambientLevel
        reusableUniforms[44] = sky.zenith.x
        reusableUniforms[45] = sky.zenith.y
        reusableUniforms[46] = sky.zenith.z
        reusableUniforms[47] = 0
        reusableUniforms[48] = sky.horizon.x
        reusableUniforms[49] = sky.horizon.y
        reusableUniforms[50] = sky.horizon.z
        reusableUniforms[51] = game.elapsed
        reusableUniforms[52] = flashPos.x
        reusableUniforms[53] = flashPos.y
        reusableUniforms[54] = flashPos.z
        reusableUniforms[55] = sky.flashlight
        reusableUniforms[56] = flashDir.x
        reusableUniforms[57] = flashDir.y
        reusableUniforms[58] = flashDir.z
        reusableUniforms[59] = 0.72
        view.clearColor = MTLClearColor(red: Double(sky.horizon.x), green: Double(sky.horizon.y), blue: Double(sky.horizon.z), alpha: 1.0)
        reusableUniforms.withUnsafeBytes { source in
            if let baseAddress = source.baseAddress {
                uniformBuffer.contents().copyMemory(
                    from: baseAddress,
                    byteCount: reusableUniforms.count * MemoryLayout<Float>.size
                )
            }
        }

        guard let commandBuffer = commandQueue.makeCommandBuffer(),
              let descriptor = view.currentRenderPassDescriptor else { return }
        descriptor.colorAttachments[0].texture = drawable.texture
        descriptor.depthAttachment.texture = depthTexture
        descriptor.depthAttachment.loadAction = .clear
        descriptor.depthAttachment.storeAction = .store

        if let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) {
            encoder.setCullMode(.none)
            encoder.setRenderPipelineState(pipelineState)
            encoder.setDepthStencilState(depthStencilState)
            encoder.setVertexBuffer(vertexBuffer, offset: 0, index: 0)
            encoder.setVertexBuffer(uniformBuffer, offset: 0, index: 1)
            encoder.setFragmentBuffer(uniformBuffer, offset: 0, index: 1)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: vertexCount)
            if !dynamicVertices.isEmpty {
                encoder.setVertexBuffer(dynamicBuffer, offset: 0, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: dynamicVertices.count)
            }
            encoder.endEncoding()
        }
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    private func cameraEye() -> SIMD3<Float> {
        let cp = cos(pitch)
        return target + SIMD3<Float>(
            distance * cp * sin(yaw),
            distance * sin(pitch),
            distance * cp * cos(yaw)
        )
    }
}

// MARK: - Test island mesh made of primitive parts.
// NOTE: This is a placeholder scene to verify the Metal pipeline.
// Final models will be built with the in-engine parts constructor.

enum MeshBuilder {
    static func build() -> [Vertex] {
        var vertices: [Vertex] = []
        buildWater(into: &vertices)
        buildTerrain(into: &vertices)
        buildScenery(into: &vertices)
        buildIsland2Scenery(into: &vertices)
        buildExtraScenery(into: &vertices)
        return vertices
    }

    static func smoothstep(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
        let t = min(max((x - edge0) / (edge1 - edge0), 0), 1)
        return t * t * (3 - 2 * t)
    }

    static func islandHeight(x: Float, z: Float, centerX: Float, centerZ: Float,
                             peak: Float, sigma: Float, fallStart: Float, fallEnd: Float) -> Float {
        let dx = x - centerX
        let dz = z - centerZ
        let r2 = dx * dx + dz * dz
        if r2 >= fallEnd * fallEnd { return -1.8 }
        let r = sqrt(r2)
        var h = peak * exp(-(r * r) / (2 * sigma * sigma))
        h += 0.5 * sin(x * 0.33) * cos(z * 0.29)
        let fall = smoothstep(fallStart, fallEnd, r)
        return h * (1 - fall) + (-1.8) * fall
    }

    static func heightAt(x: Float, z: Float) -> Float {
        let h1 = islandHeight(x: x, z: z, centerX: 0, centerZ: 0,
                              peak: 8, sigma: 27, fallStart: 36, fallEnd: 58)
        let h2 = islandHeight(x: x, z: z, centerX: 150, centerZ: -70,
                              peak: 9, sigma: 21, fallStart: 28, fallEnd: 46)
        return max(h1, h2)
    }

    static func lerpColor(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> {
        SIMD3<Float>(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t)
    }

    static func terrainColor(height: Float, slope: Float, x: Float, z: Float) -> SIMD3<Float> {
        let patch = 0.5 + 0.5 * sin(x * 0.21 + z * 0.17) * cos(z * 0.27 - x * 0.11)
        var col = lerpColor(SIMD3<Float>(0.30, 0.58, 0.26), SIMD3<Float>(0.45, 0.68, 0.32), patch)
        if height < -0.35 {
            col = SIMD3<Float>(0.72, 0.66, 0.44)
        } else if height < 0.35 {
            col = SIMD3<Float>(0.82, 0.72, 0.48)
        } else if height < 1.4 {
            col = lerpColor(SIMD3<Float>(0.85, 0.76, 0.52), col, smoothstep(0.35, 1.4, height))
        }
        if slope > 0.55 {
            col = lerpColor(col, SIMD3<Float>(0.48, 0.45, 0.42), smoothstep(0.55, 1.1, slope))
        }
        if height > 5.2 {
            col = lerpColor(col, SIMD3<Float>(0.93, 0.91, 0.86), smoothstep(5.2, 7.5, height))
        }
        return col
    }
    static func appendVertex(
        _ position: SIMD3<Float>,
        _ normal: SIMD3<Float>,
        _ color: SIMD3<Float>,
        into vertices: inout [Vertex]
    ) {
        vertices.append(Vertex(position: position, normal: normal, color: color))
    }

    static func appendTriangle(
        _ a: SIMD3<Float>,
        _ b: SIMD3<Float>,
        _ c: SIMD3<Float>,
        color: SIMD3<Float>,
        into vertices: inout [Vertex]
    ) {
        let normal = vecNormalized(vecCross(b - a, c - a))
        appendVertex(a, normal, color, into: &vertices)
        appendVertex(b, normal, color, into: &vertices)
        appendVertex(c, normal, color, into: &vertices)
    }

    static func appendQuad(
        _ a: SIMD3<Float>,
        _ b: SIMD3<Float>,
        _ c: SIMD3<Float>,
        _ d: SIMD3<Float>,
        color: SIMD3<Float>,
        into vertices: inout [Vertex]
    ) {
        appendTriangle(a, b, c, color: color, into: &vertices)
        appendTriangle(a, c, d, color: color, into: &vertices)
    }

    static func addBox(
        center: SIMD3<Float>,
        size: SIMD3<Float>,
        color: SIMD3<Float>,
        rotY: Float = 0,
        into vertices: inout [Vertex]
    ) {
        let hx = size.x * 0.5
        let hy = size.y * 0.5
        let hz = size.z * 0.5
        func corner(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> {
            let c = cos(rotY)
            let s = sin(rotY)
            return center + SIMD3<Float>(x * c + z * s, y, -x * s + z * c)
        }
        let bfl = corner(-hx, -hy, hz)
        let bfr = corner(hx, -hy, hz)
        let bbr = corner(hx, -hy, -hz)
        let bbl = corner(-hx, -hy, -hz)
        let tfl = corner(-hx, hy, hz)
        let tfr = corner(hx, hy, hz)
        let tbr = corner(hx, hy, -hz)
        let tbl = corner(-hx, hy, -hz)
        appendQuad(bfl, bfr, tfr, tfl, color: color, into: &vertices)
        appendQuad(bbr, bbl, tbl, tbr, color: color, into: &vertices)
        appendQuad(bfr, bbr, tbr, tfr, color: color, into: &vertices)
        appendQuad(bbl, bfl, tfl, tbl, color: color, into: &vertices)
        appendQuad(tbl, tfl, tfr, tbr, color: color, into: &vertices)
        appendQuad(bfl, bbl, bbr, bfr, color: color, into: &vertices)
    }

    static func addEllipsoid(
        center: SIMD3<Float>,
        radii: SIMD3<Float>,
        color: SIMD3<Float>,
        into vertices: inout [Vertex]
    ) {
        let latBands = 6
        let lonSegments = 9
        func point(lat: Int, lon: Int) -> SIMD3<Float> {
            let phi = (Float(lat) / Float(latBands)) * Float.pi - Float.pi * 0.5
            let theta = (Float(lon) / Float(lonSegments)) * 2 * Float.pi
            return center + SIMD3<Float>(
                radii.x * cos(phi) * cos(theta),
                radii.y * sin(phi),
                radii.z * cos(phi) * sin(theta)
            )
        }
        for lat in 0..<latBands {
            for lon in 0..<lonSegments {
                let a = point(lat: lat, lon: lon)
                let b = point(lat: lat, lon: lon + 1)
                let c = point(lat: lat + 1, lon: lon + 1)
                let d = point(lat: lat + 1, lon: lon)
                appendQuad(a, d, c, b, color: color, into: &vertices)
            }
        }
    }

    static func addCylinder(
        base: SIMD3<Float>,
        radius: Float,
        height: Float,
        color: SIMD3<Float>,
        segments: Int = 8,
        into vertices: inout [Vertex]
    ) {
        func bottomPoint(_ i: Int) -> SIMD3<Float> {
            let t = Float(i) / Float(segments) * 2 * Float.pi
            return base + SIMD3<Float>(radius * cos(t), 0, radius * sin(t))
        }
        func topPoint(_ i: Int) -> SIMD3<Float> {
            bottomPoint(i) + SIMD3<Float>(0, height, 0)
        }
        let topCenter = base + SIMD3<Float>(0, height, 0)
        for i in 0..<segments {
            appendQuad(bottomPoint(i), topPoint(i), topPoint(i + 1), bottomPoint(i + 1), color: color, into: &vertices)
            appendTriangle(topPoint(i), topPoint(i + 1), topCenter, color: color, into: &vertices)
        }
    }

    static func addCone(
        base: SIMD3<Float>,
        radius: Float,
        height: Float,
        color: SIMD3<Float>,
        segments: Int = 4,
        rotY: Float = 0,
        into vertices: inout [Vertex]
    ) {
        let apex = base + SIMD3<Float>(0, height, 0)
        func point(_ i: Int) -> SIMD3<Float> {
            let t = Float(i) / Float(segments) * 2 * Float.pi + Float.pi * 0.25 + rotY
            return base + SIMD3<Float>(radius * cos(t), 0, radius * sin(t))
        }
        for i in 0..<segments {
            appendTriangle(point(i), apex, point(i + 1), color: color, into: &vertices)
        }
    }

    static func buildWater(into vertices: inout [Vertex]) {
        let y: Float = -0.35
        let s: Float = 300
        let color = SIMD3<Float>(0.16, 0.47, 0.78)
        let normal = SIMD3<Float>(0, 1, 0)
        let a = SIMD3<Float>(-s, y, -s)
        let b = SIMD3<Float>(s, y, -s)
        let c = SIMD3<Float>(s, y, s)
        let d = SIMD3<Float>(-s, y, s)
        for p in [a, b, c, a, c, d] {
            appendVertex(p, normal, color, into: &vertices)
        }
    }

    static func buildTerrain(into vertices: inout [Vertex]) {
        let minX: Float = -64
        let maxX: Float = 204
        let minZ: Float = -124
        let maxZ: Float = 64
        let step: Float = 2.0
        let cellsX = Int((maxX - minX) / step)
        let cellsZ = Int((maxZ - minZ) / step)
        // Precompute grid vertices once; each interior corner is shared by up
        // to 4 quads, so this avoids 4x redundant heightAt/normal work.
        var grid: [Vertex] = []
        grid.reserveCapacity((cellsX + 1) * (cellsZ + 1))
        let e: Float = 0.6
        for j in 0...cellsZ {
            let z = minZ + Float(j) * step
            for i in 0...cellsX {
                let x = minX + Float(i) * step
                let y = heightAt(x: x, z: z)
                let dhdx = (heightAt(x: x + e, z: z) - heightAt(x: x - e, z: z)) / (2 * e)
                let dhdz = (heightAt(x: x, z: z + e) - heightAt(x: x, z: z - e)) / (2 * e)
                let normal = vecNormalized(SIMD3<Float>(-dhdx, 1, -dhdz))
                let slope = sqrt(dhdx * dhdx + dhdz * dhdz)
                grid.append(Vertex(
                    position: SIMD3<Float>(x, y, z),
                    normal: normal,
                    color: terrainColor(height: y, slope: slope, x: x, z: z)
                ))
            }
        }
        let row = cellsX + 1
        for j in 0..<cellsZ {
            for i in 0..<cellsX {
                let a = grid[j * row + i]
                let b = grid[j * row + i + 1]
                let c = grid[(j + 1) * row + i + 1]
                let d = grid[(j + 1) * row + i]
                vertices.append(contentsOf: [a, b, c, a, c, d])
            }
        }
    }

    static func buildScenery(into vertices: inout [Vertex]) {
        house(atX: -9, z: 5, rotY: 0.25,
              wallColor: SIMD3<Float>(0.92, 0.88, 0.78),
              roofColor: SIMD3<Float>(0.72, 0.30, 0.22),
              into: &vertices)
        house(atX: 10, z: -6, rotY: -0.4,
              wallColor: SIMD3<Float>(0.85, 0.80, 0.68),
              roofColor: SIMD3<Float>(0.35, 0.45, 0.62),
              into: &vertices)

        // Tower
        let tx: Float = -2
        let tz: Float = -14
        let towerGround = heightAt(x: tx, z: tz) - 0.3
        addBox(center: SIMD3<Float>(tx, towerGround + 4.5, tz),
               size: SIMD3<Float>(3.2, 9, 3.2),
               color: SIMD3<Float>(0.62, 0.60, 0.58),
               rotY: 0.2,
               into: &vertices)
        addCone(base: SIMD3<Float>(tx, towerGround + 9, tz),
                radius: 2.8, height: 2.4,
                color: SIMD3<Float>(0.30, 0.32, 0.40),
                segments: 4, rotY: 0.2,
                into: &vertices)
        addBox(center: SIMD3<Float>(tx, towerGround + 7.4, tz + 1.66),
               size: SIMD3<Float>(0.7, 1.1, 0.12),
               color: SIMD3<Float>(1.0, 0.88, 0.52),
               rotY: 0.2,
               into: &vertices)

        // Trees
        let treeSpots: [(Float, Float)] = [(-14, -3), (-5, -12), (7, 9), (14, 3), (-3, 13), (3, -9), (-26, 8), (24, -14), (-8, 24), (12, 28)]
        for (x, z) in treeSpots {
            tree(atX: x, z: z, into: &vertices)
        }

        // Rocks
        let rockSpots: [(Float, Float, Float)] = [(-12, 9, 1.2), (12, 10, 0.9), (4, -15, 1.4), (-30, -14, 1.5), (36, 8, 1.2)]
        for (x, z, s) in rockSpots {
            let g = heightAt(x: x, z: z)
            addEllipsoid(center: SIMD3<Float>(x, g + s * 0.3, z),
                         radii: SIMD3<Float>(s, s * 0.65, s * 0.85),
                         color: SIMD3<Float>(0.52, 0.50, 0.48),
                         into: &vertices)
        }

        // Crates
        let wood = SIMD3<Float>(0.62, 0.45, 0.28)
        let crateGround = heightAt(x: -4.5, z: 8)
        addBox(center: SIMD3<Float>(-4.5, crateGround + 0.5, 8),
               size: SIMD3<Float>(1, 1, 1), color: wood, rotY: 0.4, into: &vertices)
        addBox(center: SIMD3<Float>(-4.4, crateGround + 1.45, 8.1),
               size: SIMD3<Float>(0.9, 0.9, 0.9), color: wood, rotY: -0.2, into: &vertices)
        addBox(center: SIMD3<Float>(-3.2, crateGround + 0.4, 7.6),
               size: SIMD3<Float>(0.8, 0.8, 0.8), color: wood, rotY: 0.9, into: &vertices)

        // Fence posts
        var fx: Float = -16
        while fx <= -4 {
            let g = heightAt(x: fx, z: -6)
            addBox(center: SIMD3<Float>(fx, g + 0.55, -6),
                   size: SIMD3<Float>(0.18, 1.1, 0.18),
                   color: SIMD3<Float>(0.45, 0.33, 0.20),
                   into: &vertices)
            fx += 2
        }
    }

    static func house(
        atX x: Float,
        z: Float,
        rotY: Float,
        wallColor: SIMD3<Float>,
        roofColor: SIMD3<Float>,
        into vertices: inout [Vertex]
    ) {
        let ground = heightAt(x: x, z: z) - 0.3
        let w: Float = 5
        let d: Float = 4.5
        let h: Float = 3.2
        addBox(center: SIMD3<Float>(x, ground + h * 0.5, z),
               size: SIMD3<Float>(w, h, d),
               color: wallColor,
               rotY: rotY,
               into: &vertices)
        addCone(base: SIMD3<Float>(x, ground + h, z),
                radius: 4.1, height: 2.2,
                color: roofColor,
                segments: 4, rotY: rotY,
                into: &vertices)
        func local(_ lx: Float, _ ly: Float, _ lz: Float) -> SIMD3<Float> {
            let c = cos(rotY)
            let s = sin(rotY)
            return SIMD3<Float>(x + lx * c + lz * s, ground + ly, z - lx * s + lz * c)
        }
        addBox(center: local(0, 0.95, d * 0.5 + 0.06),
               size: SIMD3<Float>(1.0, 1.9, 0.12),
               color: SIMD3<Float>(0.42, 0.28, 0.16),
               rotY: rotY,
               into: &vertices)
        let windowColor = SIMD3<Float>(1.0, 0.88, 0.52)
        addBox(center: local(-1.5, 1.7, d * 0.5 + 0.06),
               size: SIMD3<Float>(0.8, 0.8, 0.12),
               color: windowColor,
               rotY: rotY,
               into: &vertices)
        addBox(center: local(1.5, 1.7, d * 0.5 + 0.06),
               size: SIMD3<Float>(0.8, 0.8, 0.12),
               color: windowColor,
               rotY: rotY,
               into: &vertices)
    }

    static func tree(atX x: Float, z: Float, into vertices: inout [Vertex]) {
        let ground = heightAt(x: x, z: z) - 0.15
        addCylinder(base: SIMD3<Float>(x, ground, z),
                    radius: 0.28, height: 2.2,
                    color: SIMD3<Float>(0.45, 0.32, 0.20),
                    segments: 6,
                    into: &vertices)
        addEllipsoid(center: SIMD3<Float>(x, ground + 3.1, z),
                     radii: SIMD3<Float>(1.5, 1.3, 1.5),
                     color: SIMD3<Float>(0.28, 0.55, 0.26),
                     into: &vertices)
        addEllipsoid(center: SIMD3<Float>(x + 0.7, ground + 2.5, z + 0.3),
                     radii: SIMD3<Float>(1.0, 0.9, 1.0),
                     color: SIMD3<Float>(0.34, 0.62, 0.30),
                     into: &vertices)
    }

    static func buildExtraScenery(into vertices: inout [Vertex]) {
        let palmSpots: [(Float, Float)] = [(-18, 6), (18, -10), (-4, 18), (24, 6), (138, -58), (-32, -6), (34, 16), (4, 36), (120, -50)]
        for (x, z) in palmSpots {
            let g = heightAt(x: x, z: z) - 0.15
            addCylinder(base: SIMD3<Float>(x, g, z), radius: 0.22, height: 3.4,
                        color: SIMD3<Float>(0.55, 0.42, 0.28), segments: 6, into: &vertices)
            addEllipsoid(center: SIMD3<Float>(x, g + 3.8, z), radii: SIMD3<Float>(1.9, 0.7, 1.9),
                         color: SIMD3<Float>(0.35, 0.65, 0.30), into: &vertices)
            addEllipsoid(center: SIMD3<Float>(x + 0.4, g + 3.2, z + 0.2), radii: SIMD3<Float>(0.22, 0.22, 0.22),
                         color: SIMD3<Float>(0.40, 0.28, 0.16), into: &vertices)
        }
        let bushSpots: [(Float, Float)] = [(-10, 12), (8, -14), (20, 2), (-16, -12), (146, -84), (168, -66), (30, 14), (-26, -20), (18, -30), (168, -88)]
        for (x, z) in bushSpots {
            let g = heightAt(x: x, z: z)
            addEllipsoid(center: SIMD3<Float>(x, g + 0.45, z), radii: SIMD3<Float>(0.9, 0.6, 0.9),
                         color: SIMD3<Float>(0.22, 0.45, 0.22), into: &vertices)
        }
        let flowerSpots: [(Float, Float)] = [(-6, 8), (3, 14), (12, 4), (-13, -4), (7, -7), (149, -64), (158, -75), (-24, 16), (28, 20), (126, -86)]
        let flowerColors: [SIMD3<Float>] = [SIMD3<Float>(0.95, 0.4, 0.55), SIMD3<Float>(0.98, 0.8, 0.3), SIMD3<Float>(0.95, 0.95, 0.95)]
        for (idx, spot) in flowerSpots.enumerated() {
            let (x, z) = spot
            let g = heightAt(x: x, z: z)
            addBox(center: SIMD3<Float>(x, g + 0.28, z), size: SIMD3<Float>(0.1, 0.55, 0.1),
                   color: SIMD3<Float>(0.25, 0.5, 0.25), into: &vertices)
            addBox(center: SIMD3<Float>(x, g + 0.62, z), size: SIMD3<Float>(0.34, 0.34, 0.34),
                   color: flowerColors[idx % flowerColors.count], rotY: Float(idx) * 0.7, into: &vertices)
        }
        let barrelSpots: [(Float, Float)] = [(-5.8, 3.2), (11.5, -4.2), (141, -60)]
        for (x, z) in barrelSpots {
            let g = heightAt(x: x, z: z)
            addCylinder(base: SIMD3<Float>(x, g, z), radius: 0.42, height: 0.95,
                        color: SIMD3<Float>(0.55, 0.38, 0.22), segments: 8, into: &vertices)
        }
        var dz: Float = 24
        while dz < 37 {
            let g = heightAt(x: 2, z: dz)
            let y = max(g, -0.15) + 0.35
            addBox(center: SIMD3<Float>(2, y, dz), size: SIMD3<Float>(2.4, 0.18, 1.15),
                   color: SIMD3<Float>(0.52, 0.38, 0.24), into: &vertices)
            dz += 1.25
        }
        addCylinder(base: SIMD3<Float>(0.9, -1.2, 35), radius: 0.16, height: 1.8,
                    color: SIMD3<Float>(0.40, 0.30, 0.20), segments: 6, into: &vertices)
        addCylinder(base: SIMD3<Float>(3.1, -1.2, 35), radius: 0.16, height: 1.8,
                    color: SIMD3<Float>(0.40, 0.30, 0.20), segments: 6, into: &vertices)
        let pathSpots: [(Float, Float)] = [(7, 9.4), (9.5, 9.8), (12, 10.1), (14.2, 10.2)]
        for (x, z) in pathSpots {
            let g = heightAt(x: x, z: z)
            addBox(center: SIMD3<Float>(x, g + 0.07, z), size: SIMD3<Float>(1.3, 0.14, 1.3),
                   color: SIMD3<Float>(0.60, 0.58, 0.54), rotY: 0.4, into: &vertices)
        }
        for i in 0..<8 {
            let a = Float(i) * Float.pi * 0.25
            let x = 150 + cos(a) * 10
            let z = -70 + sin(a) * 10
            let g = heightAt(x: x, z: z)
            let hgt: Float = 2.2 + Float(i % 3) * 0.5
            addBox(center: SIMD3<Float>(x, g + hgt * 0.5, z), size: SIMD3<Float>(1.1, hgt, 1.1),
                   color: SIMD3<Float>(0.46, 0.44, 0.48), rotY: a + 0.4, into: &vertices)
        }
    }

    static func buildIsland2Scenery(into vertices: inout [Vertex]) {
        house(atX: 143, z: -63, rotY: 0.5,
              wallColor: SIMD3<Float>(0.78, 0.85, 0.90),
              roofColor: SIMD3<Float>(0.25, 0.55, 0.45),
              into: &vertices)
        house(atX: 156, z: -76, rotY: -0.3,
              wallColor: SIMD3<Float>(0.88, 0.80, 0.66),
              roofColor: SIMD3<Float>(0.60, 0.25, 0.35),
              into: &vertices)

        let tx: Float = 159
        let tz: Float = -79
        let towerGround = heightAt(x: tx, z: tz) - 0.3
        addBox(center: SIMD3<Float>(tx, towerGround + 5, tz),
               size: SIMD3<Float>(3.4, 10, 3.4),
               color: SIMD3<Float>(0.58, 0.52, 0.55),
               rotY: -0.2,
               into: &vertices)
        addCone(base: SIMD3<Float>(tx, towerGround + 10, tz),
                radius: 3.0, height: 2.6,
                color: SIMD3<Float>(0.35, 0.22, 0.45),
                segments: 4, rotY: -0.2,
                into: &vertices)

        let treeSpots: [(Float, Float)] = [(138, -72), (155, -60), (166, -68), (145, -82), (160, -84)]
        for (x, z) in treeSpots {
            tree(atX: x, z: z, into: &vertices)
        }

        let rockSpots: [(Float, Float, Float)] = [(140, -80, 1.3), (164, -62, 1.0), (150, -70, 0.8), (128, -84, 1.1)]
        for (x, z, s) in rockSpots {
            let g = heightAt(x: x, z: z)
            addEllipsoid(center: SIMD3<Float>(x, g + s * 0.3, z),
                         radii: SIMD3<Float>(s, s * 0.65, s * 0.85),
                         color: SIMD3<Float>(0.50, 0.48, 0.52),
                         into: &vertices)
        }

        let wood = SIMD3<Float>(0.62, 0.45, 0.28)
        let crateGround = heightAt(x: 147, z: -66)
        addBox(center: SIMD3<Float>(147, crateGround + 0.5, -66),
               size: SIMD3<Float>(1, 1, 1), color: wood, rotY: 0.7, into: &vertices)
        addBox(center: SIMD3<Float>(148.1, crateGround + 0.4, -65.4),
               size: SIMD3<Float>(0.8, 0.8, 0.8), color: wood, rotY: -0.3, into: &vertices)
    }

    static func buildHero(into vertices: inout [Vertex]) {
        let x: Float = 5
        let z: Float = 9
        let ground = heightAt(x: x, z: z)
        func part(_ lx: Float, _ ly: Float, _ lz: Float,
                  _ sx: Float, _ sy: Float, _ sz: Float,
                  _ color: SIMD3<Float>) {
            addBox(center: SIMD3<Float>(x + lx, ground + ly, z + lz),
                   size: SIMD3<Float>(sx, sy, sz),
                   color: color,
                   into: &vertices)
        }
        let pants = SIMD3<Float>(0.20, 0.24, 0.42)
        let shirt = SIMD3<Float>(0.80, 0.24, 0.18)
        let skin = SIMD3<Float>(0.96, 0.76, 0.58)
        part(-0.18, 0.28, 0, 0.30, 0.56, 0.34, pants)
        part(0.18, 0.28, 0, 0.30, 0.56, 0.34, pants)
        part(0, 0.98, 0, 0.74, 0.86, 0.40, shirt)
        part(-0.52, 0.95, 0, 0.26, 0.82, 0.32, shirt)
        part(0.52, 0.95, 0, 0.26, 0.82, 0.32, shirt)
        part(0, 1.68, 0, 0.52, 0.52, 0.52, skin)
        part(0, 2.02, 0, 0.56, 0.18, 0.56, SIMD3<Float>(0.30, 0.20, 0.12))
        part(0.68, 1.15, 0.1, 0.09, 1.1, 0.18, SIMD3<Float>(0.78, 0.80, 0.84))
    }
}
