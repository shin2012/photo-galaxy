import Foundation

struct SeededRandom: RandomNumberGenerator {
    var state: UInt64
    init(_ seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// 은하에서 사진 한 장의 자리. 오래된 사진이 바깥, 최근 사진이 안쪽이에요.
struct Star: Sendable {
    var angle: Double
    var radius: Double
    /// 날아갈 때 옆으로 휘는 정도
    var sway: Double

    static func layout(_ n: Int, inner: Double = 0.015, seed: UInt64 = 9) -> [Star] {
        var r = SeededRandom(seed)
        return (0..<n).map { i in
            let base = (1 - Double(i) / Double(max(n, 1)) * (1 - inner)).squareRoot()
            let noise = Double.random(in: -0.5...0.5, using: &r) * (Double.random(in: 0...1.7, using: &r) + 0.4)
            return Star(angle: Double(i % 2) * .pi - base * 4.1 + noise * (1.5 - base * 0.5),
                        radius: base + Double.random(in: -0.085...0.085, using: &r), sway: Double.random(in: -0.5...0.5, using: &r))
        }
    }
}

/// 은하 원반. 좌표는 중심 기준이고 y는 아래로 커져요.
struct Disc: Sendable {
    var radius: Double
    var squash: Double
    static let tilt = -0.32

    init(width: Double, height: Double) {
        radius = min(max(width * 0.56, 200), max(height, 1) * 0.78, 390)
        squash = min(0.8, height / 2.15 / radius)
    }

    func point(_ s: Star, rotation: Double) -> (x: Double, y: Double, depth: Double) {
        let a = s.angle + rotation, x = cos(a) * s.radius * radius, y = sin(a) * s.radius * radius * squash
        let c = cos(Disc.tilt), k = sin(Disc.tilt)
        return (x * c - y * k, x * k + y * c, 0.78 + 0.3 * (sin(a) + 1) / 2)
    }

    func tile(_ n: Int, max top: Double = 48) -> Double {
        min(top, Swift.max(9, (radius * radius * squash * 1.7 / Double(Swift.max(n, 1))).squareRoot() * 1.25))
    }
}

enum Timing {
    static func sort(_ n: Int, speed: Double) -> Double { min(9.5, 1.8 + Double(n) * 0.0064) / speed }
    static func print(_ n: Int, speed: Double) -> Double { min(2.6, 0.5 + Double(n) * 0.018) / speed }
    static func ease(_ e: Double) -> Double { e < 0.5 ? 2 * e * e : 1 - pow(2 - 2 * e, 2) / 2 }
}
