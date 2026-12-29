import Foundation
import simd

/// Мини-движок общих систем поверх мира Game: цикл дня/ночи для выживания
/// и хоррора, маленький детерминированный ГСЧ и разброс точек подбора
/// по земле. Режимы из Modes.swift используют эти системы вместо
/// собственных костылей — так режимы остаются отдельными играми,
/// а движок один.
struct DayNightCycle {
    enum Phase: Equatable {
        case day, dusk, night, dawn
    }

    var t: Float = 0
    let dayLength: Float = 55
    let duskLength: Float = 10
    let nightLength: Float = 35
    let dawnLength: Float = 10

    var period: Float { dayLength + duskLength + nightLength + dawnLength }

    var phase: Phase {
        if t < dayLength { return .day }
        if t < dayLength + duskLength { return .dusk }
        if t < dayLength + duskLength + nightLength { return .night }
        return .dawn
    }

    var isNight: Bool { phase == .night }

    /// Плотность тумана под фазу — рендерер берёт её в uniform[35].
    var fogDensity: Float {
        switch phase {
        case .night: return 0.035
        case .dusk: return 0.016
        case .dawn: return 0.012
        case .day: return 0.006
        }
    }

    /// Тикает цикл; возвращает true в кадре, когда начался новый день.
    mutating func update(_ dt: Float) -> Bool {
        t += dt
        if t >= period {
            t -= period
            return true
        }
        return false
    }

    mutating func reset() { t = 0 }
}

/// Крошечный LCG-ГСЧ: одинаковый сид — одинаковые раскладки, без зависимости
/// от системного random().
struct SimpleRNG {
    var state: UInt64

    init(seed: UInt64) {
        state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    mutating func nextFloat() -> Float {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        let v = (state >> 33) & 0xFFFFFF
        return Float(v) / Float(0x1000000)
    }
}

/// Разбрасывает точки подбора по кольцу вокруг центра на высоте рельефа.
func scatterGroundPoints(count: Int, rng: inout SimpleRNG, centerX: Float, centerZ: Float, radius: Float) -> [SIMD3<Float>] {
    var out: [SIMD3<Float>] = []
    for _ in 0..<count {
        let a = rng.nextFloat() * Float.pi * 2
        let r = radius * (0.35 + 0.65 * rng.nextFloat())
        let x = centerX + cos(a) * r
        let z = centerZ + sin(a) * r
        out.append(SIMD3<Float>(x, MeshBuilder.heightAt(x: x, z: z) + 1.1, z))
    }
    return out
}

/// Состояние неба и света на кадр: зенит/горизонт, солнце, туман и фонарь.
/// Рендерер берёт это из computeSky каждый кадр и пишет в юниформы шейдера —
/// у каждой игры свой световой характер, а в выживании небо живёт по циклу.
struct SkyState {
    var zenith: SIMD3<Float> = SIMD3<Float>(0.22, 0.48, 0.84)
    var horizon: SIMD3<Float> = SIMD3<Float>(0.62, 0.79, 0.94)
    var sunDir: SIMD3<Float> = SIMD3<Float>(0, 1, 0)
    var sunColor: SIMD3<Float> = SIMD3<Float>(1, 0.96, 0.88)
    var sunIntensity: Float = 0.9
    var ambientLevel: Float = 0.8
    var fogDensity: Float = 0.006
    var flashlight: Float = 0
    var nightFactor: Float = 0
}

func blendV(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> {
    a + (b - a) * t
}

func blendSky(_ a: SkyState, _ b: SkyState, _ t: Float) -> SkyState {
    var out = a
    out.zenith = blendV(a.zenith, b.zenith, t)
    out.horizon = blendV(a.horizon, b.horizon, t)
    out.sunDir = vecNormalized(blendV(a.sunDir, b.sunDir, t))
    out.sunColor = blendV(a.sunColor, b.sunColor, t)
    out.sunIntensity = a.sunIntensity + (b.sunIntensity - a.sunIntensity) * t
    out.ambientLevel = a.ambientLevel + (b.ambientLevel - a.ambientLevel) * t
    out.fogDensity = a.fogDensity + (b.fogDensity - a.fogDensity) * t
    out.flashlight = a.flashlight + (b.flashlight - a.flashlight) * t
    out.nightFactor = a.nightFactor + (b.nightFactor - a.nightFactor) * t
    return out
}

func daySkyState() -> SkyState {
    var s = SkyState()
    s.sunDir = vecNormalized(SIMD3<Float>(0.45, 0.8, 0.35))
    return s
}

func duskSkyState() -> SkyState {
    var s = SkyState()
    s.zenith = SIMD3<Float>(0.2, 0.24, 0.48)
    s.horizon = SIMD3<Float>(0.92, 0.58, 0.32)
    s.sunDir = vecNormalized(SIMD3<Float>(-0.8, 0.18, 0.25))
    s.sunColor = SIMD3<Float>(1.0, 0.7, 0.42)
    s.sunIntensity = 0.8
    s.ambientLevel = 0.7
    s.fogDensity = 0.016
    s.flashlight = 0.5
    s.nightFactor = 0.65
    return s
}

func nightSkyState(fog: Float, flash: Float) -> SkyState {
    var s = SkyState()
    s.zenith = SIMD3<Float>(0.008, 0.014, 0.032)
    s.horizon = SIMD3<Float>(0.03, 0.05, 0.085)
    s.sunDir = vecNormalized(SIMD3<Float>(-0.4, 0.7, -0.3))
    s.sunColor = SIMD3<Float>(0.55, 0.65, 1.0)
    s.sunIntensity = 0.16
    s.ambientLevel = 0.55
    s.fogDensity = fog
    s.flashlight = flash
    s.nightFactor = 1
    return s
}

func computeSky(mode: GameMode, cycle: DayNightCycle) -> SkyState {
    switch mode {
    case .adventure:
        return daySkyState()
    case .build:
        var s = daySkyState()
        s.zenith = SIMD3<Float>(0.28, 0.52, 0.86)
        s.horizon = SIMD3<Float>(0.72, 0.82, 0.92)
        s.sunDir = vecNormalized(SIMD3<Float>(0.75, 0.5, 0.2))
        s.sunColor = SIMD3<Float>(1.0, 0.9, 0.75)
        s.sunIntensity = 0.85
        s.fogDensity = 0.005
        return s
    case .flight, .race:
        var s = daySkyState()
        s.zenith = SIMD3<Float>(0.3, 0.55, 0.9)
        s.horizon = SIMD3<Float>(0.8, 0.9, 1.0)
        s.sunIntensity = 0.95
        s.ambientLevel = 0.85
        s.fogDensity = 0.0038
        return s
    case .arena:
        var s = duskSkyState()
        s.zenith = SIMD3<Float>(0.24, 0.2, 0.44)
        s.horizon = SIMD3<Float>(0.95, 0.55, 0.3)
        s.sunIntensity = 0.9
        s.ambientLevel = 0.75
        s.fogDensity = 0.009
        s.flashlight = 0
        s.nightFactor = 0.25
        return s
    case .horror:
        return nightSkyState(fog: 0.055, flash: 1.0)
    case .survival:
        let day = daySkyState()
        let dusk = duskSkyState()
        let night = nightSkyState(fog: cycle.fogDensity, flash: 0.9)
        let t = cycle.t
        var sky: SkyState
        if t < cycle.dayLength {
            sky = day
        } else if t < cycle.dayLength + cycle.duskLength {
            sky = blendSky(day, dusk, (t - cycle.dayLength) / cycle.duskLength)
        } else if t < cycle.dayLength + cycle.duskLength + cycle.nightLength {
            let p = (t - cycle.dayLength - cycle.duskLength) / cycle.nightLength
            sky = blendSky(dusk, night, min(1, p * 4))
        } else {
            let p = (t - cycle.dayLength - cycle.duskLength - cycle.nightLength) / cycle.dawnLength
            sky = blendSky(night, day, p)
        }
        sky.fogDensity = cycle.fogDensity
        return sky
    }
}
