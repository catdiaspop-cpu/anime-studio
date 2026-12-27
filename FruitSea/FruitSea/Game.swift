import Foundation
import simd

// MARK: - Persistent data

struct PlayerStats: Codable {
    var level: Int = 1
    var xp: Int = 0
    var money: Int = 100
    var gems: Int = 5
    var mastery: Int = 0
    var kills: Int = 0
    var xpNext: Int { 40 + (level - 1) * 30 }
}

struct AbilityDef: Codable {
    var name: String = "Моя сила"
    var element: Int = 0
    var size: Float = 1
    var blocks: [AbilityBlock] = []
}

/// Блок пользователя: готовая программа-фрагмент, которую можно вставлять в
/// любую способность из конструктора (макрос на таймлайне).
struct CustomBlockDef: Codable {
    var name: String = "Мой блок"
    var blocks: [AbilityBlock] = []
}

struct LegacyAbilityDef: Codable {
    var name: String = "Сила"
    var element: Int = 0
    var kind: Int = 0
    var speed: Float = 24
    var size: Float = 1
    var damage: Float = 25
    var count: Int = 1
    var homing: Bool = false
    var pierce: Int? = nil
    var split: Bool? = nil
    var homingStrength: Float? = nil
}

struct LegacySaveData: Codable {
    var stats: PlayerStats = PlayerStats()
    var customs: [LegacyAbilityDef] = []
    var questStep: Int = 0
}
struct SaveData: Codable {
    var stats: PlayerStats = PlayerStats()
    var customs: [AbilityDef] = []
    var questStep: Int = 0
}

/// Отдельные игры в хабе. FruitSea — приключение; остальные — свои режимы
/// со своими правилами поверх того же мира и рендера.
enum GameMode {
    case adventure
    case flight
    case build
    case horror
    case arena
}

struct FighterJet {
    var x: Float = 25
    var y: Float = 0
    var z: Float = 8
    var yaw: Float = 0
    var pitch: Float = 0
    var vel: SIMD3<Float> = SIMD3<Float>(0, 0, 0)
}

struct FlightRing {
    var pos: SIMD3<Float>
    var yaw: Float = 0
    var collected: Bool = false
}

struct PlacedBlock: Codable {
    var gx: Int = 0
    var gz: Int = 0
    var level: Int = 0
    var type: Int = 0
}

// MARK: - Entities

struct Enemy {
    var spawnX: Float
    var spawnZ: Float
    var x: Float
    var z: Float
    var facing: Float = 0
    var hp: Float
    var maxHp: Float
    var damage: Float
    var speed: Float
    var scale: Float = 1
    var isBoss: Bool = false
    var torsoColor: SIMD3<Float>
    var pantsColor: SIMD3<Float>
    var walkPhase: Float = 0
    var attackCooldown: Float = 0
    var swing: Float = -1
    var hitFlash: Float = 0
    var knockX: Float = 0
    var knockZ: Float = 0
    var slowTimer: Float = 0
    var deadTimer: Float = -1
    var deathAnim: Float = 0
    var wanderX: Float = 0
    var wanderZ: Float = 0
    var wanderTimer: Float = 0
    var kind: Int = 0
    var shootTimer: Float = 0
}

struct Projectile {
    var id: Int
    var kind: Int = 0
    var element: Int = 0
    var pos: SIMD3<Float>
    var vel: SIMD3<Float>
    var life: Float = 1
    var damage: Float = 10
    var size: Float = 1
    var homing: Bool = false
    var pierce: Int = 0
    var split: Bool = false
    var didSplit: Bool = false
    var homingStrength: Float = 1
    var hitIds: [Int] = []
}

struct AbilityBlock: Codable {
    var type: Int = 0
    var p1: Float = 0
    var p2: Float = 0
    var flags: Int = 0
    var element: Int = -1
}

struct ProgramInstance {
    var blocks: [AbilityBlock]
    var element: Int
    var size: Float
    var pc: Int = 0
    var wait: Float = 0
    var loopStack: [(Int, Int)] = []
    var jumps: [Int: Int] = [:]
}

struct Zone {
    var pos: SIMD3<Float>
    var radius: Float
    var life: Float
    var dps: Float
    var element: Int
    var tick: Float = 0
}

struct Particle {
    var pos: SIMD3<Float>
    var vel: SIMD3<Float>
    var life: Float
    var maxLife: Float
    var size: Float
    var color: SIMD3<Float>
    var grav: Float = 1
}

func turnToward(_ current: Float, _ target: Float, _ maxStep: Float) -> Float {
    var diff = target - current
    while diff > Float.pi { diff -= 2 * Float.pi }
    while diff < -Float.pi { diff += 2 * Float.pi }
    if diff > maxStep { return current + maxStep }
    if diff < -maxStep { return current - maxStep }
    return target
}

// MARK: - Game

final class Game {
    // Persisted
    var stats = PlayerStats()
    var customs: [AbilityDef] = []
    var customBlocks: [CustomBlockDef] = []
    var questStep: Int = 0
    var questKillCount: Int = 0
    var bossQuestDone: Bool = false

    // Admin flags
    var godMode: Bool = false
    var speedMultiplier: Float = 1
    var damageMultiplier: Float = 1

    // Player state
    var playerX: Float = 5
    var playerZ: Float = 9
    var playerYaw: Float = -2.63
    var jumpOffset: Float = 0
    var vy: Float = 0
    var walkPhase: Float = 0
    var moveBlend: Float = 0
    var elapsed: Float = 0
    var hp: Float = 100
    var attackCooldown: Float = 0
    var swingTimer: Float = -1
    var castCooldown: Float = 0
    var dashCooldown: Float = 0
    var dashVelX: Float = 0
    var dashVelZ: Float = 0
    var hurtFlash: Float = 0
    var shieldTimer: Float = 0

    // Camera (third person follow)
    var camYaw: Float = 0
    var camPitch: Float = 0.42
    let camDistance: Float = 9.5

    // World entities
    var enemies: [Enemy] = []
    var projectiles: [Projectile] = []
    var programs: [ProgramInstance] = []
    var zones: [Zone] = []
    var particles: [Particle] = []
    var nextProjectileId: Int = 1
    var ridingId: Int? = nil
    var portalCooldown: Float = 0
    var aimMode: Bool = false
    var aimPoint: SIMD3<Float>? = nil
    var aimBlend: Float = 0
    var mode: GameMode = .adventure
    var isPaused: Bool = false
    var jet: FighterJet? = nil
    var jetMounted: Bool = false
    var rings: [FlightRing] = []
    var collectedRings: Int = 0
    var ringRespawnTimer: Float = 0
    var placedBlocks: [PlacedBlock] = []
    var blockTopLevel: [String: Int] = [:]
    var buildBlockType: Int = 0
    var horrorOrbs: [SIMD3<Float>] = []
    var collectedSouls: Int = 0
    var arenaWave: Int = 0
    var arenaTimer: Float = 0
    let portalAX: Float = 27
    let portalAZ: Float = 11
    let portalBX: Float = 121
    let portalBZ: Float = -53

    init() {
        camYaw = playerYaw + Float.pi
        loadAll()
        loadBuildBlocks()
        hp = maxPlayerHp()
        spawnInitialEnemies()
    }

    // MARK: Derived values

    func maxPlayerHp() -> Float {
        100 + Float(stats.level - 1) * 12
    }

    func playerPosition() -> SIMD3<Float> {
        SIMD3<Float>(playerX, groundHeightAt(playerX, playerZ) + jumpOffset, playerZ)
    }

    func cameraTarget() -> SIMD3<Float> {
        var target = playerPosition() + SIMD3<Float>(0, 1.7, 0)
        if aimBlend > 0.001 {
            // Over-the-shoulder framing in aim mode: shift the look target to
            // the right and up so the centre dot sits beside the hero's head.
            let right = SIMD3<Float>(cos(camYaw), 0, -sin(camYaw))
            target += right * (1.25 * aimBlend)
            target.y += 0.35 * aimBlend
        }
        return target
    }

    func cameraEye() -> SIMD3<Float> {
        let target = cameraTarget()
        let cp = cos(camPitch)
        let dist = camDistance - 1.6 * aimBlend
        var eye = target + SIMD3<Float>(
            dist * cp * sin(camYaw),
            dist * sin(camPitch),
            dist * cp * cos(camYaw)
        )
        let groundY = MeshBuilder.heightAt(x: eye.x, z: eye.z) + 0.7
        eye.y = max(eye.y, groundY)
        return eye
    }

    func forwardDir(_ yaw: Float) -> SIMD3<Float> {
        SIMD3<Float>(sin(yaw), 0, cos(yaw))
    }

    func elementColor(_ e: Int) -> SIMD3<Float> {
        switch e {
        case 1: return SIMD3<Float>(0.55, 0.85, 1.0)
        case 2: return SIMD3<Float>(0.65, 0.75, 1.0)
        case 3: return SIMD3<Float>(0.65, 0.35, 0.95)
        default: return SIMD3<Float>(1.0, 0.5, 0.15)
        }
    }

    func questDescription() -> String {
        switch mode {
        case .flight:
            return jetMounted ? "✈️ Полёт: колец \(collectedRings)/\(rings.count) · 🔥 — огонь, ⚔️ — ракета, 💨 — выйти" : "✈️ Подойди к истребителю и нажми 🔥, чтобы сесть"
        case .build:
            return "🧱 Блок: \(buildBlockName()) · 🔥 — поставить, ⚔️ — убрать, 🔄 — сменить"
        case .horror:
            return "👻 Души: \(collectedSouls)/6 · призраки уже ищут тебя…"
        case .arena:
            let alive = enemies.filter { $0.deadTimer < 0 }.count
            return "⚔️ Арена: волна \(max(1, arenaWave)) · врагов: \(alive)"
        case .adventure:
            break
        }
        switch questStep {
        case 0: return "Задание: победи врагов \(questKillCount)/5  (награда 500🪙)"
        case 1: return "Задание: достигни 3 уровня  (сейчас \(stats.level))"
        case 2: return "Задание: победи БОССА на втором острове 🏝️"
        case 3: return "Задание: создай свою способность (кнопка ✨ СВОЯ СИЛА)"
        default: return "Ты легенда морей! Качайся и богатей дальше 🌊"
        }
    }

    func enemyCenter(_ index: Int) -> SIMD3<Float> {
        let e = enemies[index]
        return SIMD3<Float>(e.x, MeshBuilder.heightAt(x: e.x, z: e.z) + 1.2 * e.scale, e.z)
    }

    // MARK: Persistence

    func saveAll() {
        let data = SaveData(stats: stats, customs: customs, questStep: questStep)
        if let encoded = try? JSONEncoder().encode(data) {
            UserDefaults.standard.set(encoded, forKey: "fruitsea_save_v2")
        }
    }

    func loadAll() {
        if let data = UserDefaults.standard.data(forKey: "fruitsea_save_v2"),
           let decoded = try? JSONDecoder().decode(SaveData.self, from: data) {
            stats = decoded.stats
            customs = decoded.customs
            questStep = decoded.questStep
            loadCustomBlocks()
            return
        }
        if let data = UserDefaults.standard.data(forKey: "fruitsea_save_v1"),
           let legacy = try? JSONDecoder().decode(LegacySaveData.self, from: data) {
            stats = legacy.stats
            questStep = legacy.questStep
            customs = legacy.customs.map { convertLegacy($0) }
            saveAll()
        }
        loadCustomBlocks()
    }

    func convertLegacy(_ l: LegacyAbilityDef) -> AbilityDef {
        var def = AbilityDef()
        def.name = l.name
        def.element = l.element
        def.size = l.size
        switch l.kind {
        case 1:
            def.blocks = [AbilityBlock(type: 1, p1: l.speed, p2: l.damage)]
        case 2:
            def.blocks = [AbilityBlock(type: 2, p1: l.speed, p2: l.damage)]
        case 3:
            def.blocks = [AbilityBlock(type: 3, p1: Float(max(1, l.count * 2)), p2: l.damage)]
        case 4:
            def.blocks = [AbilityBlock(type: 4, p1: l.speed, p2: l.damage)]
        case 5:
            def.blocks = [AbilityBlock(type: 5, p1: l.damage, p2: 0)]
        default:
            var flags = 0
            if l.homing { flags |= 1 }
            if l.split ?? false { flags |= 2 }
            flags |= (min(3, l.pierce ?? 0) << 2)
            def.blocks = [AbilityBlock(type: 0, p1: l.speed, p2: l.damage, flags: flags)]
        }
        return def
    }
    func saveCustomBlocks() {
        if let encoded = try? JSONEncoder().encode(customBlocks) {
            UserDefaults.standard.set(encoded, forKey: "fruitsea_custom_blocks_v1")
        }
    }

    func loadCustomBlocks() {
        if let data = UserDefaults.standard.data(forKey: "fruitsea_custom_blocks_v1"),
           let decoded = try? JSONDecoder().decode([CustomBlockDef].self, from: data) {
            customBlocks = decoded
        }
    }

    func resetAll() {
        stats = PlayerStats()
        customs = []
        customBlocks = []
        saveCustomBlocks()
        placedBlocks = []
        saveBuildBlocks()
        rebuildBlockIndex()
        questStep = 0
        questKillCount = 0
        bossQuestDone = false
        hp = maxPlayerHp()
        playerX = 5
        playerZ = 9
        playerYaw = -2.63
        camYaw = playerYaw + Float.pi
        jumpOffset = 0
        vy = 0
        dashVelX = 0
        dashVelZ = 0
        ridingId = nil
        projectiles = []
        particles = []
        spawnInitialEnemies()
        saveAll()
    }

    // MARK: Progression

    func grantXPInternal(_ amount: Int) {
        stats.xp += amount
        while stats.xp >= stats.xpNext {
            stats.xp -= stats.xpNext
            stats.level += 1
            hp = min(maxPlayerHp(), hp + 40)
            burst(at: playerPosition() + SIMD3<Float>(0, 2, 0),
                  color: SIMD3<Float>(1.0, 0.85, 0.3), count: 20, speed: 5, life: 0.8, size: 0.2)
            ringBurst(at: playerPosition() + SIMD3<Float>(0, 0.4, 0), radius: 3, color: SIMD3<Float>(1.0, 0.85, 0.3), count: 22)
        }
    }

    func grantXP(_ amount: Int) {
        grantXPInternal(amount)
        checkQuests()
    }

    func normalizeXP() {
        grantXPInternal(0)
        checkQuests()
    }

    func checkQuests() {
        var changed = true
        var guardIter = 0
        while changed && guardIter < 6 {
            guardIter += 1
            changed = false
            if questStep == 0 && questKillCount >= 5 {
                questKillCount = 0
                stats.money += 500
                stats.gems += 10
                grantXPInternal(40)
                hp = min(maxPlayerHp(), hp + 40)
                questStep = 1
                changed = true
            } else if questStep == 1 && stats.level >= 3 {
                stats.money += 1000
                questStep = 2
                spawnEnemy(atX: 150, z: -70, tier: 2.2, boss: true,
                           torso: SIMD3<Float>(0.35, 0.2, 0.5), pants: SIMD3<Float>(0.15, 0.12, 0.2))
                changed = true
            } else if questStep == 2 && bossQuestDone {
                bossQuestDone = false
                stats.money += 3000
                stats.gems += 25
                grantXPInternal(120)
                questStep = 3
                changed = true
            } else if questStep == 3 && !customs.isEmpty {
                stats.gems += 5
                questStep = 4
                changed = true
            }
        }
        saveAll()
    }

    // MARK: Spawning

    func spawnInitialEnemies() {
        enemies = []
        let palettes: [(SIMD3<Float>, SIMD3<Float>)] = [
            (SIMD3<Float>(0.16, 0.5, 0.55), SIMD3<Float>(0.30, 0.26, 0.40)),
            (SIMD3<Float>(0.55, 0.30, 0.60), SIMD3<Float>(0.25, 0.25, 0.30)),
            (SIMD3<Float>(0.65, 0.45, 0.20), SIMD3<Float>(0.40, 0.30, 0.20)),
            (SIMD3<Float>(0.30, 0.55, 0.30), SIMD3<Float>(0.35, 0.30, 0.28))
        ]
        let spots1: [(Float, Float)] = [(-6, 2), (12, -2), (-12, -8), (0, -6), (15, 9), (-4, 14), (-20, 14), (26, -16)]
        let kinds1: [Int] = [0, 1, 0, 1, 0, 0, 0, 1]
        for (idx, spot) in spots1.enumerated() {
            let pal = palettes[idx % palettes.count]
            spawnEnemy(atX: spot.0, z: spot.1, tier: 1, boss: false, kind: kinds1[idx], torso: pal.0, pants: pal.1)
        }
        let spots2: [(Float, Float)] = [(140, -66), (158, -62), (146, -80), (162, -74), (136, -76), (128, -58), (172, -84)]
        let kinds2: [Int] = [0, 3, 2, 1, 3, 1, 3]
        for (idx, spot) in spots2.enumerated() {
            let pal = palettes[(idx + 1) % palettes.count]
            spawnEnemy(atX: spot.0, z: spot.1, tier: 1.7, boss: false, kind: kinds2[idx], torso: pal.0, pants: pal.1)
        }
    }

    func spawnEnemy(atX x: Float, z: Float, tier: Float, boss: Bool, kind: Int = 0, torso: SIMD3<Float>, pants: SIMD3<Float>) {
        var hpValue: Float = boss ? 340 : 36 * tier
        var dmgValue: Float = boss ? 16 : 6 * tier
        var speedValue: Float = boss ? 3.4 : 3.0 + tier * 0.35
        var scaleValue: Float = boss ? 1.85 : 1.0
        if !boss {
            switch kind {
            case 1:
                hpValue = 20 * tier; dmgValue = 4 * tier; speedValue = 5.4; scaleValue = 0.82
            case 2:
                hpValue = 115 * tier; dmgValue = 12 * tier; speedValue = 2.2; scaleValue = 1.45
            case 3:
                hpValue = 26 * tier; dmgValue = 5 * tier; speedValue = 2.6; scaleValue = 0.95
            default:
                break
            }
        }
        let e = Enemy(
            spawnX: x, spawnZ: z, x: x, z: z,
            hp: hpValue, maxHp: hpValue,
            damage: dmgValue,
            speed: speedValue,
            scale: scaleValue,
            isBoss: boss,
            torsoColor: torso, pantsColor: pants,
            wanderX: x, wanderZ: z,
            kind: kind
        )
        enemies.append(e)
    }

    func spawnBossFront() {
        let f = forwardDir(playerYaw)
        let x = playerX + f.x * 7
        let z = playerZ + f.z * 7
        spawnEnemy(atX: x, z: z, tier: 2, boss: true,
                   torso: SIMD3<Float>(0.35, 0.2, 0.5), pants: SIMD3<Float>(0.15, 0.12, 0.2))
    }

    func spawnEnemyFront() {
        let f = forwardDir(playerYaw)
        let palettes: [(SIMD3<Float>, SIMD3<Float>)] = [
            (SIMD3<Float>(0.16, 0.5, 0.55), SIMD3<Float>(0.30, 0.26, 0.40)),
            (SIMD3<Float>(0.55, 0.30, 0.60), SIMD3<Float>(0.25, 0.25, 0.30))
        ]
        let idx = Int.random(in: 0..<palettes.count)
        spawnEnemy(atX: playerX + f.x * 6, z: playerZ + f.z * 6, tier: 1, boss: false, kind: Int.random(in: 0...1),
                   torso: palettes[idx].0, pants: palettes[idx].1)
    }

    func teleportHome() {
        playerX = 5
        playerZ = 9
        playerYaw = -2.63
        camYaw = playerYaw + Float.pi
        jumpOffset = 0
        vy = 0
        ridingId = nil
    }

    func teleportIsland2() {
        playerX = portalBX - 4
        playerZ = portalBZ
        jumpOffset = 0
        vy = 0
        ridingId = nil
    }

    func healFull() {
        hp = maxPlayerHp()
    }

    // MARK: Particles

    func burst(at pos: SIMD3<Float>, color: SIMD3<Float>, count: Int, speed: Float, life: Float = 0.55, size: Float = 0.16) {
        for _ in 0..<count {
            let v = SIMD3<Float>(Float.random(in: -1...1), Float.random(in: -0.3...1.2), Float.random(in: -1...1))
            let dir = vecNormalized(v)
            let pLife = life * Float.random(in: 0.6...1.1)
            particles.append(Particle(
                pos: pos,
                vel: dir * speed * Float.random(in: 0.4...1.0),
                life: pLife, maxLife: pLife,
                size: size * Float.random(in: 0.7...1.3),
                color: color
            ))
        }
        if particles.count > 500 {
            particles.removeFirst(particles.count - 500)
        }
    }

    /// Bright expanding flash (one big short-lived particle, no gravity).
    func flash(at pos: SIMD3<Float>, color: SIMD3<Float>, size: Float = 0.55) {
        particles.append(Particle(
            pos: pos, vel: SIMD3<Float>(0, 0, 0),
            life: 0.16, maxLife: 0.16, size: size, color: color, grav: 0
        ))
        if particles.count > 650 {
            particles.removeFirst(particles.count - 650)
        }
    }

    /// Horizontal shockwave ring of particles flying outward.
    func ringBurst(at pos: SIMD3<Float>, radius: Float, color: SIMD3<Float>, count: Int = 18) {
        for k in 0..<count {
            let a = Float(k) / Float(max(1, count)) * Float.pi * 2
            let dir = SIMD3<Float>(sin(a), 0.12, cos(a))
            particles.append(Particle(
                pos: pos,
                vel: dir * radius * 2.2,
                life: 0.45, maxLife: 0.45,
                size: 0.15, color: color, grav: 0
            ))
        }
        if particles.count > 650 {
            particles.removeFirst(particles.count - 650)
        }
    }

    // MARK: Combat

    func damagePlayer(_ amount: Float) {
        if godMode { return }
        if shieldTimer > 0 {
            burst(at: playerPosition() + SIMD3<Float>(0, 1.2, 0), color: SIMD3<Float>(0.45, 0.85, 1.0), count: 6, speed: 3, life: 0.35, size: 0.14)
            return
        }
        hp -= amount
        hurtFlash = 0.3
        if hp <= 0 {
            hp = maxPlayerHp()
            if mode == .arena {
                playerX = 140
                playerZ = -66
                playerYaw = atan2(10, -4)
            } else {
                playerX = 5
                playerZ = 9
                playerYaw = -2.63
            }
            camYaw = playerYaw + Float.pi
            jumpOffset = 0
            vy = 0
            dashVelX = 0
            dashVelZ = 0
            ridingId = nil
            stats.money = max(0, stats.money - 50)
            burst(at: playerPosition() + SIMD3<Float>(0, 1, 0),
                  color: SIMD3<Float>(1, 0.4, 0.3), count: 12, speed: 4)
            saveAll()
        }
    }

    func damageEnemy(_ index: Int, damage: Float, knockX: Float, knockZ: Float, element: Int) {
        if enemies[index].deadTimer >= 0 { return }
        enemies[index].hp -= damage
        enemies[index].hitFlash = 0.15
        enemies[index].knockX += knockX
        enemies[index].knockZ += knockZ
        if element == 1 { enemies[index].slowTimer = 2 }
        let col: SIMD3<Float> = element >= 0 ? elementColor(element) : SIMD3<Float>(0.9, 0.3, 0.25)
        burst(at: enemyCenter(index), color: col, count: element >= 0 ? 10 : 6, speed: 4)
        if enemies[index].hp <= 0 {
            enemies[index].deadTimer = 0
            let boss = enemies[index].isBoss
            stats.kills += 1
            questKillCount += 1
            stats.money += boss ? 400 : 25
            if boss {
                stats.gems += 5
                if questStep == 2 { bossQuestDone = true }
            } else if Int.random(in: 0..<4) == 0 {
                stats.gems += 1
            }
            grantXP(boss ? 120 : 18)
            saveAll()
        }
    }

    func applyMelee() {
        let f = forwardDir(playerYaw)
        let dmg = (12 + Float(stats.level) * 2) * damageMultiplier
        for i in enemies.indices {
            if enemies[i].deadTimer >= 0 { continue }
            let dx = enemies[i].x - playerX
            let dz = enemies[i].z - playerZ
            let dist = sqrt(dx * dx + dz * dz)
            let reach = 2.9 * enemies[i].scale
            if dist > reach { continue }
            let dot = (dx * f.x + dz * f.z) / max(dist, 0.001)
            if dot < 0.3 && dist > 1.2 { continue }
            let kx = dx / max(dist, 0.001) * 7
            let kz = dz / max(dist, 0.001) * 7
            damageEnemy(i, damage: dmg, knockX: kx, knockZ: kz, element: -1)
        }
    }

    func tryDash() {
        if dashCooldown > 0 || ridingId != nil { return }
        dashCooldown = 1.6
        let f = forwardDir(playerYaw)
        dashVelX = f.x * 27
        dashVelZ = f.z * 27
        burst(at: playerPosition() + SIMD3<Float>(0, 0.8, 0),
              color: SIMD3<Float>(0.6, 0.9, 1.0), count: 8, speed: 3)
    }

    // MARK: Abilities (universal executor)

    func castFireball() {
        if castCooldown > 0 || ridingId != nil { return }
        castCooldown = 0.85
        spawnShot(element: 0, speed: 24, size: 1, damage: 26, pierce: 0, split: false, homingStrength: 0, yawOffset: 0)
        stats.mastery += 1
    }

    func castAnchorDefault() {
        if castCooldown > 0 || ridingId != nil { return }
        castCooldown = 0.9
        spawnAnchorProj(element: 2, speed: 30, size: 1, damage: 12)
        stats.mastery += 1
    }

    func castSpearDefault() {
        if castCooldown > 0 || ridingId != nil { return }
        castCooldown = 1.0
        ridingId = spawnSpearProj(element: 0, speed: 26, size: 1, damage: 30, count: 1)
        stats.mastery += 2
    }

    func castRainDefault() {
        if castCooldown > 0 || ridingId != nil { return }
        castCooldown = 1.0
        spawnRainDrops(element: 2, damage: 20, size: 1, drops: 10)
        stats.mastery += 2
    }

    func castWaveDefault() {
        if castCooldown > 0 || ridingId != nil { return }
        castCooldown = 1.0
        spawnWaveProj(element: 1, speed: 16, size: 1.2, damage: 24)
        stats.mastery += 1
    }

    func castBurstDefault() {
        if castCooldown > 0 || ridingId != nil { return }
        castCooldown = 1.2
        doBurst(element: 0, power: 30)
        stats.mastery += 2
    }

    func castFanDefault() {
        if castCooldown > 0 || ridingId != nil { return }
        castCooldown = 1.1
        for k in 0..<5 {
            let offset = (Float(k) - 2) * 0.17
            spawnShot(element: 2, speed: 26, size: 1, damage: 18, pierce: 0, split: false, homingStrength: 0, yawOffset: offset)
        }
        stats.mastery += 2
    }

    func castShieldDefault() {
        if castCooldown > 0 || ridingId != nil { return }
        castCooldown = 1.4
        shieldTimer = max(shieldTimer, 4)
        burst(at: playerPosition() + SIMD3<Float>(0, 1.2, 0), color: SIMD3<Float>(0.45, 0.85, 1.0), count: 12, speed: 4, life: 0.5, size: 0.18)
        stats.mastery += 2
    }

    func castNovaDefault() {
        if castCooldown > 0 || ridingId != nil { return }
        castCooldown = 1.2
        slowNova(radius: 9, duration: 2.5, element: 1)
        stats.mastery += 2
    }

    func castCustom(_ def: AbilityDef) {
        startProgram(def)
    }

    func castOrigin() -> SIMD3<Float> {
        playerPosition() + SIMD3<Float>(0, 1.5, 0) + forwardDir(playerYaw) * 0.9
    }

    func castVelocity(speed: Float, origin: SIMD3<Float>, upBias: Float) -> SIMD3<Float> {
        if aimMode, let aim = aimPoint {
            return vecNormalized(aim - origin) * speed
        }
        return SIMD3<Float>(sin(playerYaw) * speed, upBias, cos(playerYaw) * speed)
    }

    func spawnShot(element: Int, speed: Float, size: Float, damage: Float, pierce: Int, split: Bool, homingStrength: Float, yawOffset: Float) {
        let origin = castOrigin()
        var vel = castVelocity(speed: speed, origin: origin, upBias: 1.2)
        if yawOffset != 0 {
            vel = rotated(vel, yaw: yawOffset, pitch: 0, roll: 0)
        }
        burst(at: origin, color: elementColor(element), count: 3, speed: 1.6, life: 0.25, size: 0.12)
        projectiles.append(Projectile(
            id: nextProjectileId, kind: 0, element: element,
            pos: origin, vel: vel, life: 2.2, damage: damage, size: size,
            homing: homingStrength > 0.02, pierce: pierce, split: split, homingStrength: homingStrength
        ))
        nextProjectileId += 1
    }

    /// Sword swing in front of the player (custom-block "Удар мечом").
    func meleeStrike(damage: Float, range: Float, element: Int) {
        swingTimer = 0
        let f = forwardDir(playerYaw)
        burst(at: castOrigin(), color: elementColor(element), count: 8, speed: 3, life: 0.35, size: 0.14)
        let dmg = damage * damageMultiplier
        for ei in enemies.indices where enemies[ei].deadTimer < 0 {
            let dx = enemies[ei].x - playerX
            let dz = enemies[ei].z - playerZ
            let dist = sqrt(dx * dx + dz * dz)
            if dist > range * enemies[ei].scale { continue }
            let dot = (dx * f.x + dz * f.z) / max(dist, 0.001)
            if dot < 0.25 && dist > 1.2 { continue }
            let kx = dx / max(dist, 0.001) * 9
            let kz = dz / max(dist, 0.001) * 9
            damageEnemy(ei, damage: dmg, knockX: kx, knockZ: kz, element: element)
        }
    }

    func spawnThrowSword(element: Int, speed: Float, size: Float, damage: Float, pierce: Int, split: Bool, homingStrength: Float) {
        let origin = castOrigin()
        let vel = castVelocity(speed: speed, origin: origin, upBias: 1.2)
        projectiles.append(Projectile(
            id: nextProjectileId, kind: 5, element: element,
            pos: origin, vel: vel, life: 2.4, damage: damage, size: size,
            homing: homingStrength > 0.02, pierce: pierce, split: split, homingStrength: homingStrength
        ))
        nextProjectileId += 1
    }

    func spawnAnchorProj(element: Int, speed: Float, size: Float, damage: Float) {
        let originB = castOrigin()
        let vel = castVelocity(speed: speed, origin: originB, upBias: 0.6)
        projectiles.append(Projectile(
            id: nextProjectileId, kind: 1, element: element,
            pos: originB, vel: vel, life: 26 / speed, damage: damage, size: size, homing: false
        ))
        nextProjectileId += 1
    }

    func spawnSpearProj(element: Int, speed: Float, size: Float, damage: Float, count: Int) -> Int {
        let n = max(1, count)
        let originB = castOrigin() + SIMD3<Float>(0, 0.1, 0)
        let baseVel = castVelocity(speed: speed, origin: originB, upBias: 2.0)
        var middleId = -1
        for k in 0..<n {
            let off = (Float(k) - Float(n - 1) * 0.5) * 0.16
            let vel = rotated(baseVel, yaw: off, pitch: 0, roll: 0)
            let pid = nextProjectileId
            nextProjectileId += 1
            if k == n / 2 { middleId = pid }
            projectiles.append(Projectile(
                id: pid, kind: 2, element: element,
                pos: originB, vel: vel, life: 3.2, damage: damage, size: size, homing: false
            ))
        }
        return middleId
    }

    func spawnRainDrops(element: Int, damage: Float, size: Float, drops: Int) {
        let center: SIMD3<Float>
        if aimMode, let aim = aimPoint {
            center = aim
        } else {
            let f = forwardDir(playerYaw)
            let gx = playerX + f.x * 16
            let gz = playerZ + f.z * 16
            center = SIMD3<Float>(gx, MeshBuilder.heightAt(x: gx, z: gz), gz)
        }
        let n = max(1, drops)
        for k in 0..<n {
            let ang = Float(k) * 2.39996
            let rad = Float(k % 5) * 0.9
            let px = center.x + cos(ang) * rad
            let pz = center.z + sin(ang) * rad
            let origin = SIMD3<Float>(px, center.y + 16, pz)
            let vel = SIMD3<Float>((center.x - px) * 0.3, -26, (center.z - pz) * 0.3)
            projectiles.append(Projectile(
                id: nextProjectileId, kind: 0, element: element,
                pos: origin, vel: vel, life: 1.8, damage: damage, size: size, homing: false
            ))
            nextProjectileId += 1
        }
    }

    func spawnWaveProj(element: Int, speed: Float, size: Float, damage: Float) {
        let origin0 = castOrigin()
        let yaw: Float
        if aimMode, let aim = aimPoint {
            yaw = atan2(aim.x - playerX, aim.z - playerZ)
        } else {
            yaw = playerYaw
        }
        let gy = MeshBuilder.heightAt(x: playerX, z: playerZ)
        let origin = SIMD3<Float>(origin0.x, gy + 0.7, origin0.z)
        let vel = SIMD3<Float>(sin(yaw) * speed, 0, cos(yaw) * speed)
        projectiles.append(Projectile(
            id: nextProjectileId, kind: 4, element: element,
            pos: origin, vel: vel, life: 1.6, damage: damage, size: size, homing: false
        ))
        nextProjectileId += 1
    }

    func doBurst(element: Int, power: Float) {
        let f = forwardDir(playerYaw)
        dashVelX = f.x * 30
        dashVelZ = f.z * 30
        hp = min(maxPlayerHp(), hp + power * 0.6)
        burst(at: playerPosition() + SIMD3<Float>(0, 1, 0), color: elementColor(element), count: 26, speed: 6, life: 0.7, size: 0.2)
    }

    func activateAnchor(at point: SIMD3<Float>, color: SIMD3<Float>) {
        let dx = point.x - playerX
        let dz = point.z - playerZ
        let dist = sqrt(dx * dx + dz * dz)
        if dist > 0.5 {
            let pullSpeed = min(38, max(10, dist * 3.2))
            dashVelX = dx / dist * pullSpeed
            dashVelZ = dz / dist * pullSpeed
        }
        burst(at: point, color: color, count: 10, speed: 4)
    }

    func spawnSplit(from pos: SIMD3<Float>, baseVel: SIMD3<Float>, damage: Float, size: Float, element: Int) {
        let yaw = atan2(baseVel.x, baseVel.z)
        let speed = vecLength(baseVel)
        for sgn in [-1.0, 1.0] {
            let ny = yaw + Float(sgn) * 0.85
            let vel = SIMD3<Float>(sin(ny) * speed, 1.5, cos(ny) * speed)
            projectiles.append(Projectile(
                id: nextProjectileId, kind: 0, element: element,
                pos: pos, vel: vel, life: 1.4, damage: damage, size: size, homing: false
            ))
            nextProjectileId += 1
        }
    }

    func fireSpitter(_ e: Enemy) {
        let origin = SIMD3<Float>(e.x, MeshBuilder.heightAt(x: e.x, z: e.z) + 1.6 * e.scale, e.z)
        let target = playerPosition() + SIMD3<Float>(0, 1.2, 0)
        let vel = vecNormalized(target - origin) * 16
        projectiles.append(Projectile(
            id: nextProjectileId, kind: 3, element: 1,
            pos: origin, vel: vel, life: 3, damage: e.damage + 3, size: 0.9, homing: false
        ))
        nextProjectileId += 1
    }

    func explodeSpear(at pos: SIMD3<Float>, damage: Float, size: Float, element: Int) {
        let radius = 4.2 * size
        for i in enemies.indices {
            if enemies[i].deadTimer >= 0 { continue }
            let dx = enemies[i].x - pos.x
            let dz = enemies[i].z - pos.z
            let dist = sqrt(dx * dx + dz * dz)
            if dist < radius + enemies[i].scale {
                let kx = dx / max(dist, 0.001) * 9
                let kz = dz / max(dist, 0.001) * 9
                damageEnemy(i, damage: damage, knockX: kx, knockZ: kz, element: element)
            }
        }
        burst(at: pos, color: elementColor(element), count: 22, speed: 7, life: 0.7, size: 0.22)
        flash(at: pos, color: elementColor(element), size: 1.1)
        ringBurst(at: pos + SIMD3<Float>(0, 0.3, 0), radius: 4.2 * size, color: elementColor(element), count: 20)
    }

    func nearestEnemyPos(to pos: SIMD3<Float>, range: Float, centers: [SIMD3<Float>]? = nil) -> SIMD3<Float>? {
        var best: SIMD3<Float>? = nil
        var bestDistSq = range * range
        for i in enemies.indices {
            if enemies[i].deadTimer >= 0 { continue }
            let c: SIMD3<Float>
            if let centers = centers, centers.indices.contains(i) {
                c = centers[i]
            } else {
                c = enemyCenter(i)
            }
            let dx = c.x - pos.x
            let dy = c.y - pos.y
            let dz = c.z - pos.z
            let distSq = dx * dx + dy * dy + dz * dz
            if distSq < bestDistSq {
                bestDistSq = distSq
                best = c
            }
        }
        return best
    }

    // MARK: Ability programs (block interpreter)

    func startProgram(_ def: AbilityDef) {
        if castCooldown > 0 || ridingId != nil { return }
        castCooldown = 0.9
        var inst = ProgramInstance(blocks: def.blocks, element: def.element, size: def.size)
        inst.jumps = computeJumps(def.blocks)
        programs.append(inst)
        stats.mastery += 2
    }

    func computeJumps(_ blocks: [AbilityBlock]) -> [Int: Int] {
        var jumps: [Int: Int] = [:]
        var stack: [Int] = []
        for i in blocks.indices {
            let t = blocks[i].type
            if t == 7 || t == 9 {
                stack.append(i)
            } else if t == 8 || t == 10 {
                if let openPc = stack.popLast() {
                    jumps[openPc] = i
                    jumps[i] = openPc
                }
            }
        }
        return jumps
    }

    func explodeAt(_ center: SIMD3<Float>, radius: Float, damage: Float, element: Int) {
        for i in enemies.indices {
            if enemies[i].deadTimer >= 0 { continue }
            let dx = enemies[i].x - center.x
            let dz = enemies[i].z - center.z
            let dist = sqrt(dx * dx + dz * dz)
            if dist < radius + enemies[i].scale {
                let kx = dx / max(dist, 0.001) * 9
                let kz = dz / max(dist, 0.001) * 9
                damageEnemy(i, damage: damage, knockX: kx, knockZ: kz, element: element)
            }
        }
        burst(at: center + SIMD3<Float>(0, 1, 0), color: elementColor(element), count: 24, speed: 7, life: 0.7, size: 0.22)
        flash(at: center + SIMD3<Float>(0, 0.8, 0), color: elementColor(element), size: min(1.4, radius * 0.4))
        ringBurst(at: center + SIMD3<Float>(0, 0.4, 0), radius: radius, color: elementColor(element), count: 20)
    }

    func pullEnemies(radius: Float, distance: Float) {
        for i in enemies.indices {
            if enemies[i].deadTimer >= 0 { continue }
            let dx = playerX - enemies[i].x
            let dz = playerZ - enemies[i].z
            let dist = sqrt(dx * dx + dz * dz)
            if dist < radius && dist > 1.4 {
                let stepLen = min(distance, dist - 1.2)
                enemies[i].x += dx / dist * stepLen
                enemies[i].z += dz / dist * stepLen
            }
        }
    }

    func pushEnemies(radius: Float, power: Float) {
        for i in enemies.indices {
            if enemies[i].deadTimer >= 0 { continue }
            let dx = enemies[i].x - playerX
            let dz = enemies[i].z - playerZ
            let dist = sqrt(dx * dx + dz * dz)
            if dist < radius {
                enemies[i].knockX += dx / max(dist, 0.001) * power * 2
                enemies[i].knockZ += dz / max(dist, 0.001) * power * 2
            }
        }
    }

    func slowNova(radius: Float, duration: Float, element: Int) {
        for i in enemies.indices where enemies[i].deadTimer < 0 {
            let dx = enemies[i].x - playerX
            let dz = enemies[i].z - playerZ
            let dist = sqrt(dx * dx + dz * dz)
            if dist < radius + enemies[i].scale {
                enemies[i].slowTimer = max(enemies[i].slowTimer, duration)
                enemies[i].knockX += dx / max(dist, 0.001) * 3
                enemies[i].knockZ += dz / max(dist, 0.001) * 3
            }
        }
        burst(at: playerPosition() + SIMD3<Float>(0, 1.2, 0), color: elementColor(element), count: 20, speed: 5, life: 0.6, size: 0.2)
    }

    func updatePrograms(dt: Float) {
        var idx = programs.count - 1
        while idx >= 0 {
            var inst = programs[idx]
            inst.wait -= dt
            var steps = 0
            while inst.wait <= 0 && inst.pc < inst.blocks.count && steps < 300 {
                steps += 1
                let b = inst.blocks[inst.pc]
                let el = b.element >= 0 ? b.element : inst.element
                switch b.type {
                case 0:
                    let pierce = (b.flags >> 2) & 3
                    let split = (b.flags & 2) != 0
                    let strength: Float = (b.flags & 1) != 0 ? 1 : 0
                    spawnShot(element: el, speed: max(4, b.p1), size: inst.size, damage: b.p2, pierce: pierce, split: split, homingStrength: strength, yawOffset: 0)
                    inst.pc += 1
                case 1:
                    spawnAnchorProj(element: el, speed: max(8, b.p1), size: inst.size, damage: b.p2)
                    inst.pc += 1
                case 2:
                    ridingId = spawnSpearProj(element: el, speed: max(10, b.p1), size: inst.size, damage: b.p2, count: 1)
                    inst.pc += 1
                case 3:
                    spawnRainDrops(element: el, damage: b.p2, size: inst.size, drops: max(1, Int(b.p1)))
                    inst.pc += 1
                case 4:
                    spawnWaveProj(element: el, speed: max(6, b.p1), size: inst.size, damage: b.p2)
                    inst.pc += 1
                case 5:
                    doBurst(element: el, power: b.p1)
                    inst.pc += 1
                case 6:
                    inst.wait = max(0.05, b.p1)
                    inst.pc += 1
                case 7:
                    inst.loopStack.append((inst.pc + 1, max(1, Int(b.p1))))
                    inst.pc += 1
                case 8:
                    if var top = inst.loopStack.last {
                        top.1 -= 1
                        if top.1 > 0 {
                            inst.loopStack[inst.loopStack.count - 1] = top
                            inst.pc = top.0
                        } else {
                            inst.loopStack.removeLast()
                            inst.pc += 1
                        }
                    } else {
                        inst.pc += 1
                    }
                case 9:
                    let center = aimPoint ?? (playerPosition() + forwardDir(playerYaw) * 8)
                    var found = false
                    for e in enemies where e.deadTimer < 0 {
                        let dx = e.x - center.x
                        let dz = e.z - center.z
                        if sqrt(dx * dx + dz * dz) <= b.p1 {
                            found = true
                            break
                        }
                    }
                    if found {
                        inst.pc += 1
                    } else if let endifPc = inst.jumps[inst.pc] {
                        inst.pc = endifPc + 1
                    } else {
                        inst.pc += 1
                    }
                case 10:
                    inst.pc += 1
                case 11:
                    let center = aimPoint ?? (playerPosition() + forwardDir(playerYaw) * 10)
                    explodeAt(center, radius: max(1, b.p1), damage: b.p2, element: el)
                    inst.pc += 1
                case 12:
                    pullEnemies(radius: b.p1, distance: b.p2)
                    inst.pc += 1
                case 13:
                    pushEnemies(radius: b.p1, power: b.p2)
                    inst.pc += 1
                case 14:
                    hp = min(maxPlayerHp(), hp + b.p1)
                    burst(at: playerPosition() + SIMD3<Float>(0, 1.2, 0), color: SIMD3<Float>(0.5, 1, 0.6), count: 10, speed: 3)
                    inst.pc += 1
                case 15:
                    let f = forwardDir(playerYaw)
                    dashVelX = f.x * b.p1 * 2
                    dashVelZ = f.z * b.p1 * 2
                    burst(at: playerPosition() + SIMD3<Float>(0, 0.8, 0), color: elementColor(el), count: 8, speed: 3)
                    inst.pc += 1
                case 16:
                    let center = aimPoint ?? (playerPosition() + forwardDir(playerYaw) * 6)
                    zones.append(Zone(
                        pos: SIMD3<Float>(center.x, MeshBuilder.heightAt(x: center.x, z: center.z), center.z),
                        radius: max(1, b.p1), life: 4, dps: b.p2, element: el
                    ))
                    inst.pc += 1
                case 17:
                    if let aim = aimPoint {
                        playerX = aim.x
                        playerZ = aim.z
                        jumpOffset = 0
                        vy = 0
                        burst(at: playerPosition() + SIMD3<Float>(0, 1, 0), color: elementColor(el), count: 16, speed: 4)
                    }
                    inst.pc += 1
                case 18:
                    vy = max(7, b.p1)
                    if jumpOffset <= 0 { jumpOffset = 0.05 }
                    inst.pc += 1
                case 19:
                    let fanCount = max(1, min(11, Int(b.p1.rounded())))
                    for k in 0..<fanCount {
                        let offset = (Float(k) - Float(fanCount - 1) * 0.5) * 0.17
                        spawnShot(element: el, speed: 26, size: inst.size, damage: b.p2, pierce: 0, split: false, homingStrength: 0, yawOffset: offset)
                    }
                    inst.pc += 1
                case 20:
                    shieldTimer = max(shieldTimer, min(10, max(0.5, b.p1)))
                    burst(at: playerPosition() + SIMD3<Float>(0, 1.2, 0), color: SIMD3<Float>(0.45, 0.85, 1.0), count: 12, speed: 4, life: 0.5, size: 0.18)
                    inst.pc += 1
                case 21:
                    slowNova(radius: max(1, b.p1), duration: max(0.3, min(6, b.p2)), element: el)
                    inst.pc += 1
                case 22:
                    meleeStrike(damage: max(1, b.p1), range: max(1.2, b.p2), element: el)
                    inst.pc += 1
                case 23:
                    let swordPierce = (b.flags >> 2) & 3
                    let swordSplit = (b.flags & 2) != 0
                    let swordHoming: Float = (b.flags & 1) != 0 ? 1 : 0
                    spawnThrowSword(element: el, speed: max(8, b.p1), size: inst.size, damage: b.p2, pierce: swordPierce, split: swordSplit, homingStrength: swordHoming)
                    inst.pc += 1
                case 24:
                    let center = aimPoint ?? (playerPosition() + forwardDir(playerYaw) * 8)
                    flash(at: center, color: elementColor(el), size: max(0.3, b.p1))
                    ringBurst(at: center, radius: max(0.6, b.p1 * 1.6), color: elementColor(el), count: 18)
                    inst.pc += 1
                case 25:
                    let selfCenter = playerPosition() + SIMD3<Float>(0, 1.2, 0)
                    flash(at: selfCenter, color: elementColor(el), size: max(0.3, b.p1))
                    ringBurst(at: selfCenter, radius: max(0.6, b.p1 * 1.6), color: elementColor(el), count: 18)
                    inst.pc += 1
                default:
                    inst.pc += 1
                }
            }
            if inst.pc >= inst.blocks.count {
                programs.remove(at: idx)
            } else {
                programs[idx] = inst
            }
            idx -= 1
        }
    }

    func updateZones(dt: Float) {
        var i = zones.count - 1
        while i >= 0 {
            zones[i].life -= dt
            zones[i].tick += dt
            if zones[i].tick >= 0.25 {
                let tickDamage = zones[i].dps * zones[i].tick
                let zr = zones[i].radius
                let zpos = zones[i].pos
                let zel = zones[i].element
                zones[i].tick = 0
                for ei in enemies.indices where enemies[ei].deadTimer < 0 {
                    let dx = enemies[ei].x - zpos.x
                    let dz = enemies[ei].z - zpos.z
                    if sqrt(dx * dx + dz * dz) < zr + enemies[ei].scale {
                        damageEnemy(ei, damage: tickDamage, knockX: 0, knockZ: 0, element: zel)
                    }
                }
            }
            if zones[i].life <= 0 {
                zones.remove(at: i)
            }
            i -= 1
        }
    }

    func buildZones(into vertices: inout [Vertex]) {
        for zone in zones {
            let col = elementColor(zone.element)
            let dim = SIMD3<Float>(col.x * 0.55, col.y * 0.55, col.z * 0.55)
            addPartBox(center: SIMD3<Float>(zone.pos.x, zone.pos.y + 0.25, zone.pos.z),
                       size: SIMD3<Float>(zone.radius * 1.6, 0.3, zone.radius * 1.6),
                       color: dim, yaw: elapsed * 0.7, into: &vertices)
            for i in 0..<10 {
                let a = elapsed * 2 + Float(i) * 0.628
                let px = zone.pos.x + cos(a) * zone.radius
                let pz = zone.pos.z + sin(a) * zone.radius
                addPartBox(center: SIMD3<Float>(px, zone.pos.y + 0.7, pz),
                           size: SIMD3<Float>(0.3, 0.6, 0.3), color: col, yaw: a, into: &vertices)
            }
        }
    }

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
        case .build:
            playerX = 5; playerZ = 9; playerYaw = -2.63
            camYaw = playerYaw + Float.pi; camPitch = 0.42
            enemies = []
            rebuildBlockIndex()
        case .horror:
            playerX = 5; playerZ = 9; playerYaw = -2.63
            camYaw = playerYaw + Float.pi; camPitch = 0.42
            spawnGhosts()
            makeHorrorOrbs()
        case .arena:
            playerX = 140; playerZ = -66
            playerYaw = atan2(10, -4)
            camYaw = playerYaw + Float.pi; camPitch = 0.4
            enemies = []
            arenaTimer = 0.6
        }
        hp = maxPlayerHp()
    }

    /// Кнопка способности в режимах flight/build (в остальных — обычный каст).
    func primaryAction() {
        switch mode {
        case .flight:
            if jetMounted {
                fireJetGuns()
            } else {
                mountJet()
            }
        case .build:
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
        ["🌿 Трава", "🟫 Дерево", "🪨 Камень", "🧊 Стекло", "👑 Золото"][min(max(buildBlockType, 0), 4)]
    }

    func buildBlockColor(_ t: Int) -> SIMD3<Float> {
        switch t {
        case 1: return SIMD3<Float>(0.62, 0.45, 0.28)
        case 2: return SIMD3<Float>(0.52, 0.52, 0.55)
        case 3: return SIMD3<Float>(0.65, 0.85, 0.95)
        case 4: return SIMD3<Float>(0.98, 0.78, 0.25)
        default: return SIMD3<Float>(0.38, 0.62, 0.30)
        }
    }

    func cycleBuildBlock() {
        buildBlockType = (buildBlockType + 1) % 5
    }

    func groundHeightAt(_ x: Float, _ z: Float) -> Float {
        let terr = MeshBuilder.heightAt(x: x, z: z)
        let gx = Int(floor(x))
        let gz = Int(floor(z))
        guard let top = blockTopLevel[cellKey(gx, gz)] else { return terr }
        let topY = MeshBuilder.heightAt(x: Float(gx) + 0.5, z: Float(gz) + 0.5) + Float(top + 1)
        if topY <= terr + jumpOffset + 1.05 {
            return max(terr, topY)
        }
        return terr
    }

    func isBlockedByBlock(_ x: Float, _ z: Float) -> Bool {
        let gx = Int(floor(x))
        let gz = Int(floor(z))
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
        let gx = Int(floor(target.x))
        let gz = Int(floor(target.z))
        let level = (blockTopLevel[cellKey(gx, gz)] ?? -1) + 1
        guard level < 16, placedBlocks.count < 800 else { return }
        placedBlocks.append(PlacedBlock(gx: gx, gz: gz, level: level, type: buildBlockType))
        rebuildBlockIndex()
        saveBuildBlocks()
        castCooldown = 0.18
        burst(at: blockCenter(gx, gz, level), color: buildBlockColor(buildBlockType), count: 8, speed: 3, life: 0.4, size: 0.13)
    }

    func removeBlock() {
        let target = buildTargetPoint()
        let gx = Int(floor(target.x))
        let gz = Int(floor(target.z))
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

    func spawnGhosts() {
        enemies = []
        let spots: [(Float, Float)] = [(-14, 2), (12, -4), (-8, -14), (16, 10), (0, 18), (-22, -10)]
        let kinds = [1, 0, 3, 0, 1, 3]
        for i in spots.indices {
            spawnEnemy(atX: spots[i].0, z: spots[i].1, tier: 1.2, boss: false, kind: kinds[i],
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
            }
            if ringRespawnTimer > 0 {
                ringRespawnTimer -= dt
                if ringRespawnTimer <= 0 {
                    for i in rings.indices { rings[i].collected = false }
                    collectedRings = 0
                }
            }
        case .horror:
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
                    if collectedSouls >= 6 {
                        stats.money += 1000
                        grantXPInternal(60)
                        saveAll()
                        collectedSouls = 0
                        makeHorrorOrbs()
                        break
                    }
                }
                idx -= 1
            }
        case .arena:
            let anyAlive = enemies.contains { $0.deadTimer < 0 }
            if !anyAlive {
                arenaTimer -= dt
                if arenaTimer <= 0 {
                    spawnArenaWave()
                    arenaTimer = 2
                }
            }
        default:
            break
        }
    }

    // MARK: Mode visuals

    func jetPart(origin: SIMD3<Float>, yaw: Float, pitch: Float, local: SIMD3<Float>,
                 size: SIMD3<Float>, color: SIMD3<Float>, into vertices: inout [Vertex]) {
        let world = origin + rotated(local, yaw: yaw, pitch: pitch, roll: 0)
        addPartBox(center: world, size: size, color: color, yaw: yaw, pitch: pitch, into: &vertices)
    }

    func buildJet(_ j: FighterJet, into vertices: inout [Vertex]) {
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
        for b in placedBlocks {
            addPartBox(center: blockCenter(b.gx, b.gz, b.level),
                       size: SIMD3<Float>(1, 1, 1), color: buildBlockColor(b.type), into: &vertices)
        }
    }

    func buildFlightRings(into vertices: inout [Vertex]) {
        let gold = SIMD3<Float>(1.0, 0.8, 0.25)
        for ring in rings where !ring.collected {
            let right = SIMD3<Float>(cos(ring.yaw), 0, -sin(ring.yaw))
            for k in 0..<10 {
                let a = elapsed * 0.8 + Float(k) / 10 * Float.pi * 2
                let p = ring.pos + right * (cos(a) * 3.0) + SIMD3<Float>(0, sin(a) * 3.0, 0)
                addPartBox(center: p, size: SIMD3<Float>(0.55, 0.55, 0.55), color: gold, yaw: a, into: &vertices)
            }
        }
    }

    func buildHorrorOrbs(into vertices: inout [Vertex]) {
        for (i, orb) in horrorOrbs.enumerated() {
            let bob = orb + SIMD3<Float>(0, sin(elapsed * 2 + Float(i)) * 0.2, 0)
            addPartBox(center: bob, size: SIMD3<Float>(0.9, 0.9, 0.9), color: SIMD3<Float>(0.10, 0.35, 0.40), yaw: elapsed * 3 + Float(i), into: &vertices)
            addPartBox(center: bob, size: SIMD3<Float>(0.45, 0.45, 0.45), color: SIMD3<Float>(0.45, 0.95, 1.0), yaw: -elapsed * 4, into: &vertices)
        }
    }

    // MARK: Aim mode

    func toggleAimMode() {
        aimMode = !aimMode
        if !aimMode { aimPoint = nil }
    }

    func computeAimPoint(dt: Float) {
        // Free point under the screen centre: looking down it rests on the
        // terrain, looking level/up it floats in the air at useful range.
        // No target seeking: the player faces the point, shots fly there.
        let eye = cameraEye()
        let dir = vecNormalized(cameraTarget() - eye)
        let maxDist: Float = dir.y > -0.03 ? 36 : 60
        var point = eye + dir * maxDist
        let step: Float = dir.y < -0.2 ? 1.5 : 1.0
        var d: Float = 1
        while d < maxDist {
            let p = eye + dir * d
            let groundY = MeshBuilder.heightAt(x: p.x, z: p.z)
            if p.y <= groundY + 0.3 {
                point = SIMD3<Float>(p.x, groundY + 0.3, p.z)
                break
            }
            d += step
        }
        aimPoint = point
        if aimMode {
            let desiredYaw = atan2(point.x - playerX, point.z - playerZ)
            playerYaw = turnToward(playerYaw, desiredYaw, dt * 10)
        }
    }
    // MARK: Update

    func update(dt: Float, input: InputState) {
        if isPaused { return }
        elapsed += dt

        // Camera input
        camYaw -= input.cameraDX * 0.006
        camPitch += input.cameraDY * 0.005
        camPitch = min(max(camPitch, -1.05), 1.25)
        input.cameraDX = 0
        input.cameraDY = 0
        let aimTarget: Float = aimMode ? 1 : 0
        aimBlend += (aimTarget - aimBlend) * (1 - exp(-8 * dt))
        aimBlend = min(max(aimBlend, 0), 1)

        // Timers
        attackCooldown = max(0, attackCooldown - dt)
        castCooldown = max(0, castCooldown - dt)
        dashCooldown = max(0, dashCooldown - dt)
        hurtFlash = max(0, hurtFlash - dt)
        shieldTimer = max(0, shieldTimer - dt)
        portalCooldown = max(0, portalCooldown - dt)
        if swingTimer >= 0 {
            swingTimer += dt
            if swingTimer > 0.28 { swingTimer = -1 }
        }

        let riding = ridingId != nil

        // Movement (skipped while riding a spear or flying the jet)
        if !riding && !jetMounted {
            let fwdX = -sin(camYaw)
            let fwdZ = -cos(camYaw)
            let rightX = cos(camYaw)
            let rightZ = -sin(camYaw)
            var mx = fwdX * (-input.stickY) + rightX * input.stickX
            var mz = fwdZ * (-input.stickY) + rightZ * input.stickX
            var mag = sqrt(mx * mx + mz * mz)
            if mag > 1 {
                mx /= mag
                mz /= mag
                mag = 1
            }
            var speed = 7.4 * mag * speedMultiplier
            if MeshBuilder.heightAt(x: playerX, z: playerZ) < -0.3 { speed *= 0.55 }
            let oldX = playerX
            let oldZ = playerZ
            playerX += (mx * speed + dashVelX) * dt
            playerZ += (mz * speed + dashVelZ) * dt
            if mode == .build && isBlockedByBlock(playerX, playerZ) {
                playerX = oldX
                playerZ = oldZ
            }
            moveBlend += (min(mag, 1) - moveBlend) * (1 - exp(-10 * dt))
            if mag > 0.12 {
                playerYaw = turnToward(playerYaw, atan2(mx, mz), dt * 12)
            }
            walkPhase += dt * speed * 1.7
        } else {
            moveBlend += (0 - moveBlend) * (1 - exp(-10 * dt))
        }
        updateJet(dt: dt, input: input)
        let dashDecay = exp(-4.5 * dt)
        dashVelX *= dashDecay
        dashVelZ *= dashDecay

        // Jump / gravity
        if input.jumpQueued {
            input.jumpQueued = false
            if !riding && !jetMounted && jumpOffset <= 0.001 && vy == 0 {
                vy = 8.4
            }
        }
        if !jetMounted && (vy != 0 || jumpOffset > 0) {
            vy -= 22 * dt
            jumpOffset += vy * dt
            if jumpOffset <= 0 {
                jumpOffset = 0
                vy = 0
            }
        }

        // Melee attack (in build mode the attack button removes a block,
        // in the jet it fires a homing rocket)
        if input.attackQueued {
            input.attackQueued = false
            if mode == .build {
                if attackCooldown <= 0 {
                    attackCooldown = 0.25
                    removeBlock()
                }
            } else if jetMounted {
                if castCooldown <= 0 {
                    castCooldown = 0.5
                    spawnJetRocket()
                }
            } else if attackCooldown <= 0 && !riding {
                swingTimer = 0
                attackCooldown = 0.45
                applyMelee()
            }
        }

        updateEnemies(dt: dt)
        updatePrograms(dt: dt)
        updateZones(dt: dt)
        updateProjectiles(dt: dt, input: input)
        updateParticles(dt: dt)
        updatePortals()
        updateMode(dt: dt)
        computeAimPoint(dt: dt)
    }

    func updateEnemies(dt: Float) {
        for i in enemies.indices {
            if enemies[i].deadTimer >= 0 {
                enemies[i].deathAnim = min(1, enemies[i].deathAnim + dt * 3)
                enemies[i].deadTimer += dt
                if enemies[i].deadTimer > 6 {
                    enemies[i].deadTimer = -1
                    enemies[i].deathAnim = 0
                    enemies[i].hp = enemies[i].maxHp
                    enemies[i].x = enemies[i].spawnX
                    enemies[i].z = enemies[i].spawnZ
                    enemies[i].hitFlash = 0
                    enemies[i].knockX = 0
                    enemies[i].knockZ = 0
                    enemies[i].slowTimer = 0
                    enemies[i].swing = -1
                }
                continue
            }
            var e = enemies[i]
            e.hitFlash = max(0, e.hitFlash - dt)
            e.slowTimer = max(0, e.slowTimer - dt)
            e.attackCooldown = max(0, e.attackCooldown - dt)
            if e.swing >= 0 {
                e.swing += dt
                if e.swing > 0.3 { e.swing = -1 }
            }
            e.x += e.knockX * dt
            e.z += e.knockZ * dt
            let kd = exp(-7 * dt)
            e.knockX *= kd
            e.knockZ *= kd

            let dx = playerX - e.x
            let dz = playerZ - e.z
            let dist = sqrt(dx * dx + dz * dz)
            let slowMul: Float = e.slowTimer > 0 ? 0.45 : 1

            if dist <= 2.0 * e.scale {
                e.facing = turnToward(e.facing, atan2(dx, dz), dt * 8)
                if e.attackCooldown <= 0 {
                    e.attackCooldown = 1.0
                    e.swing = 0
                    damagePlayer(e.damage)
                }
            } else if e.kind == 3 && dist < 20 {
                e.facing = turnToward(e.facing, atan2(dx, dz), dt * 8)
                e.shootTimer -= dt
                if e.shootTimer <= 0 {
                    e.shootTimer = 2.2
                    fireSpitter(e)
                }
                if dist > 12 {
                    let sp = e.speed * slowMul
                    e.x += dx / max(dist, 0.001) * sp * dt
                    e.z += dz / max(dist, 0.001) * sp * dt
                    e.walkPhase += dt * sp * 2.2
                } else if dist < 6.5 {
                    let sp = e.speed * slowMul * 0.7
                    e.x -= dx / max(dist, 0.001) * sp * dt
                    e.z -= dz / max(dist, 0.001) * sp * dt
                    e.walkPhase += dt * sp * 2.2
                }
            } else if dist < 17 {
                let sp = e.speed * slowMul
                e.x += dx / max(dist, 0.001) * sp * dt
                e.z += dz / max(dist, 0.001) * sp * dt
                e.facing = turnToward(e.facing, atan2(dx, dz), dt * 8)
                e.walkPhase += dt * sp * 2.2
            } else {
                e.wanderTimer -= dt
                let wdx = e.wanderX - e.x
                let wdz = e.wanderZ - e.z
                let wdist = sqrt(wdx * wdx + wdz * wdz)
                if e.wanderTimer <= 0 || wdist < 0.8 {
                    e.wanderX = e.spawnX + Float.random(in: -6...6)
                    e.wanderZ = e.spawnZ + Float.random(in: -6...6)
                    e.wanderTimer = Float.random(in: 2...5)
                } else {
                    let sp = 1.3 * slowMul
                    e.x += wdx / max(wdist, 0.001) * sp * dt
                    e.z += wdz / max(wdist, 0.001) * sp * dt
                    e.facing = turnToward(e.facing, atan2(wdx, wdz), dt * 6)
                    e.walkPhase += dt * sp * 2.2
                }
            }

            let d1Sq = e.x * e.x + e.z * e.z
            let d2dx = e.x - 150
            let d2dz = e.z + 70
            let d2Sq = d2dx * d2dx + d2dz * d2dz
            if d1Sq > 58 * 58 && d2Sq > 46 * 46 {
                e.x = e.spawnX
                e.z = e.spawnZ
            }
            enemies[i] = e
        }
        // Soft separation so enemies don't stack inside each other.
        for a in enemies.indices where enemies[a].deadTimer < 0 {
            for b in (a + 1)..<enemies.count where enemies[b].deadTimer < 0 {
                let dx = enemies[b].x - enemies[a].x
                let dz = enemies[b].z - enemies[a].z
                let minDist = 0.85 * (enemies[a].scale + enemies[b].scale)
                let distSq = dx * dx + dz * dz
                if distSq < minDist * minDist && distSq > 0.0001 {
                    let dist = sqrt(distSq)
                    let push = (minDist - dist) * 0.5
                    let nx = dx / dist
                    let nz = dz / dist
                    enemies[a].x -= nx * push
                    enemies[a].z -= nz * push
                    enemies[b].x += nx * push
                    enemies[b].z += nz * push
                }
            }
        }
    }

    func updateProjectiles(dt: Float, input: InputState) {
        var i = projectiles.count - 1
        let centers = enemies.indices.map { enemyCenter($0) }
        // Substepped integration (max ~0.01s per step): fast shots can't tunnel
        // through enemies or terrain slopes when the frame rate dips.
        let steps = max(1, Int((dt / 0.01).rounded(.up)))
        let subDt = dt / Float(steps)
        while i >= 0 {
            var p = projectiles[i]
            p.life -= dt

            // Riding a spear: smooth vector steering, frame-rate independent.
            // Horizontal velocity eases toward the camera-relative heading
            // (stickX tilts it, stickY throttles speed). Vertically the spear
            // climbs/dives with stickY plus a soft terrain-follow spring with a
            // ceiling, so it glides over slopes instead of snapping.
            if p.kind == 2 && ridingId == p.id {
                let groundY0 = MeshBuilder.heightAt(x: p.pos.x, z: p.pos.z)
                let desiredYaw = camYaw + Float.pi + input.stickX * 0.9
                let desiredDir = SIMD3<Float>(sin(desiredYaw), 0, cos(desiredYaw))
                let curHoriz = SIMD3<Float>(p.vel.x, 0, p.vel.z)
                let curSpeed = max(vecLength(curHoriz), 1)
                let targetSpeed = min(max(curSpeed + (-input.stickY) * 20 * dt, 15), 44)
                let steerK = 1 - exp(-3.2 * dt)
                var horiz = curHoriz + (desiredDir * targetSpeed - curHoriz) * steerK
                let horizLen = vecLength(horiz)
                if horizLen > 0.001 {
                    horiz = horiz / horizLen * targetSpeed
                }
                var velY = -input.stickY * 9
                let floorY = groundY0 + 1.2
                if p.pos.y < floorY + 1.8 {
                    velY += (floorY + 1.8 - p.pos.y) * 4
                }
                let ceilY = groundY0 + 22
                if p.pos.y > ceilY {
                    velY -= (p.pos.y - ceilY) * 2.5
                }
                velY = min(max(velY, -13), 15)
                let velYK = 1 - exp(-4.5 * dt)
                p.vel = SIMD3<Float>(horiz.x, p.vel.y + (velY - p.vel.y) * velYK, horiz.z)
                vy = 0
                playerYaw = atan2(p.vel.x, p.vel.z)
                burst(at: p.pos, color: elementColor(p.element), count: 1, speed: 0.6, life: 0.3, size: 0.14 * p.size)
            } else if p.kind == 4 {
                p.vel.y = 0
                burst(at: p.pos, color: elementColor(p.element), count: 1, speed: 0.8, life: 0.3, size: 0.16 * p.size)
            } else if p.homing {
                if let targetPos = nearestEnemyPos(to: p.pos, range: 30, centers: centers) {
                    let speed = vecLength(p.vel)
                    let desired = vecNormalized(targetPos - p.pos) * speed
                    let k = 1 - exp(-9 * p.homingStrength * dt)
                    p.vel = vecNormalized(p.vel * (1 - k) + desired * k) * speed
                }
                burst(at: p.pos, color: elementColor(p.element), count: 1, speed: 0.5, life: 0.28, size: 0.13 * p.size)
            } else if p.kind == 0 || p.kind == 1 || p.kind == 5 || p.kind == 6 {
                burst(at: p.pos, color: elementColor(p.element), count: 1, speed: 0.5, life: 0.25, size: 0.12 * p.size)
            }

            var consumed = false
            var anchorEnemyIndex = -1
            if p.life <= 0 { consumed = true }

            var stepIndex = 0
            while !consumed && stepIndex < steps {
                stepIndex += 1
                p.pos = p.pos + p.vel * subDt
                if p.kind == 4 {
                    p.pos.y = MeshBuilder.heightAt(x: p.pos.x, z: p.pos.z) + 0.65 * p.size
                } else {
                    let groundY = MeshBuilder.heightAt(x: p.pos.x, z: p.pos.z)
                    if p.pos.y < groundY + 0.25 {
                        p.pos.y = groundY + 0.25
                        consumed = true
                        break
                    }
                }
                if p.kind == 3 {
                    let pc = playerPosition() + SIMD3<Float>(0, 1, 0)
                    let dx = p.pos.x - pc.x
                    let dy = p.pos.y - pc.y
                    let dz = p.pos.z - pc.z
                    if dx * dx + dy * dy + dz * dz < 1.32 {
                        damagePlayer(p.damage)
                        burst(at: p.pos, color: SIMD3<Float>(0.4, 0.9, 0.35), count: 8, speed: 3)
                        consumed = true
                        break
                    }
                } else {
                    for ei in enemies.indices where enemies[ei].deadTimer < 0 {
                        if p.hitIds.contains(ei) { continue }
                        let c = centers[ei]
                        let dx = p.pos.x - c.x
                        let dy = p.pos.y - c.y
                        let dz = p.pos.z - c.z
                        let hitR = 1.25 * enemies[ei].scale * p.size + 0.4
                        if dx * dx + dy * dy + dz * dz < hitR * hitR {
                            if p.kind == 2 {
                                consumed = true
                            } else if p.kind == 1 {
                                anchorEnemyIndex = ei
                                consumed = true
                            } else {
                                damageEnemy(ei, damage: p.damage, knockX: p.vel.x * 0.25, knockZ: p.vel.z * 0.25, element: p.element)
                                p.hitIds.append(ei)
                                if p.split && !p.didSplit {
                                    p.didSplit = true
                                    spawnSplit(from: c, baseVel: p.vel, damage: p.damage * 0.6, size: p.size * 0.7, element: p.element)
                                }
                                if p.pierce > 0 {
                                    p.pierce -= 1
                                } else {
                                    consumed = true
                                }
                            }
                            break
                        }
                    }
                }
            }

            if consumed {
                if p.kind == 2 {
                    if ridingId == p.id {
                        playerX = p.pos.x
                        playerZ = p.pos.z
                        jumpOffset = max(0.2, p.pos.y - MeshBuilder.heightAt(x: p.pos.x, z: p.pos.z))
                        ridingId = nil
                        vy = 6.5
                    }
                    explodeSpear(at: p.pos, damage: p.damage, size: p.size, element: p.element)
                } else if p.kind == 1 {
                    if anchorEnemyIndex >= 0 {
                        let dirToPlayer = vecNormalized(SIMD3<Float>(playerX - p.pos.x, 0, playerZ - p.pos.z))
                        damageEnemy(anchorEnemyIndex, damage: p.damage,
                                    knockX: -dirToPlayer.x * 8, knockZ: -dirToPlayer.z * 8, element: p.element)
                    }
                    activateAnchor(at: p.pos, color: elementColor(p.element))
                } else if p.kind == 3 {
                    burst(at: p.pos, color: SIMD3<Float>(0.4, 0.9, 0.35), count: 8, speed: 3.5)
                } else {
                    burst(at: p.pos, color: elementColor(p.element), count: 8, speed: 3.5)
                }
                projectiles.remove(at: i)
            } else {
                if p.kind == 2 && ridingId == p.id {
                    playerX = p.pos.x
                    playerZ = p.pos.z
                    jumpOffset = max(0.2, p.pos.y - MeshBuilder.heightAt(x: p.pos.x, z: p.pos.z))
                    vy = 0
                }
                projectiles[i] = p
            }
            i -= 1
        }
    }

    func updateParticles(dt: Float) {
        for i in particles.indices {
            particles[i].life -= dt
            particles[i].pos = particles[i].pos + particles[i].vel * dt
            particles[i].vel.y -= 5 * particles[i].grav * dt
        }
        particles.removeAll { $0.life <= 0 }
    }

    func updatePortals() {
        if portalCooldown > 0 || ridingId != nil || jetMounted { return }
        let dA = sqrt((playerX - portalAX) * (playerX - portalAX) + (playerZ - portalAZ) * (playerZ - portalAZ))
        let dB = sqrt((playerX - portalBX) * (playerX - portalBX) + (playerZ - portalBZ) * (playerZ - portalBZ))
        if dA < 2.4 {
            playerX = portalBX - 4
            playerZ = portalBZ
            jumpOffset = 0
            vy = 0
            portalCooldown = 1.2
            burst(at: playerPosition() + SIMD3<Float>(0, 1.2, 0),
                  color: SIMD3<Float>(0.6, 0.9, 1.0), count: 16, speed: 4)
            ringBurst(at: playerPosition() + SIMD3<Float>(0, 0.4, 0), radius: 2.5, color: SIMD3<Float>(0.6, 0.9, 1.0), count: 16)
        } else if dB < 2.4 {
            playerX = portalAX - 4
            playerZ = portalAZ
            jumpOffset = 0
            vy = 0
            portalCooldown = 1.2
            burst(at: playerPosition() + SIMD3<Float>(0, 1.2, 0),
                  color: SIMD3<Float>(0.6, 0.9, 1.0), count: 16, speed: 4)
            ringBurst(at: playerPosition() + SIMD3<Float>(0, 0.4, 0), radius: 2.5, color: SIMD3<Float>(0.6, 0.9, 1.0), count: 16)
        }
    }

    // MARK: Dynamic mesh building (parts)

    func buildDynamicVertices(into vertices: inout [Vertex]) {
        buildPlayer(into: &vertices)
        if shieldTimer > 0 {
            let origin = playerPosition()
            for k in 0..<4 {
                let a = elapsed * 3 + Float(k) * Float.pi * 0.5
                let px = origin.x + sin(a) * 1.45
                let pz = origin.z + cos(a) * 1.45
                addPartBox(center: SIMD3<Float>(px, origin.y + 1.15, pz),
                           size: SIMD3<Float>(0.18, 2.3, 0.18),
                           color: SIMD3<Float>(0.45, 0.85, 1.0), yaw: a, into: &vertices)
            }
        }
        if aimMode, let aim = aimPoint {
            let pulse = 1 + sin(elapsed * 6) * 0.15
            addPartBox(center: aim + SIMD3<Float>(0, 0.18, 0),
                       size: SIMD3<Float>(0.5 * pulse, 0.5 * pulse, 0.5 * pulse),
                       color: SIMD3<Float>(0.55, 0.45, 0.12),
                       yaw: -elapsed * 3, pitch: elapsed * 2, into: &vertices)
            addPartBox(center: aim + SIMD3<Float>(0, 0.18, 0),
                       size: SIMD3<Float>(0.24 * pulse, 0.24 * pulse, 0.24 * pulse),
                       color: SIMD3<Float>(1.0, 0.92, 0.45),
                       yaw: elapsed * 5, pitch: -elapsed * 4, into: &vertices)
        }
        if let jet = jet {
            buildJet(jet, into: &vertices)
        }
        buildPlacedBlocks(into: &vertices)
        buildFlightRings(into: &vertices)
        buildHorrorOrbs(into: &vertices)
        for e in enemies {
            buildEnemy(e, into: &vertices)
        }
        for p in projectiles {
            buildProjectile(p, into: &vertices)
        }
        for p in particles {
            let s = max(0.03, p.size * (p.life / max(p.maxLife, 0.001)))
            addPartBox(center: p.pos, size: SIMD3<Float>(s, s, s), color: p.color, yaw: p.life * 7, into: &vertices)
            if p.size > 0.3 {
                // Bright core inside big flashes.
                let hs = s * 0.55
                let bright = SIMD3<Float>(min(1, p.color.x + 0.35), min(1, p.color.y + 0.35), min(1, p.color.z + 0.35))
                addPartBox(center: p.pos, size: SIMD3<Float>(hs, hs, hs), color: bright, yaw: -p.life * 9, into: &vertices)
            }
        }
        buildZones(into: &vertices)
        buildPortals(into: &vertices)
    }

    func playerLimb(origin: SIMD3<Float>, yaw: Float, hip: SIMD3<Float>, drop: Float,
                    size: SIMD3<Float>, color: SIMD3<Float>, pitch: Float, into vertices: inout [Vertex]) {
        let local = hip + rotated(SIMD3<Float>(0, -drop, 0), yaw: 0, pitch: pitch, roll: 0)
        let world = origin + rotated(local, yaw: yaw, pitch: 0, roll: 0)
        addPartBox(center: world, size: size, color: color, yaw: yaw, pitch: pitch, into: &vertices)
    }

    func playerBodyPart(origin: SIMD3<Float>, yaw: Float, local: SIMD3<Float>,
                        size: SIMD3<Float>, color: SIMD3<Float>, into vertices: inout [Vertex]) {
        let world = origin + rotated(local, yaw: yaw, pitch: 0, roll: 0)
        addPartBox(center: world, size: size, color: color, yaw: yaw, into: &vertices)
    }

    func buildPlayer(into vertices: inout [Vertex]) {
        if jetMounted { return }
        let origin = playerPosition()
        let yaw = playerYaw
        let legSwing = sin(walkPhase) * 0.55 * moveBlend
        let bob = sin(elapsed * 2.2) * 0.02 * (1 - moveBlend)
        let pants = SIMD3<Float>(0.20, 0.24, 0.42)
        let skin = SIMD3<Float>(0.96, 0.76, 0.58)
        var shirt = SIMD3<Float>(0.80, 0.24, 0.18)
        if hurtFlash > 0 {
            let t = min(1, hurtFlash * 3)
            shirt = SIMD3<Float>(shirt.x + (1 - shirt.x) * t, shirt.y * (1 - t), shirt.z * (1 - t))
        }
        playerLimb(origin: origin, yaw: yaw, hip: SIMD3<Float>(-0.18, 0.62, 0), drop: 0.30,
                   size: SIMD3<Float>(0.30, 0.60, 0.34), color: pants, pitch: legSwing, into: &vertices)
        playerLimb(origin: origin, yaw: yaw, hip: SIMD3<Float>(0.18, 0.62, 0), drop: 0.30,
                   size: SIMD3<Float>(0.30, 0.60, 0.34), color: pants, pitch: -legSwing, into: &vertices)
        playerBodyPart(origin: origin, yaw: yaw, local: SIMD3<Float>(0, 1.04 + bob, 0),
                       size: SIMD3<Float>(0.74, 0.84, 0.40), color: shirt, into: &vertices)
        var rightPitch = legSwing
        if swingTimer >= 0 {
            let t = min(1, swingTimer / 0.28)
            let eased = t * t * (3 - 2 * t)
            rightPitch = 0.9 - 2.4 * eased
        }
        playerLimb(origin: origin, yaw: yaw, hip: SIMD3<Float>(-0.52, 1.38, 0), drop: 0.39,
                   size: SIMD3<Float>(0.26, 0.78, 0.32), color: shirt, pitch: -legSwing, into: &vertices)
        playerLimb(origin: origin, yaw: yaw, hip: SIMD3<Float>(0.52, 1.38, 0), drop: 0.39,
                   size: SIMD3<Float>(0.26, 0.78, 0.32), color: skin, pitch: rightPitch, into: &vertices)
        // Sword in right hand
        let handLocal = SIMD3<Float>(0.52, 1.38, 0) + rotated(SIMD3<Float>(0, -0.82, 0.03), yaw: 0, pitch: rightPitch, roll: 0)
        let handWorld = origin + rotated(handLocal, yaw: yaw, pitch: 0, roll: 0)
        addPartBox(center: handWorld, size: SIMD3<Float>(0.09, 1.05, 0.20),
                   color: SIMD3<Float>(0.80, 0.83, 0.88), yaw: yaw, pitch: rightPitch, into: &vertices)
        // Head, hair, eyes
        playerBodyPart(origin: origin, yaw: yaw, local: SIMD3<Float>(0, 1.72 + bob, 0),
                       size: SIMD3<Float>(0.52, 0.52, 0.52), color: skin, into: &vertices)
        playerBodyPart(origin: origin, yaw: yaw, local: SIMD3<Float>(0, 2.04 + bob, -0.02),
                       size: SIMD3<Float>(0.56, 0.18, 0.56), color: SIMD3<Float>(0.30, 0.20, 0.12), into: &vertices)
        let eyeColor = SIMD3<Float>(0.08, 0.08, 0.10)
        playerBodyPart(origin: origin, yaw: yaw, local: SIMD3<Float>(-0.12, 1.74 + bob, 0.27),
                       size: SIMD3<Float>(0.09, 0.12, 0.03), color: eyeColor, into: &vertices)
        playerBodyPart(origin: origin, yaw: yaw, local: SIMD3<Float>(0.12, 1.74 + bob, 0.27),
                       size: SIMD3<Float>(0.09, 0.12, 0.03), color: eyeColor, into: &vertices)
    }

    func enemyPart(origin: SIMD3<Float>, facing: Float, fall: Float, scale: Float,
                   local: SIMD3<Float>, size: SIMD3<Float>, color: SIMD3<Float>,
                   pitch: Float = 0, roll: Float = 0, into vertices: inout [Vertex]) {
        let scaledLocal = SIMD3<Float>(local.x * scale, local.y * scale, local.z * scale)
        let world = origin + rotated(scaledLocal, yaw: facing, pitch: fall, roll: 0)
        let scaledSize = SIMD3<Float>(size.x * scale, size.y * scale, size.z * scale)
        addPartBox(center: world, size: scaledSize, color: color,
                   yaw: facing, pitch: fall + pitch, roll: roll, into: &vertices)
    }

    func enemyLimb(origin: SIMD3<Float>, facing: Float, fall: Float, scale: Float,
                   hip: SIMD3<Float>, drop: Float, size: SIMD3<Float>, color: SIMD3<Float>,
                   pitch: Float, into vertices: inout [Vertex]) {
        let local = hip + rotated(SIMD3<Float>(0, -drop, 0), yaw: 0, pitch: pitch, roll: 0)
        enemyPart(origin: origin, facing: facing, fall: fall, scale: scale,
                  local: local, size: size, color: color, pitch: pitch, into: &vertices)
    }

    func buildEnemy(_ e: Enemy, into vertices: inout [Vertex]) {
        let s = e.scale
        let origin = SIMD3<Float>(e.x, MeshBuilder.heightAt(x: e.x, z: e.z), e.z)
        let fall = e.deathAnim * Float.pi * 0.48
        let legSwing = sin(e.walkPhase) * 0.5
        var torso = e.torsoColor
        var headCol = SIMD3<Float>(0.94, 0.74, 0.56)
        if e.hitFlash > 0 {
            let t = min(1, e.hitFlash * 6)
            let red = SIMD3<Float>(0.95, 0.35, 0.30)
            torso = SIMD3<Float>(torso.x + (red.x - torso.x) * t, torso.y + (red.y - torso.y) * t, torso.z + (red.z - torso.z) * t)
            headCol = SIMD3<Float>(headCol.x + (red.x - headCol.x) * t, headCol.y + (red.y - headCol.y) * t, headCol.z + (red.z - headCol.z) * t)
        }
        if e.slowTimer > 0 {
            let ice = SIMD3<Float>(0.6, 0.85, 1.0)
            torso = SIMD3<Float>(torso.x + (ice.x - torso.x) * 0.45, torso.y + (ice.y - torso.y) * 0.45, torso.z + (ice.z - torso.z) * 0.45)
        }

        enemyLimb(origin: origin, facing: e.facing, fall: fall, scale: s,
                  hip: SIMD3<Float>(-0.18, 0.62, 0), drop: 0.30,
                  size: SIMD3<Float>(0.30, 0.60, 0.34), color: e.pantsColor, pitch: legSwing, into: &vertices)
        enemyLimb(origin: origin, facing: e.facing, fall: fall, scale: s,
                  hip: SIMD3<Float>(0.18, 0.62, 0), drop: 0.30,
                  size: SIMD3<Float>(0.30, 0.60, 0.34), color: e.pantsColor, pitch: -legSwing, into: &vertices)
        enemyPart(origin: origin, facing: e.facing, fall: fall, scale: s,
                  local: SIMD3<Float>(0, 1.04, 0), size: SIMD3<Float>(0.74, 0.84, 0.42),
                  color: torso, into: &vertices)

        var rightPitch = legSwing
        if e.swing >= 0 {
            let t = min(1, e.swing / 0.3)
            let eased = t * t * (3 - 2 * t)
            rightPitch = 0.9 - 2.4 * eased
        }
        enemyLimb(origin: origin, facing: e.facing, fall: fall, scale: s,
                  hip: SIMD3<Float>(-0.52, 1.38, 0), drop: 0.39,
                  size: SIMD3<Float>(0.26, 0.78, 0.32), color: torso, pitch: -legSwing, into: &vertices)
        enemyLimb(origin: origin, facing: e.facing, fall: fall, scale: s,
                  hip: SIMD3<Float>(0.52, 1.38, 0), drop: 0.39,
                  size: SIMD3<Float>(0.26, 0.78, 0.32), color: headCol, pitch: rightPitch, into: &vertices)

        enemyPart(origin: origin, facing: e.facing, fall: fall, scale: s,
                  local: SIMD3<Float>(0, 1.72, 0), size: SIMD3<Float>(0.52, 0.52, 0.52),
                  color: headCol, into: &vertices)
        enemyPart(origin: origin, facing: e.facing, fall: fall, scale: s,
                  local: SIMD3<Float>(0, 2.0, 0), size: SIMD3<Float>(0.58, 0.16, 0.58),
                  color: SIMD3<Float>(0.72, 0.2, 0.2), into: &vertices)
        enemyPart(origin: origin, facing: e.facing, fall: fall, scale: s,
                  local: SIMD3<Float>(0, 1.85, -0.32), size: SIMD3<Float>(0.2, 0.3, 0.1),
                  color: SIMD3<Float>(0.72, 0.2, 0.2), roll: 0.4, into: &vertices)
        let eyeColor = SIMD3<Float>(0.08, 0.08, 0.10)
        enemyPart(origin: origin, facing: e.facing, fall: fall, scale: s,
                  local: SIMD3<Float>(-0.12, 1.74, 0.27), size: SIMD3<Float>(0.09, 0.12, 0.03),
                  color: eyeColor, into: &vertices)
        enemyPart(origin: origin, facing: e.facing, fall: fall, scale: s,
                  local: SIMD3<Float>(0.12, 1.74, 0.27), size: SIMD3<Float>(0.09, 0.12, 0.03),
                  color: eyeColor, into: &vertices)

        if e.kind == 3 {
            enemyPart(origin: origin, facing: e.facing, fall: fall, scale: s,
                      local: SIMD3<Float>(0, 1.58, 0.28), size: SIMD3<Float>(0.3, 0.22, 0.08),
                      color: SIMD3<Float>(0.15, 0.08, 0.08), into: &vertices)
            enemyPart(origin: origin, facing: e.facing, fall: fall, scale: s,
                      local: SIMD3<Float>(-0.32, 1.62, 0.22), size: SIMD3<Float>(0.18, 0.18, 0.18),
                      color: headCol, into: &vertices)
            enemyPart(origin: origin, facing: e.facing, fall: fall, scale: s,
                      local: SIMD3<Float>(0.32, 1.62, 0.22), size: SIMD3<Float>(0.18, 0.18, 0.18),
                      color: headCol, into: &vertices)
        }
        if e.kind == 2 {
            enemyPart(origin: origin, facing: e.facing, fall: fall, scale: s,
                      local: SIMD3<Float>(-0.52, 1.48, 0), size: SIMD3<Float>(0.34, 0.2, 0.44),
                      color: SIMD3<Float>(0.35, 0.35, 0.4), into: &vertices)
            enemyPart(origin: origin, facing: e.facing, fall: fall, scale: s,
                      local: SIMD3<Float>(0.52, 1.48, 0), size: SIMD3<Float>(0.34, 0.2, 0.44),
                      color: SIMD3<Float>(0.35, 0.35, 0.4), into: &vertices)
        }
        if e.isBoss {
            enemyPart(origin: origin, facing: e.facing, fall: fall, scale: s,
                      local: SIMD3<Float>(-0.55, 1.55, 0), size: SIMD3<Float>(0.16, 0.5, 0.16),
                      color: SIMD3<Float>(0.25, 0.22, 0.3), roll: -0.7, into: &vertices)
            enemyPart(origin: origin, facing: e.facing, fall: fall, scale: s,
                      local: SIMD3<Float>(0.55, 1.55, 0), size: SIMD3<Float>(0.16, 0.5, 0.16),
                      color: SIMD3<Float>(0.25, 0.22, 0.3), roll: 0.7, into: &vertices)
        }

        // HP bar (only when damaged and alive)
        if e.deadTimer < 0 && e.hp < e.maxHp {
            let frac = max(0, min(1, e.hp / e.maxHp))
            enemyPart(origin: origin, facing: e.facing, fall: fall, scale: s,
                      local: SIMD3<Float>(0, 2.45, 0), size: SIMD3<Float>(1.5, 0.16, 0.06),
                      color: SIMD3<Float>(0.25, 0.05, 0.05), into: &vertices)
            if frac > 0.01 {
                let fgW = 1.5 * frac
                let fgX = -(1.5 - fgW) * 0.5
                enemyPart(origin: origin, facing: e.facing, fall: fall, scale: s,
                          local: SIMD3<Float>(fgX, 2.45, 0.05), size: SIMD3<Float>(fgW, 0.11, 0.06),
                          color: SIMD3<Float>(0.35, 0.9, 0.4), into: &vertices)
            }
        }
    }

    func buildProjectile(_ p: Projectile, into vertices: inout [Vertex]) {
        let s = p.size
        let yawOfVel = atan2(p.vel.x, p.vel.z)
        if p.kind == 3 {
            addPartBox(center: p.pos, size: SIMD3<Float>(0.45 * s, 0.45 * s, 0.45 * s),
                       color: SIMD3<Float>(0.4, 0.9, 0.35), yaw: elapsed * 12, into: &vertices)
        } else if p.kind == 4 {
            addPartBox(center: p.pos, size: SIMD3<Float>(1.7 * s, 0.5 * s, 1.2 * s),
                       color: elementColor(p.element), yaw: yawOfVel, into: &vertices)
            addPartBox(center: p.pos + SIMD3<Float>(0, 0.35 * s, 0), size: SIMD3<Float>(1.2 * s, 0.35 * s, 0.8 * s),
                       color: SIMD3<Float>(0.95, 0.95, 0.95), yaw: yawOfVel, into: &vertices)
        } else if p.kind == 1 {
            // Anchor bolt
            addPartBox(center: p.pos, size: SIMD3<Float>(0.34 * s, 0.34 * s, 0.7 * s),
                       color: SIMD3<Float>(0.55, 0.58, 0.65), yaw: yawOfVel, into: &vertices)
            let dir = vecNormalized(p.vel)
            addPartBox(center: p.pos + dir * (0.5 * s), size: SIMD3<Float>(0.2 * s, 0.2 * s, 0.3 * s),
                       color: SIMD3<Float>(0.75, 0.78, 0.85), yaw: yawOfVel, into: &vertices)
        } else if p.kind == 2 {
            // Spear you ride (shaft pitched along the velocity vector)
            let dir = vecNormalized(p.vel)
            let pitchOfVel = -asin(max(-1, min(1, p.vel.y / max(vecLength(p.vel), 0.001))))
            addPartBox(center: p.pos, size: SIMD3<Float>(0.16 * s, 0.16 * s, 2.4 * s),
                       color: SIMD3<Float>(0.55, 0.38, 0.22), yaw: yawOfVel, pitch: pitchOfVel, into: &vertices)
            addPartBox(center: p.pos + dir * (1.35 * s), size: SIMD3<Float>(0.22 * s, 0.22 * s, 0.5 * s),
                       color: SIMD3<Float>(0.80, 0.83, 0.88), yaw: yawOfVel, pitch: pitchOfVel, into: &vertices)
            addPartBox(center: p.pos - dir * (1.15 * s), size: SIMD3<Float>(0.55 * s, 0.08 * s, 0.35 * s),
                       color: elementColor(p.element), yaw: yawOfVel, pitch: pitchOfVel, into: &vertices)
        } else if p.kind == 5 {
            // Thrown sword
            let dir = vecNormalized(p.vel)
            let pitchOfVel = -asin(max(-1, min(1, p.vel.y / max(vecLength(p.vel), 0.001))))
            addPartBox(center: p.pos, size: SIMD3<Float>(0.14 * s, 0.32 * s, 2.2 * s),
                       color: SIMD3<Float>(0.80, 0.83, 0.90), yaw: yawOfVel, pitch: pitchOfVel, into: &vertices)
            addPartBox(center: p.pos + dir * (1.25 * s), size: SIMD3<Float>(0.10 * s, 0.36 * s, 0.45 * s),
                       color: SIMD3<Float>(0.92, 0.94, 0.98), yaw: yawOfVel, pitch: pitchOfVel, into: &vertices)
            addPartBox(center: p.pos - dir * (0.95 * s), size: SIMD3<Float>(0.7 * s, 0.12 * s, 0.16 * s),
                       color: elementColor(p.element), yaw: yawOfVel, pitch: pitchOfVel, into: &vertices)
        } else if p.kind == 6 {
            // Jet gun tracer
            let pitchOfVel = -asin(max(-1, min(1, p.vel.y / max(vecLength(p.vel), 0.001))))
            addPartBox(center: p.pos, size: SIMD3<Float>(0.16 * s, 0.16 * s, 1.5 * s),
                       color: SIMD3<Float>(1.0, 0.72, 0.22), yaw: yawOfVel, pitch: pitchOfVel, into: &vertices)
            addPartBox(center: p.pos, size: SIMD3<Float>(0.09 * s, 0.09 * s, 0.9 * s),
                       color: SIMD3<Float>(1.0, 0.95, 0.8), yaw: yawOfVel, pitch: pitchOfVel, into: &vertices)
        } else {
            let col = elementColor(p.element)
            let spin = elapsed * 9 + Float(p.id)
            addPartBox(center: p.pos, size: SIMD3<Float>(0.5 * s, 0.5 * s, 0.5 * s),
                       color: col, yaw: spin, into: &vertices)
            let inner = SIMD3<Float>(col.x + (1 - col.x) * 0.5, col.y + (1 - col.y) * 0.5, col.z + (1 - col.z) * 0.5)
            addPartBox(center: p.pos, size: SIMD3<Float>(0.28 * s, 0.28 * s, 0.28 * s),
                       color: inner, yaw: -spin, into: &vertices)
        }
    }

    func buildPortals(into vertices: inout [Vertex]) {
        let portals: [(Float, Float, Float)] = [(portalAX, portalAZ, 0), (portalBX, portalBZ, 2.0)]
        for (px, pz, phase) in portals {
            let gy = MeshBuilder.heightAt(x: px, z: pz)
            let cy = gy + 1.7
            for i in 0..<10 {
                let a = elapsed * 1.5 + Float(i) * 0.628 + phase
                let pos = SIMD3<Float>(px + cos(a) * 1.9, cy + sin(a * 1.3) * 0.15, pz + sin(a) * 1.9)
                let col: SIMD3<Float> = i % 2 == 0 ? SIMD3<Float>(0.4, 0.85, 1.0) : SIMD3<Float>(1.0, 0.85, 0.4)
                addPartBox(center: pos, size: SIMD3<Float>(0.3, 0.3, 0.3), color: col, yaw: a, into: &vertices)
            }
            addPartBox(center: SIMD3<Float>(px, gy + 4.5, pz), size: SIMD3<Float>(0.45, 9, 0.45),
                       color: SIMD3<Float>(0.65, 0.9, 1.0), into: &vertices)
            addPartBox(center: SIMD3<Float>(px, gy + 0.2, pz), size: SIMD3<Float>(2.6, 0.4, 2.6),
                       color: SIMD3<Float>(0.55, 0.53, 0.5), yaw: elapsed * 0.3, into: &vertices)
        }
    }
}
