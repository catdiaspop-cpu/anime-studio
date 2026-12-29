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
