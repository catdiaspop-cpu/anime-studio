import Foundation
import simd

/// Игровые режимы хаба оформлены как расширение Game — «движок режимов»
/// поверх общего мира: полёты на истребителе, воксель-стройка, хоррор,
/// арена, гонки и выживание живут здесь, а Game.swift хранит ядро
/// (мир, физика, способности, рендер-вызовы). Общие системы
/// (цикл дня/ночи, ГСЧ, разброс подбора) — в Engine.swift.
extension Game {

    // MARK: Game modes (hub)

    func setMode(_ newMode: GameMode) {
        mode = newMode
        projectiles = []
        programs = []
        zones = []
        particles = []
        ridingId = nil
        jet = nil
        jetMounted = false
        shieldTimer = 0
        aimMode = false
        aimPoint = nil
        aimBlend = 0
        vy = 0
        jumpOffset = 0
        castCooldown = 0
        dashCooldown = 0
        dashVelX = 0
        dashVelZ = 0
        collectedRings = 0
        ringRespawnTimer = 0
        collectedSouls = 0
        arenaWave = 0
        arenaTimer = 0
        arenaKills = 0
        prevArenaAlive = 0
        if arenaBestWave == 0 { arenaBestWave = UserDefaults.standard.integer(forKey: "fruitsea_arena_best_wave_v1") }
        horrorEscapes = 0
        horrorPortalActive = false
        raceCountdown = 0
        sortieKills = 0
        sortieTarget = 5
        sortieNum = 1
        flightScore = 0
        prevFlightAlive = 0
        rings = []

        switch mode {
        case .adventure:
            playerX = 5; playerZ = 9; playerYaw = -2.63
            camYaw = playerYaw + Float.pi; camPitch = 0.42
            spawnInitialEnemies()
        case .flight:
            playerX = 22; playerZ = 6; playerYaw = 0.6
            camYaw = playerYaw + Float.pi; camPitch = 0.35
            jet = FighterJet(x: 25, y: MeshBuilder.heightAt(x: 25, z: 8) + 1.0, z: 8, yaw: 0.6, pitch: 0, vel: SIMD3<Float>(0, 0, 0))
            rings = makeFlightRings()
            spawnInitialEnemies()
            prevFlightAlive = enemies.filter { $0.deadTimer < 0 }.count
        case .build:
            playerX = 5; playerZ = 9; playerYaw = -2.63
            camYaw = playerYaw + Float.pi; camPitch = 0.42
            enemies = []
            rebuildBlockIndex()
        case .horror:
            playerX = 5; playerZ = 9; playerYaw = -2.63
            camYaw = playerYaw + Float.pi; camPitch = 0.42
            spawnGhosts(tier: 1.2 + Float(horrorEscapes) * 0.15, extra: min(6, horrorEscapes))
            makeHorrorOrbs()
        case .arena:
            playerX = 140; playerZ = -66
            playerYaw = atan2(Float(10), Float(-4))
            camYaw = playerYaw + Float.pi; camPitch = 0.4
            enemies = []
            arenaTimer = 0.6
        case .race:
            playerX = 22; playerZ = 6; playerYaw = 0.6
            camYaw = playerYaw + Float.pi; camPitch = 0.35
            jet = FighterJet(x: 25, y: MeshBuilder.heightAt(x: 25, z: 8) + 1.0, z: 8, yaw: 0.6, pitch: 0, vel: SIMD3<Float>(0, 0, 0))
            rings = makeFlightRings()
            resetRaceRun()
            spawnInitialEnemies()
        case .survival:
            playerX = 5; playerZ = 9; playerYaw = -2.63
            camYaw = playerYaw + Float.pi; camPitch = 0.42
            spawnInitialEnemies()
            resetSurvivalRun()
        }
        hp = maxPlayerHp()
    }

    /// Кнопка способности в режимах flight/build (в остальных — обычный каст).
    func primaryAction() {
        switch mode {
        case .flight, .race:
            if jetMounted {
                fireJetGuns()
            } else {
                mountJet()
            }
        case .build, .survival:
            placeBlock()
        default:
            break
        }
    }

    // MARK: Fighter jet

    func makeFlightRings() -> [FlightRing] {
        let spots: [(Float, Float, Float)] = [
            (-25, 16, 18), (5, 20, 28), (30, 16, -5), (55, 22, -25), (80, 26, -38),
            (105, 22, -52), (128, 24, -62), (155, 20, -88), (120, 18, -95), (60, 18, -60)
        ]
        var out: [FlightRing] = []
        for i in spots.indices {
            let sp = spots[i]
            let nx = spots[(i + 1) % spots.count]
            out.append(FlightRing(pos: SIMD3<Float>(sp.0, sp.1, sp.2), yaw: atan2(nx.0 - sp.0, nx.2 - sp.2)))
        }
        return out
    }

    func mountJet() {
        guard var j = jet, !jetMounted else { return }
        let dx = j.x - playerX
        let dz = j.z - playerZ
        guard sqrt(dx * dx + dz * dz) < 4.5 else { return }
        jetMounted = true
        let dir = forwardDir(j.yaw)
        j.vel = SIMD3<Float>(dir.x * 16, 0, dir.z * 16)
        jet = j
        if mode == .race && raceFinished { resetRaceRun() }
        if mode == .race && raceIndex == 0 && raceTime == 0 && !raceFinished { raceCountdown = 3 }
        burst(at: SIMD3<Float>(j.x, j.y + 0.5, j.z), color: SIMD3<Float>(0.6, 0.85, 1.0), count: 14, speed: 4, life: 0.5, size: 0.16)
    }

    func dismountJet() {
        guard jetMounted else { return }
        guard var j = jet else { return }
        jetMounted = false
        j.vel = SIMD3<Float>(0, 0, 0)
        j.y = MeshBuilder.heightAt(x: j.x, z: j.z) + 1.0
        j.pitch = 0
        jet = j
        playerX = j.x
        playerZ = j.z
        jumpOffset = 0
        vy = 0
    }

    func fireJetGuns() {
        guard let j = jet, jetMounted, castCooldown <= 0 else { return }
        castCooldown = 0.12
        let fwd = vecLength(j.vel) > 0.001 ? vecNormalized(j.vel) : forwardDir(j.yaw)
        let right = SIMD3<Float>(cos(j.yaw), 0, -sin(j.yaw))
        for sgn in [-0.95, 0.95] {
            let origin = SIMD3<Float>(j.x, j.y + 0.2, j.z) + right * Float(sgn) + fwd * 2.5
            projectiles.append(Projectile(
                id: nextProjectileId, kind: 6, element: 2,
                pos: origin, vel: fwd * 72 + j.vel * 0.25, life: 1.1, damage: 13, size: 0.7, homing: false
            ))
            nextProjectileId += 1
        }
        burst(at: SIMD3<Float>(j.x, j.y + 0.2, j.z) + fwd * 3, color: SIMD3<Float>(1, 0.75, 0.3), count: 3, speed: 2, life: 0.2, size: 0.14)
    }

    func spawnJetRocket() {
        guard let j = jet, jetMounted else { return }
        let pitchF = cos(j.pitch)
        let fwd = vecLength(j.vel) > 0.001
            ? vecNormalized(j.vel)
            : SIMD3<Float>(sin(j.yaw) * pitchF, sin(j.pitch), cos(j.yaw) * pitchF)
        let origin = SIMD3<Float>(j.x, j.y + 0.3, j.z) + fwd * 3
        projectiles.append(Projectile(
            id: nextProjectileId, kind: 0, element: 0,
            pos: origin, vel: fwd * 48 + j.vel * 0.2, life: 3, damage: 48, size: 1.3,
            homing: true, pierce: 0, split: false, homingStrength: 1
        ))
        nextProjectileId += 1
        burst(at: origin, color: elementColor(0), count: 6, speed: 2.5, life: 0.3, size: 0.16)
    }

    func updateJet(dt: Float, input: InputState) {
        guard var j = jet else { return }
        if !jetMounted {
            j.vel = SIMD3<Float>(0, 0, 0)
            let gy = MeshBuilder.heightAt(x: j.x, z: j.z) + 1.0
            j.y += (gy - j.y) * (1 - exp(-8 * dt))
            jet = j
            return
        }
        let desiredYaw = camYaw + Float.pi + input.stickX * 1.0
        let curSpeed = vecLength(j.vel)
        let targetSpeed = min(max(curSpeed + (-input.stickY) * 26 * dt, 0), 55)
        let groundY = MeshBuilder.heightAt(x: j.x, z: j.z)
        var desiredPitch = min(max(-input.stickY * 0.55, -0.5), 0.65)
        if j.y < groundY + 6 { desiredPitch = max(desiredPitch, 0.18) }
        if j.y < groundY + 2.5 { desiredPitch = max(desiredPitch, 0.45) }
        if j.y > 70 { desiredPitch = min(desiredPitch, -0.1) }
        let cp = cos(desiredPitch)
        let desiredDir = SIMD3<Float>(sin(desiredYaw) * cp, sin(desiredPitch), cos(desiredYaw) * cp)
        let k = 1 - exp(-3 * dt)
        j.vel = j.vel + (desiredDir * targetSpeed - j.vel) * k
        if curSpeed < 12 { j.vel.y -= 9 * dt }
        j.x += j.vel.x * dt
        j.y += j.vel.y * dt
        j.z += j.vel.z * dt
        let floorY = MeshBuilder.heightAt(x: j.x, z: j.z) + 1.0
        if j.y < floorY {
            let impact = -j.vel.y
            j.y = floorY
            jet = j
            if impact > 16 && curSpeed > 28 {
                let crashPos = SIMD3<Float>(j.x, j.y + 0.5, j.z)
                burst(at: crashPos, color: SIMD3<Float>(1, 0.5, 0.2), count: 26, speed: 7, life: 0.7, size: 0.22)
                flash(at: crashPos, color: SIMD3<Float>(1, 0.6, 0.25), size: 1.2)
                damagePlayer(20)
                dismountJet()
                return
            }
            if j.vel.y < 0 { j.vel.y = impact * 0.18 }
            j.y = floorY
        }
        if curSpeed > 4 {
            let fwd = vecLength(j.vel) > 0.001 ? vecNormalized(j.vel) : forwardDir(j.yaw)
            let tail = SIMD3<Float>(j.x, j.y, j.z) - fwd * 3.2
            burst(at: tail, color: SIMD3<Float>(1, 0.62, 0.2), count: 1, speed: 0.6, life: 0.25, size: 0.2)
        }
        j.yaw = atan2(j.vel.x, j.vel.z)
        let len = max(vecLength(j.vel), 0.001)
        j.pitch = asin(min(max(j.vel.y / len, -1), 1))
        jet = j
        playerX = j.x
        playerZ = j.z
        jumpOffset = max(0, j.y - MeshBuilder.heightAt(x: j.x, z: j.z))
        vy = 0
        playerYaw = j.yaw
    }

    // MARK: Voxel building

    func cellKey(_ gx: Int, _ gz: Int) -> String { "\(gx),\(gz)" }

    func blockCenter(_ gx: Int, _ gz: Int, _ level: Int) -> SIMD3<Float> {
        let cx = Float(gx) + 0.5
        let cz = Float(gz) + 0.5
        let base = MeshBuilder.heightAt(x: cx, z: cz) + Float(level)
        return SIMD3<Float>(cx, base + 0.5, cz)
    }

    func rebuildBlockIndex() {
        blockTopLevel = [:]
        for b in placedBlocks {
            let key = cellKey(b.gx, b.gz)
            blockTopLevel[key] = max(blockTopLevel[key] ?? -1, b.level)
        }
    }

    func saveBuildBlocks() {
        if let encoded = try? JSONEncoder().encode(placedBlocks) {
            UserDefaults.standard.set(encoded, forKey: "fruitsea_build_blocks_v1")
        }
    }

    func loadBuildBlocks() {
        if let data = UserDefaults.standard.data(forKey: "fruitsea_build_blocks_v1"),
           let decoded = try? JSONDecoder().decode([PlacedBlock].self, from: data) {
            placedBlocks = decoded
            rebuildBlockIndex()
        }
    }

    func buildBlockName() -> String {
        ["🌿 Трава", "🟫 Дерево", "🪨 Камень", "🧊 Стекло", "👑 Золото", "🧱 Кирпич", "🏖️ Песок", "💡 Свечение"][min(max(buildBlockType, 0), 7)]
    }

    func buildBlockColor(_ t: Int) -> SIMD3<Float> {
        switch t {
        case 1: return SIMD3<Float>(0.62, 0.45, 0.28)
        case 2: return SIMD3<Float>(0.52, 0.52, 0.55)
        case 3: return SIMD3<Float>(0.65, 0.85, 0.95)
        case 4: return SIMD3<Float>(0.98, 0.78, 0.25)
        case 5: return SIMD3<Float>(0.72, 0.32, 0.26)
        case 6: return SIMD3<Float>(0.90, 0.82, 0.58)
        case 7: return SIMD3<Float>(0.55, 0.95, 0.75)
        default: return SIMD3<Float>(0.38, 0.62, 0.30)
        }
    }

    func cycleBuildBlock() {
        buildBlockType = (buildBlockType + 1) % 8
    }

    func groundHeightAt(_ x: Float, _ z: Float) -> Float {
        let terr = MeshBuilder.heightAt(x: x, z: z)
        if mode != .build && mode != .survival { return terr }
        let gx = Int(x.rounded(.down))
        let gz = Int(z.rounded(.down))
        guard let top = blockTopLevel[cellKey(gx, gz)] else { return terr }
        let topY = MeshBuilder.heightAt(x: Float(gx) + 0.5, z: Float(gz) + 0.5) + Float(top + 1)
        if topY <= terr + jumpOffset + 1.05 {
            return max(terr, topY)
        }
        return terr
    }

    func isBlockedByBlock(_ x: Float, _ z: Float) -> Bool {
        let gx = Int(x.rounded(.down))
        let gz = Int(z.rounded(.down))
        guard let top = blockTopLevel[cellKey(gx, gz)] else { return false }
        let terr = MeshBuilder.heightAt(x: x, z: z)
        let topY = MeshBuilder.heightAt(x: Float(gx) + 0.5, z: Float(gz) + 0.5) + Float(top + 1)
        return topY > terr + jumpOffset + 1.05
    }

    func buildTargetPoint() -> SIMD3<Float> {
        if aimMode, let aim = aimPoint {
            let dx = aim.x - playerX
            let dz = aim.z - playerZ
            if dx * dx + dz * dz < 18 * 18 { return aim }
        }
        return playerPosition() + forwardDir(playerYaw) * 3.2
    }

    func placeBlock() {
        guard castCooldown <= 0 else { return }
        let target = buildTargetPoint()
        let gx = Int(target.x.rounded(.down))
        let gz = Int(target.z.rounded(.down))
        let level = (blockTopLevel[cellKey(gx, gz)] ?? -1) + 1
        guard level < 16, placedBlocks.count < 800 else { return }
        placedBlocks.append(PlacedBlock(gx: gx, gz: gz, level: level, type: buildBlockType))
        rebuildBlockIndex()
        saveBuildBlocks()
        if buildBestHeight == 0 {
            buildBestHeight = UserDefaults.standard.integer(forKey: "fruitsea_build_best_height_v1")
        }
        let newHeight = level + 1
        if newHeight > buildBestHeight {
            let oldBest = buildBestHeight
            buildBestHeight = newHeight
            UserDefaults.standard.set(buildBestHeight, forKey: "fruitsea_build_best_height_v1")
            for threshold in [5, 10, 15] where oldBest < threshold && newHeight >= threshold {
                stats.gems += 5
                stats.money += 200 * threshold
                flash(at: blockCenter(gx, gz, level), color: SIMD3<Float>(1, 0.85, 0.3), size: 1.1)
                ringBurst(at: blockCenter(gx, gz, level), radius: 2.5, color: buildBlockColor(buildBlockType), count: 18)
            }
            saveAll()
        }
        castCooldown = 0.18
        burst(at: blockCenter(gx, gz, level), color: buildBlockColor(buildBlockType), count: 8, speed: 3, life: 0.4, size: 0.13)
    }

    func clearPlacedBlocks() {
        guard !placedBlocks.isEmpty else { return }
        let at = playerPosition() + SIMD3<Float>(0, 1.5, 0)
        placedBlocks = []
        rebuildBlockIndex()
        saveBuildBlocks()
        burst(at: at, color: SIMD3<Float>(0.8, 0.8, 0.85), count: 20, speed: 5, life: 0.6, size: 0.16)
    }

    func removeBlock() {
        let target = buildTargetPoint()
        let gx = Int(target.x.rounded(.down))
        let gz = Int(target.z.rounded(.down))
        if let top = blockTopLevel[cellKey(gx, gz)],
           let idx = placedBlocks.lastIndex(where: { $0.gx == gx && $0.gz == gz && $0.level == top }) {
            let removedType = placedBlocks[idx].type
            placedBlocks.remove(at: idx)
            burst(at: blockCenter(gx, gz, top), color: buildBlockColor(removedType), count: 8, speed: 3, life: 0.4, size: 0.13)
            rebuildBlockIndex()
            saveBuildBlocks()
            return
        }
        var bestIdx: Int? = nil
        var bestDistSq: Float = 9
        for i in placedBlocks.indices {
            let c = blockCenter(placedBlocks[i].gx, placedBlocks[i].gz, placedBlocks[i].level)
            let dx = c.x - target.x
            let dy = c.y - target.y
            let dz = c.z - target.z
            let d2 = dx * dx + dy * dy + dz * dz
            if d2 < bestDistSq {
                bestDistSq = d2
                bestIdx = i
            }
        }
        if let idx = bestIdx {
            let b = placedBlocks[idx]
            placedBlocks.remove(at: idx)
            burst(at: blockCenter(b.gx, b.gz, b.level), color: buildBlockColor(b.type), count: 8, speed: 3, life: 0.4, size: 0.13)
            rebuildBlockIndex()
            saveBuildBlocks()
        }
    }

    // MARK: Horror & arena

    func spawnGhosts(tier: Float = 1.2, extra: Int = 0) {
        enemies = []
        let spots: [(Float, Float)] = [(-14, 2), (12, -4), (-8, -14), (16, 10), (0, 18), (-22, -10)]
        let kinds = [1, 0, 3, 0, 1, 3]
        let total = 6 + max(0, extra)
        for i in 0..<total {
            var sx = spots[i % spots.count].0
            var sz = spots[i % spots.count].1
            if i >= spots.count {
                let p = scatterGroundPoints(count: 1, rng: &foodRNG, centerX: 0, centerZ: 0, radius: 26)[0]
                sx = p.x
                sz = p.z
            }
            spawnEnemy(atX: sx, z: sz, tier: tier, boss: false, kind: kinds[i % kinds.count],
                       torso: SIMD3<Float>(0.16, 0.16, 0.24), pants: SIMD3<Float>(0.07, 0.07, 0.11))
            if !enemies.isEmpty {
                enemies[enemies.count - 1].speed *= 0.8
            }
        }
    }

    func makeHorrorOrbs() {
        let spots: [(Float, Float)] = [(-18, 6), (20, -14), (8, 22), (-6, -24), (28, 14), (-24, -18)]
        horrorOrbs = spots.map { SIMD3<Float>($0.0, MeshBuilder.heightAt(x: $0.0, z: $0.1) + 1.6, $0.1) }
    }

    func spawnArenaWave() {
        enemies = []
        arenaWave += 1
        if arenaWave > arenaBestWave {
            arenaBestWave = arenaWave
            UserDefaults.standard.set(arenaBestWave, forKey: "fruitsea_arena_best_wave_v1")
        }
        let cx: Float = 150
        let cz: Float = -70
        let palettes: [(SIMD3<Float>, SIMD3<Float>)] = [
            (SIMD3<Float>(0.16, 0.5, 0.55), SIMD3<Float>(0.30, 0.26, 0.40)),
            (SIMD3<Float>(0.55, 0.30, 0.60), SIMD3<Float>(0.25, 0.25, 0.30)),
            (SIMD3<Float>(0.65, 0.45, 0.20), SIMD3<Float>(0.40, 0.30, 0.20))
        ]
        let count = min(3 + arenaWave, 8)
        for k in 0..<count {
            let a = Float(k) / Float(count) * Float.pi * 2 + Float(arenaWave)
            let kind = k % 3 == 0 ? (arenaWave >= 2 ? 2 : 1) : k % 3
            let pal = palettes[k % palettes.count]
            spawnEnemy(atX: cx + cos(a) * 11, z: cz + sin(a) * 11,
                       tier: 1.5 + Float(arenaWave) * 0.25, boss: false, kind: kind,
                       torso: pal.0, pants: pal.1)
        }
        // Бот-дуэлянт: быстрый стрелок, держит дистанцию и бьёт сгустками.
        spawnEnemy(atX: cx - 10, z: cz + 8, tier: 2.4, boss: false, kind: 3,
                   torso: SIMD3<Float>(0.85, 0.65, 0.20), pants: SIMD3<Float>(0.25, 0.20, 0.30))
        if !enemies.isEmpty {
            enemies[enemies.count - 1].speed = 5.4
            enemies[enemies.count - 1].damage = 8
            enemies[enemies.count - 1].scale = 1.1
        }
        if arenaWave % 3 == 0 {
            spawnEnemy(atX: cx, z: cz, tier: 2.2, boss: true,
                       torso: SIMD3<Float>(0.35, 0.2, 0.5), pants: SIMD3<Float>(0.15, 0.12, 0.2))
        }
        if arenaWave > 1 {
            stats.gems += 5
            hp = min(maxPlayerHp(), hp + maxPlayerHp() * 0.25)
            burst(at: playerPosition() + SIMD3<Float>(0, 1.5, 0), color: SIMD3<Float>(1, 0.85, 0.3), count: 18, speed: 5, life: 0.7, size: 0.18)
            saveAll()
        }
    }

    func updateMode(dt: Float) {
        switch mode {
        case .flight:
            if jetMounted, let j = jet {
                let jp = SIMD3<Float>(j.x, j.y, j.z)
                for idx in rings.indices where !rings[idx].collected {
                    if vecLength(jp - rings[idx].pos) < 3.4 {
                        rings[idx].collected = true
                        collectedRings += 1
                        stats.gems += 2
                        stats.money += 100
                        stats.mastery += 3
                        grantXPInternal(10)
                        saveAll()
                        flash(at: rings[idx].pos, color: SIMD3<Float>(1, 0.8, 0.25), size: 1.2)
                        ringBurst(at: rings[idx].pos, radius: 3, color: SIMD3<Float>(1, 0.8, 0.25), count: 20)
                        if collectedRings >= rings.count {
                            ringRespawnTimer = 6
                        }
                    }
                }
                let aliveNow = enemies.filter { $0.deadTimer < 0 }.count
                if aliveNow < prevFlightAlive {
                    let diff = prevFlightAlive - aliveNow
                    sortieKills += diff
                    flightScore += diff * 100
                    if sortieKills >= sortieTarget {
                        sortieKills = 0
                        sortieNum += 1
                        sortieTarget = min(12, sortieTarget + 2)
                        stats.money += 250 * sortieNum
                        stats.gems += 3
                        if flightScore > UserDefaults.standard.integer(forKey: "fruitsea_flight_best_score_v1") {
                            UserDefaults.standard.set(flightScore, forKey: "fruitsea_flight_best_score_v1")
                        }
                        saveAll()
                        flash(at: jp, color: SIMD3<Float>(1, 0.8, 0.3), size: 1.4)
                        ringBurst(at: jp, radius: 4, color: SIMD3<Float>(1, 0.8, 0.3), count: 24)
                        spawnInitialEnemies()
                    }
                }
                prevFlightAlive = enemies.filter { $0.deadTimer < 0 }.count
            }
            if ringRespawnTimer > 0 {
                ringRespawnTimer -= dt
                if ringRespawnTimer <= 0 {
                    for i in rings.indices { rings[i].collected = false }
                    collectedRings = 0
                }
            }
        case .horror:
            updateHorror()
        case .arena:
            updateArena(dt: dt)
        case .race:
            updateRace(dt: dt)
        case .survival:
            updateSurvival(dt: dt)
        default:
            break
        }
    }

    func updateHorror() {
        spawnRainDrops()
        let pp = playerPosition() + SIMD3<Float>(0, 1, 0)
        var idx = horrorOrbs.count - 1
        while idx >= 0 {
            if vecLength(pp - horrorOrbs[idx]) < 2.2 {
                let orbPos = horrorOrbs[idx]
                horrorOrbs.remove(at: idx)
                collectedSouls += 1
                stats.gems += 1
                flash(at: orbPos, color: SIMD3<Float>(0.45, 0.95, 1.0), size: 0.9)
                ringBurst(at: orbPos, radius: 2, color: SIMD3<Float>(0.45, 0.95, 1.0), count: 16)
                if collectedSouls >= 6 && !horrorPortalActive {
                    horrorPortalActive = true
                    stats.gems += 3
                    saveAll()
                    flash(at: horrorPortalPos(), color: SIMD3<Float>(0.45, 0.95, 1.0), size: 1.3)
                    ringBurst(at: horrorPortalPos(), radius: 3, color: SIMD3<Float>(0.45, 0.95, 1.0), count: 24)
                    break
                }
            }
            idx -= 1
        }
        if horrorPortalActive && vecLength(pp - horrorPortalPos()) < 2.6 {
            escapeHorror()
        }
    }

    func updateArena(dt: Float) {
        let aliveNow = enemies.filter { $0.deadTimer < 0 }.count
        if aliveNow < prevArenaAlive {
            arenaKills += prevArenaAlive - aliveNow
        }
        prevArenaAlive = aliveNow
        if aliveNow == 0 {
            arenaTimer -= dt
            if arenaTimer <= 0 {
                spawnArenaWave()
                arenaTimer = 2
                prevArenaAlive = enemies.filter { $0.deadTimer < 0 }.count
            }
        }
    }

    func raceTimeString() -> String {
        String(format: "%.1f", raceTime)
    }

    func raceBestString() -> String {
        raceBest > 0 ? String(format: "%.1f", raceBest) : "—"
    }

    func horrorPortalPos() -> SIMD3<Float> {
        SIMD3<Float>(-2, MeshBuilder.heightAt(x: -2, z: 12) + 1.7, 12)
    }

    func escapeHorror() {
        horrorPortalActive = false
        horrorEscapes += 1
        collectedSouls = 0
        stats.money += 1500
        stats.gems += 10
        grantXPInternal(80)
        saveAll()
        let pp = playerPosition() + SIMD3<Float>(0, 1.5, 0)
        flash(at: pp, color: SIMD3<Float>(0.45, 0.95, 1.0), size: 1.4)
        ringBurst(at: pp, radius: 4, color: SIMD3<Float>(0.45, 0.95, 1.0), count: 30)
        spawnGhosts(tier: 1.2 + Float(horrorEscapes) * 0.15, extra: min(6, horrorEscapes))
        makeHorrorOrbs()
    }

    func buildHorrorPortal(into vertices: inout [Vertex]) {
        guard horrorPortalActive else { return }
        let center = horrorPortalPos()
        let cyan = SIMD3<Float>(0.45, 0.95, 1.0)
        for k in 0..<12 {
            let a = elapsed * 1.5 + Float(k) / 12 * Float.pi * 2
            let p = center + SIMD3<Float>(cos(a) * 2.2, sin(a) * 2.2, 0)
            addPartBox(center: p, size: SIMD3<Float>(0.5, 0.5, 0.5), color: cyan, yaw: a, into: &vertices)
        }
        addPartBox(center: center, size: SIMD3<Float>(0.9, 0.9, 0.9), color: SIMD3<Float>(0.8, 1.0, 1.0), yaw: -elapsed * 2, into: &vertices)
    }

    // MARK: Mode visuals

    func jetPart(origin: SIMD3<Float>, yaw: Float, pitch: Float, local: SIMD3<Float>,
                 size: SIMD3<Float>, color: SIMD3<Float>, into vertices: inout [Vertex]) {
        let world = origin + rotated(local, yaw: yaw, pitch: pitch, roll: 0)
        addPartBox(center: world, size: size, color: color, yaw: yaw, pitch: pitch, into: &vertices)
    }

    func buildJet(_ j: FighterJet, into vertices: inout [Vertex]) {
        let jetGroundY = MeshBuilder.heightAt(x: j.x, z: j.z) + 0.07
        let altitude = max(0, j.y - jetGroundY)
        let shadowAlpha = min(1, max(0.25, 1 - altitude / 34))
        addBlobShadow(center: SIMD3<Float>(j.x, jetGroundY, j.z), radius: 2.9 + altitude * 0.05, alpha: shadowAlpha, into: &vertices)
        let origin = SIMD3<Float>(j.x, j.y, j.z)
        let steel = SIMD3<Float>(0.55, 0.62, 0.72)
        let accent = SIMD3<Float>(0.20, 0.45, 0.85)
        jetPart(origin: origin, yaw: j.yaw, pitch: j.pitch, local: SIMD3<Float>(0, 0, 0), size: SIMD3<Float>(1.1, 0.7, 5.2), color: steel, into: &vertices)
        jetPart(origin: origin, yaw: j.yaw, pitch: j.pitch, local: SIMD3<Float>(0, 0.05, 3.1), size: SIMD3<Float>(0.65, 0.45, 1.6), color: SIMD3<Float>(0.75, 0.80, 0.88), into: &vertices)
        jetPart(origin: origin, yaw: j.yaw, pitch: j.pitch, local: SIMD3<Float>(0, 0, 0.2), size: SIMD3<Float>(5.6, 0.22, 1.1), color: accent, into: &vertices)
        jetPart(origin: origin, yaw: j.yaw, pitch: j.pitch, local: SIMD3<Float>(-2.7, 0, 0.2), size: SIMD3<Float>(0.5, 0.3, 0.9), color: SIMD3<Float>(0.95, 0.55, 0.15), into: &vertices)
        jetPart(origin: origin, yaw: j.yaw, pitch: j.pitch, local: SIMD3<Float>(2.7, 0, 0.2), size: SIMD3<Float>(0.5, 0.3, 0.9), color: SIMD3<Float>(0.95, 0.55, 0.15), into: &vertices)
        jetPart(origin: origin, yaw: j.yaw, pitch: j.pitch, local: SIMD3<Float>(0, 0.15, -2.5), size: SIMD3<Float>(2.2, 0.18, 0.8), color: accent, into: &vertices)
        jetPart(origin: origin, yaw: j.yaw, pitch: j.pitch, local: SIMD3<Float>(0, 0.75, -2.5), size: SIMD3<Float>(0.18, 1.0, 0.8), color: SIMD3<Float>(0.95, 0.55, 0.15), into: &vertices)
        jetPart(origin: origin, yaw: j.yaw, pitch: j.pitch, local: SIMD3<Float>(0, 0.55, 0.4), size: SIMD3<Float>(0.8, 0.45, 1.6), color: SIMD3<Float>(0.10, 0.14, 0.20), into: &vertices)
        if jetMounted {
            jetPart(origin: origin, yaw: j.yaw, pitch: j.pitch, local: SIMD3<Float>(0, 0.95, -0.2), size: SIMD3<Float>(0.5, 0.5, 0.5), color: SIMD3<Float>(1, 0.55, 0.15), into: &vertices)
        }
        let sp = vecLength(j.vel)
        if sp > 4 {
            let flame = min(1.6, sp * 0.03)
            jetPart(origin: origin, yaw: j.yaw, pitch: j.pitch, local: SIMD3<Float>(0, 0, -2.8 - flame * 0.5), size: SIMD3<Float>(0.45, 0.45, flame), color: SIMD3<Float>(1, 0.62, 0.2), into: &vertices)
        }
    }

    func buildPlacedBlocks(into vertices: inout [Vertex]) {
        guard mode == .build || mode == .survival else { return }
        for b in placedBlocks {
            addPartBox(center: blockCenter(b.gx, b.gz, b.level),
                       size: SIMD3<Float>(1, 1, 1), color: buildBlockColor(b.type), into: &vertices)
        }
    }

    func buildFlightRings(into vertices: inout [Vertex]) {
        let gold = SIMD3<Float>(1.0, 0.8, 0.25)
        for (idx, ring) in rings.enumerated() where !ring.collected {
            if mode == .race && idx != raceIndex { continue }
            let seg: Float = mode == .race ? 0.8 + sin(elapsed * 6) * 0.15 : 0.55
            if mode == .race {
                addPartBox(center: ring.pos + SIMD3<Float>(0, 14, 0), size: SIMD3<Float>(0.28, 28, 0.28), color: gold, into: &vertices)
            }
            let right = SIMD3<Float>(cos(ring.yaw), 0, -sin(ring.yaw))
            for k in 0..<10 {
                let a = elapsed * 0.8 + Float(k) / 10 * Float.pi * 2
                let p = ring.pos + right * (cos(a) * 3.0) + SIMD3<Float>(0, sin(a) * 3.0, 0)
                addPartBox(center: p, size: SIMD3<Float>(seg, seg, seg), color: gold, yaw: a, into: &vertices)
            }
        }
    }

    func buildHorrorOrbs(into vertices: inout [Vertex]) {
        for (i, orb) in horrorOrbs.enumerated() {
            let bob = orb + SIMD3<Float>(0, sin(elapsed * 2 + Float(i)) * 0.2, 0)
            addPartBox(center: bob, size: SIMD3<Float>(0.9, 0.9, 0.9), color: SIMD3<Float>(0.10, 0.35, 0.40), yaw: elapsed * 3 + Float(i), into: &vertices)
            addPartBox(center: bob, size: SIMD3<Float>(0.45, 0.45, 0.45), color: SIMD3<Float>(0.45, 0.95, 1.0), yaw: -elapsed * 4, into: &vertices)
            addPartBox(center: bob + SIMD3<Float>(0, 3.2, 0), size: SIMD3<Float>(0.16, 6.4, 0.16), color: SIMD3<Float>(0.35, 0.85, 0.9), into: &vertices)
        }
    }

    // MARK: Racing (time trial)

    func resetRaceRun() {
        raceTime = 0
        raceIndex = 0
        raceFinished = false
        raceCountdown = 0
        if raceBest <= 0 {
            raceBest = UserDefaults.standard.float(forKey: "fruitsea_race_best_v1")
        }
        for i in rings.indices { rings[i].collected = false }
        collectedRings = 0
    }

    func updateRace(dt: Float) {
        guard !raceFinished, jetMounted, let j = jet else { return }
        if raceCountdown > 0 {
            raceCountdown -= dt
            return
        }
        raceTime += dt
        guard rings.indices.contains(raceIndex) else { return }
        let jp = SIMD3<Float>(j.x, j.y, j.z)
        if vecLength(jp - rings[raceIndex].pos) < 3.4 {
            let passed = rings[raceIndex]
            rings[raceIndex].collected = true
            collectedRings += 1
            raceIndex += 1
            flash(at: passed.pos, color: SIMD3<Float>(0.5, 1, 0.6), size: 1.0)
            ringBurst(at: passed.pos, radius: 3, color: SIMD3<Float>(0.5, 1, 0.6), count: 18)
            if raceIndex >= rings.count {
                raceFinished = true
                stats.money += max(150, 1500 - Int(raceTime) * 12)
                stats.gems += 5
                grantXPInternal(40)
                if raceBest <= 0 || raceTime < raceBest {
                    raceBest = raceTime
                    UserDefaults.standard.set(raceBest, forKey: "fruitsea_race_best_v1")
                }
                saveAll()
                flash(at: jp, color: SIMD3<Float>(1, 0.85, 0.3), size: 1.6)
                ringBurst(at: jp, radius: 5, color: SIMD3<Float>(1, 0.85, 0.3), count: 26)
            }
        }
    }

    // MARK: Survival

    func survivalPhaseName() -> String {
        switch survivalCycle.phase {
        case .day: return "день"
        case .dusk: return "сумерки"
        case .night: return "ночь"
        case .dawn: return "рассвет"
        }
    }

    func resetSurvivalRun() {
        survivalCycle.reset()
        if survivalBestDays == 0 { survivalBestDays = UserDefaults.standard.integer(forKey: "fruitsea_survival_best_days_v1") }
        survivalTime = 0
        hunger = 100
        survivalDays = 0
        starveTimer = 0
        lastSurvivalNight = false
        foodPickups = scatterGroundPoints(count: 6, rng: &foodRNG, centerX: 0, centerZ: 0, radius: 24)
    }

    func updateSurvival(dt: Float) {
        survivalTime += dt
        let newDay = survivalCycle.update(dt)
        let nightNow = survivalCycle.isNight
        if nightNow && !lastSurvivalNight {
            spawnGhosts(tier: 1.2 + Float(survivalDays) * 0.1, extra: min(6, survivalDays * 2))
            burst(at: playerPosition() + SIMD3<Float>(0, 2, 0), color: SIMD3<Float>(0.5, 0.4, 0.9), count: 16, speed: 4, life: 0.6, size: 0.18)
        }
        if newDay {
            survivalDays += 1
            if survivalDays > survivalBestDays {
                survivalBestDays = survivalDays
                UserDefaults.standard.set(survivalBestDays, forKey: "fruitsea_survival_best_days_v1")
            }
            stats.gems += 10
            stats.money += 300
            spawnInitialEnemies()
            saveAll()
            flash(at: playerPosition() + SIMD3<Float>(0, 2, 0), color: SIMD3<Float>(1, 0.9, 0.5), size: 1.0)
        }
        if nightNow { spawnRainDrops() }
        lastSurvivalNight = nightNow
        hunger = max(0, hunger - dt * 100 / 150)
        if hunger <= 0 {
            starveTimer += dt
            if starveTimer >= 1 {
                starveTimer = 0
                damagePlayer(2)
            }
        }
        let pp = playerPosition() + SIMD3<Float>(0, 1, 0)
        var i = foodPickups.count - 1
        while i >= 0 {
            if vecLength(pp - foodPickups[i]) < 2.3 {
                let at = foodPickups[i]
                hunger = min(100, hunger + 45)
                hp = min(maxPlayerHp(), hp + 12)
                stats.gems += 1
                burst(at: at, color: SIMD3<Float>(0.5, 0.95, 0.4), count: 12, speed: 3.5, life: 0.5, size: 0.15)
                foodPickups[i] = scatterGroundPoints(count: 1, rng: &foodRNG, centerX: 0, centerZ: 0, radius: 24)[0]
            }
            i -= 1
        }
    }

    func buildFoodPickups(into vertices: inout [Vertex]) {
        guard mode == .survival else { return }
        for (i, food) in foodPickups.enumerated() {
            let bob = food + SIMD3<Float>(0, sin(elapsed * 2.2 + Float(i) * 1.7) * 0.15, 0)
            addPartBox(center: bob, size: SIMD3<Float>(0.55, 0.4, 0.55), color: SIMD3<Float>(0.30, 0.55, 0.28), yaw: elapsed + Float(i), into: &vertices)
            addPartBox(center: bob + SIMD3<Float>(0, 0.35, 0), size: SIMD3<Float>(0.32, 0.32, 0.32), color: SIMD3<Float>(0.90, 0.25, 0.25), yaw: -elapsed * 1.5, into: &vertices)
        }
    }

    // MARK: Atmosphere (clouds, stars, rain, torches, ghost preview)

    func spawnRainDrops() {
        guard particles.count < 900 else { return }
        let pp = playerPosition()
        for _ in 0..<10 {
            let ox = Float.random(in: -13...13)
            let oz = Float.random(in: -13...13)
            let oy = 8 + Float.random(in: 0...4)
            particles.append(Particle(
                pos: SIMD3<Float>(pp.x + ox, pp.y + oy, pp.z + oz),
                vel: SIMD3<Float>(-1.5, -19, 0.5),
                life: 0.55, maxLife: 0.55, size: 0.09,
                color: SIMD3<Float>(0.6, 0.75, 0.95), grav: 0
            ))
        }
    }

    func buildClouds(into vertices: inout [Vertex]) {
        if mode == .horror { return }
        if cloudBases.isEmpty {
            var rng = SimpleRNG(seed: 777)
            for _ in 0..<22 {
                let x = -140 + rng.nextFloat() * 340
                let z = -160 + rng.nextFloat() * 280
                let y = 42 + rng.nextFloat() * 16
                let s = 4 + rng.nextFloat() * 7
                cloudBases.append((x, z, y, s))
            }
        }
        let white = SIMD3<Float>(0.96, 0.97, 1.0)
        let span: Float = 360
        for (i, c) in cloudBases.enumerated() {
            var wx = (c.0 + elapsed * 1.1 + 160).truncatingRemainder(dividingBy: span)
            if wx < 0 { wx += span }
            wx -= 160
            let center = SIMD3<Float>(wx, c.2, c.1)
            addPartBox(center: center, size: SIMD3<Float>(c.3 * 2.2, c.3 * 0.55, c.3 * 1.2), color: white, into: &vertices)
            addPartBox(center: center + SIMD3<Float>(c.3 * 0.9, c.3 * 0.3, c.3 * 0.3), size: SIMD3<Float>(c.3 * 1.3, c.3 * 0.45, c.3 * 0.9), color: white, yaw: Float(i), into: &vertices)
        }
    }

    func buildStars(into vertices: inout [Vertex]) {
        let sky = computeSky(mode: mode, cycle: survivalCycle)
        guard sky.nightFactor > 0.4 else { return }
        if starDirs.isEmpty {
            var rng = SimpleRNG(seed: 4242)
            for _ in 0..<90 {
                let a = rng.nextFloat() * Float.pi * 2
                let y = 0.25 + rng.nextFloat() * 0.75
                let rr = sqrt(max(0, 1 - y * y))
                starDirs.append(vecNormalized(SIMD3<Float>(cos(a) * rr, y, sin(a) * rr)))
            }
        }
        let center = playerPosition()
        for (i, d) in starDirs.enumerated() {
            let tw = 0.7 + 0.3 * sin(elapsed * 2 + Float(i) * 1.7)
            let sz = 1.1 * tw * sky.nightFactor
            let col = SIMD3<Float>(0.9, 0.93, 1.0) * (0.35 + 0.65 * sky.nightFactor)
            addPartBox(center: center + d * 175, size: SIMD3<Float>(sz, sz, sz), color: col, into: &vertices)
        }
    }

    func buildArenaTorches(into vertices: inout [Vertex]) {
        guard mode == .arena else { return }
        let cx: Float = 150
        let cz: Float = -70
        let pole = SIMD3<Float>(0.35, 0.25, 0.18)
        for k in 0..<4 {
            let a = Float(k) / 4 * Float.pi * 2 + Float.pi / 4
            let tx = cx + cos(a) * 15
            let tz = cz + sin(a) * 15
            let gy = MeshBuilder.heightAt(x: tx, z: tz)
            addPartBox(center: SIMD3<Float>(tx, gy + 1.6, tz), size: SIMD3<Float>(0.35, 3.2, 0.35), color: pole, into: &vertices)
            let flick = 0.85 + sin(elapsed * 11 + Float(k) * 2.4) * 0.18
            addPartBox(center: SIMD3<Float>(tx, gy + 3.6, tz), size: SIMD3<Float>(0.55 * flick, 0.9 * flick, 0.55 * flick), color: SIMD3<Float>(1, 0.6, 0.2), yaw: elapsed * 3 + Float(k), into: &vertices)
            addPartBox(center: SIMD3<Float>(tx, gy + 4.3, tz), size: SIMD3<Float>(0.3, 0.5, 0.3), color: SIMD3<Float>(1, 0.85, 0.4), yaw: -elapsed * 4, into: &vertices)
        }
    }

    func buildBlockGhost(into vertices: inout [Vertex]) {
        guard mode == .build || mode == .survival else { return }
        let target = buildTargetPoint()
        let gx = Int(target.x.rounded(.down))
        let gz = Int(target.z.rounded(.down))
        let level = (blockTopLevel[cellKey(gx, gz)] ?? -1) + 1
        guard level < 16 else { return }
        let center = blockCenter(gx, gz, level)
        let pulse = 0.75 + sin(elapsed * 6) * 0.25
        let col = SIMD3<Float>(1.0, 0.95, 0.6) * pulse + SIMD3<Float>(0.25, 0.2, 0.0)
        addCubeEdges(center: center, half: 0.53, thickness: 0.09, color: col, into: &vertices)
    }

}
