import Observation
import Photos
import SwiftUI

@MainActor @Observable
final class AppModel {
    enum Phase { case loading, needsAccess, empty, idle, sorting, picking, printing, done }

    private(set) var phase = Phase.loading
    private(set) var total = 0
    private(set) var analyzed = 0
    private(set) var analyzing = false
    private(set) var years: [Int] = []
    private(set) var year: Int?
    private(set) var passed = 0
    /// 폴더에 표시할 장수
    private(set) var shown: [Album: Int] = [:]
    private(set) var peeks: [Album: [UIImage]] = [:]
    private(set) var plan = Plan()
    private(set) var queue: [PhotoGroup] = []
    private(set) var turn = 0
    private(set) var saving = false
    private(set) var savedPlan: Plan?
    var notice: Notice?

    struct Notice: Identifiable {
        let id = UUID()
        var text: String
        var undo: Overrides?
    }

    var criteria = Store.criteria() {
        didSet { if criteria != oldValue { criteriaChanged(from: oldValue) } }
    }
    private(set) var overrides = Store.overrides()

    @ObservationIgnored let scene = GalaxyScene(size: CGSize(width: 390, height: 844))
    @ObservationIgnored private(set) var records: [String: PhotoRecord] = [:]
    @ObservationIgnored private var assets: [PHAsset] = []
    @ObservationIgnored private var atlas: Atlas?
    @ObservationIgnored private var slot: [String: Int] = [:]
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var analysis: Task<Void, Never>?

    init() {
        scene.scaleMode = .resizeFill
        scene.onFlight = { [weak self] landed, i in MainActor.assumeIsolated { self?.flying(landed, i) } }
        scene.onFinish = { [weak self] in MainActor.assumeIsolated { self?.flightEnded() } }
    }

    // MARK: 불러오기와 분석

    func boot() {
        guard phase == .loading || phase == .needsAccess else { return }
        if PhotoLibrary.canRead { reload() } else { phase = .needsAccess }
    }

    func requestAccess() async {
        if PHPhotoLibrary.authorizationStatus(for: .readWrite) == .notDetermined {
            _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            boot()
        } else if let url = URL(string: UIApplication.openSettingsURLString) {
            await UIApplication.shared.open(url)
        }
    }

    func reload() {
        loading?.cancel()
        analysis?.cancel()
        analyzing = false
        phase = .loading
        let start = criteria.scope.start(from: .now)
        loading = Task {
            let found = await Task.detached { PhotoLibrary.assets(since: start) }.value
            let known = await AnalysisEngine.shared.all()
            let sheet = await Atlas.make(found)
            if Task.isCancelled { return }
            assets = found
            records = known
            atlas = sheet
            total = found.count
            slot = Dictionary(uniqueKeysWithValues: (sheet?.ids ?? []).enumerated().map { ($1, $0) })
            years = Array(Set(found.compactMap { $0.creationDate.map(Self.year) })).sorted()
            guard let sheet else { phase = .empty; return }
            scene.load(sheet)
            scene.light(sheet.ids.indices.filter { known[sheet.ids[$0]] != nil })
            analyzed = found.filter { known[$0.localIdentifier] != nil }.count
            toIdle()
            analyze()
        }
    }

    private func analyze() {
        analyzing = true
        let list = assets
        analysis = Task(priority: .utility) {
            await AnalysisEngine.shared.run(list) { p in
                Task { @MainActor [weak self] in self?.merge(p) }
            }
            if !Task.isCancelled { analyzing = false; if phase == .done { rebuild() } }
        }
    }

    private func merge(_ p: AnalysisEngine.Progress) {
        var fresh: [Int] = []
        for r in p.changed {
            if records.updateValue(r, forKey: r.id) == nil {
                analyzed += 1
                if let i = slot[r.id] { fresh.append(i) }
            }
        }
        scene.light(fresh)
    }

    private static func year(_ d: Date) -> Int { Calendar.current.component(.year, from: d) }

    // MARK: 흐름

    var canStart: Bool { analyzed > 0 }

    func start() {
        guard let atlas else { return }
        rebuild()
        shown = [:]
        peeks = [:]
        savedPlan = nil
        phase = .sorting
        if scene.still { flightEnded(); return }
        scene.sort(atlas.ids.map { plan.albums[$0] ?? .review })
    }

    func skip() {
        if phase == .sorting { scene.dim(); flightEnded() } else if phase == .picking { gather() }
    }

    func restart() { toIdle() }

    private func toIdle() {
        phase = .idle
        year = nil
        shown = [:]
        peeks = [:]
        scene.idle()
    }

    private func flying(_ landed: [Album: Int], _ i: Int) {
        guard let atlas else { return }
        if phase == .printing {
            let n = landed[.print] ?? 0, all = max(1, printSlots.count)
            shown[.print] = Int((Double(n) / Double(all) * Double(plan.prints.count)).rounded())
            passed = shown[.print] ?? 0
            if n > 0, peeks[.print] == nil { peeks[.print] = peek(.print) }
            return
        }
        guard phase == .sorting else { return }
        // 은하에는 일부만 그릴 수 있으니, 폴더 숫자는 전체 장수에 맞춰 늘려요
        var sum = 0
        for (a, n) in landed {
            let drawn = max(1, drawnCounts[a] ?? 1)
            let v = Int((Double(n) / Double(drawn) * Double(plan.counts[a] ?? 0)).rounded())
            shown[a] = v
            sum += v
            if n > 0, peeks[a] == nil { peeks[a] = peek(a) }
        }
        passed = sum
        if atlas.ids.indices.contains(i), let d = records[atlas.ids[i]]?.date { year = Self.year(d) }
    }

    private func flightEnded() {
        if phase == .sorting {
            year = nil
            settle(withPrints: false)
            queue = plan.groupsToReview(criteria.reviewLimit, overrides)
            turn = 0
            if queue.isEmpty { gather() } else { phase = .picking; scene.dim() }
        } else if phase == .printing {
            settle(withPrints: true)
            phase = .done
            scene.finish(printSlots)
        }
    }

    private func gather() {
        rebuild()
        phase = .printing
        passed = 0
        if scene.still || printSlots.isEmpty { flightEnded() } else { scene.gather(printSlots) }
    }

    private var printSlots: [Int] { plan.prints.compactMap { slot[$0] }.sorted() }
    @ObservationIgnored private var drawnCounts: [Album: Int] = [:]

    private func settle(withPrints: Bool) {
        shown = plan.counts
        if !withPrints { shown[.print] = 0 }
        for a in Album.allCases where a != .print || withPrints { peeks[a] = peek(a) }
        if !withPrints { peeks[.print] = nil }
    }

    private func peek(_ a: Album) -> [UIImage] {
        guard let atlas else { return [] }
        let ids = a == .print ? plan.prints.sorted() : atlas.ids.filter { plan.albums[$0] == a }
        return ids.compactMap { slot[$0] }.suffix(3).compactMap(atlas.thumbnail)
    }

    private func rebuild() {
        let ids = Set(assets.map(\.localIdentifier))
        plan = Plan.make(records.values.filter { ids.contains($0.id) }, criteria, overrides)
        drawnCounts = (atlas?.ids ?? []).reduce(into: [:]) { $0[plan.albums[$1] ?? .review, default: 0] += 1 }
        if phase == .done {
            settle(withPrints: true)
            scene.setOrbit(printSlots)
        }
    }

    // MARK: 비슷한 사진 고르기

    var group: PhotoGroup? {
        guard phase == .picking, queue.indices.contains(turn) else { return nil }
        // 기준을 바꾸면 추천도 바로 따라와요
        let g = queue[turn]
        return plan.groups.first { $0.members == g.members } ?? g
    }

    var remaining: Int { max(0, queue.count - turn - 1) }

    func choose(_ id: String) {
        guard let g = group else { return }
        overrides.picked.subtract(g.members)
        overrides.picked.insert(id)
        commit()
    }

    func nextGroup() {
        if let g = group, !g.members.contains(where: overrides.picked.contains) { choose(g.chosen) }
        if turn + 1 < queue.count { turn += 1 } else { gather() }
    }

    // MARK: 직접 정하기

    func photos(in a: Album) -> [PhotoRecord] {
        let ids = a == .print ? Array(plan.prints) : plan.albums.filter { $0.value == a }.map(\.key)
        return ids.compactMap { records[$0] }.sorted { ($0.date, $0.id) > ($1.date, $1.id) }
    }

    func move(_ id: String, to a: Album) {
        let before = overrides
        overrides.moved[id] = a
        commit()
        notice = Notice(text: "\(a.name) 앨범으로 옮겼어요", undo: before)
    }

    func togglePrint(_ id: String) {
        let before = overrides, on = !plan.prints.contains(id)
        overrides.printed[id] = on
        if !on { overrides.picked.remove(id) }
        commit()
        notice = Notice(text: on ? "인화함에 담았어요" : "인화함에서 뺐어요", undo: before)
    }

    func undo(_ o: Overrides) {
        overrides = o
        commit()
        notice = nil
    }

    private func commit() {
        try? Disk.save(overrides, "overrides.json")
        rebuild()
    }

    private func criteriaChanged(from old: Criteria) {
        try? Disk.save(criteria, "criteria.json")
        scene.speed_ = criteria.speed
        if criteria.scope != old.scope { reload(); return }
        if phase != .loading, phase != .sorting, phase != .printing { rebuild() }
    }

    // MARK: 사진 앱에 저장

    var needsSave: Bool { savedPlan?.albums != plan.albums || savedPlan?.prints != plan.prints }

    func save() async {
        guard !saving else { return }
        saving = true
        defer { saving = false }
        let snapshot = plan
        var targets: [Album: Set<String>] = [.print: snapshot.prints]
        for a in Album.content { targets[a] = Set(snapshot.albums.filter { $0.value == a }.map(\.key)) }
        do {
            try await AlbumWriter.save(targets)
            savedPlan = snapshot
            notice = Notice(text: "사진 앱의 ‘사진 은하’ 폴더에 담았어요")
        } catch {
            let limited = PHPhotoLibrary.authorizationStatus(for: .readWrite) == .limited
            notice = Notice(text: limited ? "설정에서 전체 사진 접근을 허용해야 저장할 수 있어요" : "저장하지 못했어요. 다시 눌러 주세요")
        }
    }
}
