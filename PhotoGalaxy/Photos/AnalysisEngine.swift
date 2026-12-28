import BackgroundTasks
import Photos

/// 분석 결과를 모으고 저장해요. 앱을 켰을 때도, 밤에 충전할 때도 같은 엔진을 써요.
actor AnalysisEngine {
    static let shared = AnalysisEngine()

    struct Progress: Sendable {
        var changed: [PhotoRecord]
        var done: Int
        var total: Int
    }

    private var records: [String: PhotoRecord]?
    private var running = false

    func all() -> [String: PhotoRecord] {
        if let records { return records }
        let list: [PhotoRecord] = Disk.load("records.json") ?? []
        let map = Dictionary(list.filter { $0.version == PhotoRecord.currentVersion }.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        records = map
        return map
    }

    /// `assets`는 오래된 순. 최근 사진부터 거꾸로 분석하고, 중간에 멈춰도 이어서 해요.
    func run(_ assets: [PHAsset], report: @escaping @Sendable (Progress) -> Void) async {
        // 앞선 분석이 취소를 마무리할 때까지 잠깐 기다려요
        while running {
            if Task.isCancelled { return }
            try? await Task.sleep(for: .milliseconds(200))
        }
        running = true
        defer { running = false }

        var store = all()
        let list = Array(assets.reversed()), chunk = 4
        var prints: [String: Analyzer.Print] = [:], unsaved = 0

        for start in stride(from: 0, to: list.count, by: chunk) {
            if Task.isCancelled { break }
            let part = start..<min(start + chunk, list.count)
            let todo = part.filter { store[list[$0].localIdentifier] == nil }
            var changed: Set<String> = []

            let results = await withTaskGroup(of: (PhotoRecord, Analyzer.Print?)?.self) { g in
                for i in todo { let a = list[i]; g.addTask { Analyzer.analyze(a) } }
                var out: [(PhotoRecord, Analyzer.Print?)] = []
                for await r in g { if let r { out.append(r) } }
                return out
            }
            for (r, p) in results {
                store[r.id] = r
                prints[r.id] = p
                changed.insert(r.id)
            }

            // 바로 다음 사진과 얼마나 닮았는지. 한 시간 넘게 떨어진 사진은 비교하지 않아요
            for i in part where i > 0 {
                let a = list[i], b = list[i - 1], id = a.localIdentifier, next = b.localIdentifier
                guard var r = store[id], store[next] != nil, r.gap?.neighbor != next,
                      let da = a.creationDate, let db = b.creationDate, db.timeIntervalSince(da) < Plan.sameMoment else { continue }
                if prints[id] == nil { prints[id] = Analyzer.featurePrint(a) }
                if prints[next] == nil { prints[next] = Analyzer.featurePrint(b) }
                let d = prints[id].flatMap { p in prints[next].map { p.distance($0) } } ?? 99
                r.gap = .init(neighbor: next, distance: d)
                store[id] = r
                changed.insert(id)
            }
            let keep = Set(part.map { list[$0].localIdentifier })
            prints = prints.filter { keep.contains($0.key) }

            records = store
            unsaved += changed.count
            if unsaved >= 200 { persist(); unsaved = 0 }
            if !changed.isEmpty || part.upperBound == list.count {
                report(Progress(changed: changed.compactMap { store[$0] }, done: part.upperBound, total: list.count))
            }
        }
        if unsaved > 0 { persist() }
    }

    private func persist() { try? Disk.save(Array((records ?? [:]).values), "records.json") }
}

/// 충전 중일 때 iOS가 골라주는 시간에 새 사진을 미리 분석해 둬요.
enum NightShift {
    static let id = "kr.b-612.photogalaxy.analyze"

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: nil) { task in
            schedule()
            let work = Task.detached(priority: .utility) {
                if PhotoLibrary.canRead {
                    let c = Store.criteria()
                    await AnalysisEngine.shared.run(PhotoLibrary.assets(since: c.scope.start(from: .now))) { _ in }
                }
                task.setTaskCompleted(success: !Task.isCancelled)
            }
            task.expirationHandler = { work.cancel() }
        }
    }

    static func schedule() {
        let r = BGProcessingTaskRequest(identifier: id)
        r.requiresExternalPower = true
        try? BGTaskScheduler.shared.submit(r)
    }
}

enum Store {
    static func criteria() -> Criteria { Disk.load("criteria.json") ?? Criteria() }
    static func overrides() -> Overrides { Disk.load("overrides.json") ?? Overrides() }
}
