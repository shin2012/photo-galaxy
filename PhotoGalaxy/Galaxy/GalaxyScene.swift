import SpriteKit
import UIKit

/// 은하와 날아가는 사진을 그려요. 좌표 입력은 모두 화면 기준(왼쪽 위가 0)이에요.
final class GalaxyScene: SKScene {
    enum Mode { case idle, sorting, picking, printing, done }

    /// 은하가 놓일 자리와 폴더 자리
    var stage = CGRect(x: 0, y: 100, width: 390, height: 300)
    var folders: [Album: CGPoint] = [:]
    var speed_ = 1.0
    var still = false

    /// (지금까지 폴더에 들어간 장수, 방금 지나는 사진 번호)
    var onFlight: (([Album: Int], Int) -> Void)?
    var onFinish: (() -> Void)?

    private(set) var mode = Mode.idle
    private var nodes: [SKSpriteNode] = [], stars: [Star] = []
    private var albums: [Album] = []
    private var orbit: [Int] = [], orbitStars: [Star] = []
    private var landed: [Album: Int] = [:], next = 0
    private var began: TimeInterval?, last: TimeInterval = 0, frame_ = 0
    private var rotation = 0.0, spin = 0.0, dragging = false
    private let glow = SKSpriteNode(), dust = SKNode()
    private var dustStars: [Star] = []

    override func didMove(to view: SKView) {
        backgroundColor = .clear
        view.allowsTransparency = true
        guard glow.parent == nil else { return }
        glow.zPosition = -2
        addChild(glow)
        dust.zPosition = -1
        addChild(dust)
        dustStars = Star.layout(220, seed: 4)
        for _ in dustStars {
            let n = SKSpriteNode(color: .gray, size: CGSize(width: 1.4, height: 1.4))
            n.alpha = 0.35
            dust.addChild(n)
        }
    }

    func paint(dark: Bool) {
        let side: CGFloat = 256, c = dark ? UIColor(red: 1, green: 0.95, blue: 0.87, alpha: 1) : .white
        let stops: [(CGFloat, CGFloat)] = dark ? [(0, 0.9), (0.09, 0.8), (0.3, 0.2), (1, 0)] : [(0, 1), (0.1, 1), (0.35, 0.8), (1, 0)]
        let img = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { ctx in
            let g = CGGradient(colorsSpace: nil, colors: stops.map { c.withAlphaComponent($0.1).cgColor } as CFArray, locations: stops.map(\.0))
            if let g { ctx.cgContext.drawRadialGradient(g, startCenter: CGPoint(x: side / 2, y: side / 2), startRadius: 0,
                                                        endCenter: CGPoint(x: side / 2, y: side / 2), endRadius: side / 2, options: []) }
        }
        glow.texture = SKTexture(image: img)
    }

    func load(_ atlas: Atlas) {
        nodes.forEach { $0.removeFromParent() }
        let sheet = SKTexture(cgImage: atlas.image), w = 1 / CGFloat(atlas.columns), h = 1 / CGFloat(atlas.rows)
        nodes = atlas.ids.indices.map { i in
            let r = CGRect(x: CGFloat(i % atlas.columns) * w, y: 1 - CGFloat(i / atlas.columns + 1) * h, width: w, height: h)
            let n = SKSpriteNode(texture: SKTexture(rect: r, in: sheet), size: CGSize(width: 10, height: 10))
            n.alpha = 0.35
            addChild(n)
            return n
        }
        stars = Star.layout(nodes.count)
        idle()
    }

    /// 분석이 끝난 사진은 또렷하게
    func light(_ indices: [Int]) { for i in indices where nodes.indices.contains(i) { nodes[i].alpha = 1 } }

    func idle() { mode = .idle; orbit = [] }
    func dim() { mode = .picking; nodes.forEach { $0.isHidden = true } }

    func sort(_ albums: [Album]) {
        self.albums = albums
        start(.sorting)
    }

    func gather(_ prints: [Int]) {
        setOrbit(prints)
        start(.printing)
    }

    func finish(_ prints: [Int]) {
        setOrbit(prints)
        start(.done)
    }

    /// 완료 화면에서 인화함이 바뀌었을 때
    func setOrbit(_ prints: [Int]) {
        orbit = prints
        orbitStars = Star.layout(prints.count, inner: 0.1)
    }

    private func start(_ m: Mode) { mode = m; began = nil; next = 0; landed = [:] }

    func drag(_ dx: CGFloat) { dragging = true; spin = Double(dx) * -0.0045; rotation += spin }
    func release() { dragging = false }

    override func update(_ now: TimeInterval) {
        let dt = min(0.05, now - last)
        last = now
        frame_ += 1
        if !still { rotation -= dt * 0.07 }
        if !dragging { rotation += spin; spin *= 0.94 }
        let t0 = began ?? now
        began = t0
        let t = now - t0, disc = Disc(width: stage.width, height: stage.height)

        glow.position = flip(CGPoint(x: stage.midX, y: stage.midY))
        glow.zRotation = -Disc.tilt
        glow.size = CGSize(width: disc.radius * 1.25, height: disc.radius * 1.25 * disc.squash)
        glow.alpha = mode == .picking ? 0.25 : 1
        for (n, s) in zip(dust.children, dustStars) { n.position = place(disc, s, rotation * 0.6).0 }

        switch mode {
        case .idle: for i in nodes.indices { rest(i, disc, disc.tile(nodes.count)) }
        case .sorting: sorting(t, disc)
        case .picking: break
        case .printing: printing(t)
        case .done: orbiting(t, disc)
        }
    }

    // MARK: 움직임

    private func sorting(_ t: Double, _ disc: Disc) {
        let n = nodes.count, total = Timing.sort(n, speed: speed_), flight = 0.95 / max(speed_, 0.6), size = disc.tile(n)
        for i in next..<n {
            let e = (t - Double(i) / Double(max(n, 1)) * total) / flight
            if e <= 0 { rest(i, disc, size); continue }
            let node = nodes[i]
            if e >= 1 { node.isHidden = true; continue }
            let s = stars[i], (p, depth) = place(disc, s, rotation), to = flip(folders[albums[i]] ?? .zero)
            let v = Timing.ease(e), up = sin(e * .pi)
            node.isHidden = false
            node.position = CGPoint(x: mix(p.x, to.x, v, up * s.sway * 110), y: mix(p.y, to.y, v * v, up * 18))
            let side = size * depth * (1 - v) + 15 * v + up * 20
            node.size = CGSize(width: side, height: side)
        }
        while next < n, t - Double(next) / Double(n) * total >= flight {
            landed[albums[next], default: 0] += 1
            next += 1
        }
        if frame_ % 3 == 0 || next >= n { onFlight?(landed, min(n - 1, Int(t / total * Double(n)))) }
        if next >= n { mode = .picking; onFinish?() }
    }

    private func printing(_ t: Double) {
        let n = orbit.count, total = Timing.print(n, speed: speed_), to = flip(folders[.print] ?? .zero)
        var arrived = 0
        for (k, i) in orbit.enumerated() {
            let e = (t - Double(k) / Double(max(n, 1)) * total) / 0.9, node = nodes[i]
            node.isHidden = e <= 0 || e >= 1
            if e >= 1 { arrived += 1; continue }
            if e <= 0 { continue }
            let from = flip(folders[albums.indices.contains(i) ? albums[i] : .people] ?? .zero), v = Timing.ease(e), up = sin(e * .pi)
            node.position = CGPoint(x: mix(from.x, to.x, v, up * stars[i].sway * 60), y: mix(from.y, to.y, v, up * Double(stage.height) * 0.42))
            let side = 16 + up * 30
            node.size = CGSize(width: side, height: side)
        }
        if frame_ % 3 == 0 || arrived >= n { onFlight?([.print: arrived], 0) }
        if arrived >= n { mode = .picking; onFinish?() }
    }

    /// 마지막에는 인화할 사진만 남아 작은 은하가 돼요
    private func orbiting(_ t: Double, _ disc: Disc) {
        nodes.forEach { $0.isHidden = true }
        let v = still ? 1 : Timing.ease(min(1, t / 1.1)), from = flip(folders[.print] ?? .zero), size = disc.tile(orbit.count, max: 40)
        for (k, i) in orbit.enumerated() where nodes.indices.contains(i) {
            let (p, depth) = place(disc, orbitStars[k], rotation), node = nodes[i], side = size * depth * (0.4 + 0.6 * v)
            node.isHidden = false
            node.alpha = 1
            node.position = CGPoint(x: mix(from.x, p.x, v, 0), y: mix(from.y, p.y, v, 0))
            node.size = CGSize(width: side, height: side)
        }
    }

    private func rest(_ i: Int, _ disc: Disc, _ size: Double) {
        let (p, depth) = place(disc, stars[i], rotation), n = nodes[i]
        n.isHidden = false
        n.position = p
        n.size = CGSize(width: size * depth, height: size * depth)
    }

    private func place(_ disc: Disc, _ s: Star, _ rot: Double) -> (CGPoint, Double) {
        let p = disc.point(s, rotation: rot)
        return (flip(CGPoint(x: stage.midX + p.x, y: stage.midY + p.y)), p.depth)
    }

    private func mix(_ a: CGFloat, _ b: CGFloat, _ v: Double, _ add: Double) -> CGFloat { a + (b - a) * CGFloat(v) + CGFloat(add) }

    private func flip(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: size.height - p.y) }
}
