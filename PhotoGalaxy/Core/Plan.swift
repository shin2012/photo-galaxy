import Foundation

struct PhotoGroup: Identifiable, Equatable, Sendable {
    var members: [String]
    var best: String
    var chosen: String
    var reason: String
    /// 1등과 2등의 점수 차이. 작을수록 사람이 볼 가치가 커요
    var margin: Double
    var id: String { members[0] }
}

/// 관찰값 + 기준 + 직접 정한 것 → 최종 정리 결과. 순수 계산이라 슬라이더를 움직일 때마다 다시 만들어요.
struct Plan: Equatable, Sendable {
    var albums: [String: Album] = [:]
    var verdicts: [String: Classifier.Verdict] = [:]
    var groups: [PhotoGroup] = []
    var prints: Set<String> = []
    var counts: [Album: Int] = [:]

    static let sameMoment: TimeInterval = 3600

    static func make(_ records: [PhotoRecord], _ s: Criteria, _ o: Overrides) -> Plan {
        let photos = records.sorted { ($0.date, $0.id) < ($1.date, $1.id) }
        var plan = Plan()
        for p in photos {
            let v = Classifier.classify(p)
            plan.verdicts[p.id] = v
            plan.albums[p.id] = o.moved[p.id] ?? (v.confidence < s.threshold ? .review : v.album)
        }
        plan.groups = groups(photos.filter { plan.verdicts[$0.id]?.album != .document }, s, o)
        plan.prints = prints(photos, plan, s, o)
        for album in Album.allCases { plan.counts[album] = 0 }
        for a in plan.albums.values { plan.counts[a, default: 0] += 1 }
        plan.counts[.print] = plan.prints.count
        return plan
    }

    /// 직접 볼 묶음: 우열을 가리기 어려운 것부터
    func groupsToReview(_ limit: Int, _ o: Overrides) -> [PhotoGroup] {
        Array(groups.filter { $0.members.allSatisfy { !o.picked.contains($0) } }
            .sorted { ($0.margin, $0.id) < ($1.margin, $1.id) }.prefix(limit))
    }

    // MARK: 비슷한 사진

    static func groups(_ photos: [PhotoRecord], _ s: Criteria, _ o: Overrides) -> [PhotoGroup] {
        var out: [PhotoGroup] = [], run: [PhotoRecord] = []
        func close() {
            if run.count > 1 { out.append(group(run, s, o)) }
            run = []
        }
        for p in photos {
            if let last = run.last, !linked(last, p, s.similarity) { close() }
            run.append(p)
        }
        close()
        return out
    }

    static func linked(_ a: PhotoRecord, _ b: PhotoRecord, _ limit: Double) -> Bool {
        guard b.date.timeIntervalSince(a.date) < sameMoment, let g = a.gap, g.neighbor == b.id else { return false }
        return g.distance <= limit
    }

    static func score(_ p: PhotoRecord, sharpest: Double, _ s: Criteria) -> [(kind: Trait, value: Double)] {
        var out: [(Trait, Double)] = [(.sharp, p.sharpness / max(sharpest, 0.001) * s.sharpWeight), (.light, p.light * s.lightWeight)]
        if let f = p.face { out.insert((.face, f * s.faceWeight), at: 0) }
        return out
    }

    enum Trait { case face, sharp, light
        var praise: String {
            switch self {
            case .face: "표정이 가장 좋아요"
            case .sharp: "가장 또렷해요"
            case .light: "밝기가 가장 알맞아요"
            }
        }
    }

    static func group(_ run: [PhotoRecord], _ s: Criteria, _ o: Overrides) -> PhotoGroup {
        let sharpest = run.map(\.sharpness).max() ?? 1
        let parts = run.map { score($0, sharpest: sharpest, s) }
        let totals = parts.map { $0.reduce(0) { $0 + $1.value } }
        let order = totals.indices.sorted { totals[$0] == totals[$1] ? $0 < $1 : totals[$0] > totals[$1] }
        let top = order[0]
        // 다른 사진들의 평균보다 가장 크게 앞선 항목이 고른 이유
        var reason = "고르게 잘 나왔어요", lead = 0.02
        for part in parts[top] {
            let others = parts.indices.filter { $0 != top }.compactMap { i in parts[i].first { $0.kind == part.kind }?.value }
            guard !others.isEmpty else { continue }
            let d = part.value - others.reduce(0, +) / Double(others.count)
            if d > lead { lead = d; reason = part.kind.praise }
        }
        let best = run[top].id
        return PhotoGroup(members: run.map(\.id), best: best, chosen: run.first { o.picked.contains($0.id) }?.id ?? best,
                          reason: reason, margin: totals[order[0]] - totals[order[1]])
    }

    // MARK: 인화함

    static func quality(_ p: PhotoRecord) -> Double {
        let base = (p.aesthetic + 1) / 2 * 0.5 + min(1, p.sharpness) * 0.2 + p.light * 0.15
        return base + (p.face ?? 0.5) * 0.15
    }

    static func prints(_ photos: [PhotoRecord], _ plan: Plan, _ s: Criteria, _ o: Overrides) -> Set<String> {
        // 비슷한 사진은 고른 한 장만 후보가 돼요
        let losers = Set(plan.groups.flatMap { g in g.members.filter { $0 != g.chosen } })
        let pool = photos.filter { plan.verdicts[$0.id]?.album != .document && !losers.contains($0.id) }
            .map { ($0.id, quality($0)) }.sorted { ($0.1, $0.0) > ($1.1, $1.0) }
        var out = Set(pool.prefix(Int((Double(photos.count) * s.printRatio).rounded())).map(\.0))
        out.formUnion(o.picked.intersection(plan.albums.keys))
        for (id, on) in o.printed where plan.albums[id] != nil { if on { out.insert(id) } else { out.remove(id) } }
        return out
    }
}
