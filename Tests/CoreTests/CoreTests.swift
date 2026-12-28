import XCTest
@testable import Core

final class CoreTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    func photo(_ id: String, _ sec: Double = 0, _ labels: [String: Double] = ["beach": 0.9], edit: (inout PhotoRecord) -> Void = { _ in }) -> PhotoRecord {
        var p = PhotoRecord(id: id, date: t0.addingTimeInterval(sec))
        p.labels = labels.map { LabelHit(name: $0.key, confidence: $0.value) }
        p.sharpness = 0.5
        edit(&p)
        return p
    }

    func burst() -> [PhotoRecord] {
        [photo("a", 0) { $0.face = 0.2; $0.gap = .init(neighbor: "b", distance: 0.2) },
         photo("b", 2) { $0.face = 0.9; $0.gap = .init(neighbor: "c", distance: 0.3) },
         photo("c", 4) { $0.face = 0.3; $0.sharpness = 1; $0.gap = .init(neighbor: "d", distance: 0.9) },
         photo("d", 6)]
    }

    func testClassify() {
        XCTAssertEqual(Classifier.classify(photo("a", 0, ["food": 0.8, "tableware": 0.5])).album, .food)
        XCTAssertEqual(Classifier.classify(photo("b", 0, ["food": 0.8]) { $0.isScreenshot = true }).album, .document)
        XCTAssertEqual(Classifier.classify(photo("c", 0, ["beach": 0.7]) { $0.faceCount = 1; $0.faceArea = 0.08 }).album, .people)
        XCTAssertEqual(Classifier.classify(photo("d", 0, ["beach": 0.7]) { $0.faceCount = 1; $0.faceArea = 0.002 }).album, .nature)
    }

    func testCloseRunnerUpLowersConfidence() {
        let clear = Classifier.classify(photo("a", 0, ["food": 0.8])), tied = Classifier.classify(photo("b", 0, ["food": 0.8, "dog": 0.78]))
        XCTAssertGreaterThan(clear.confidence, tied.confidence)
        XCTAssertEqual(tied.runnerUp, .animal)
    }

    func testUnknownGoesToReviewAndOverrideWins() {
        let p = photo("a", 0, [:])
        XCTAssertEqual(Plan.make([p], Criteria(), Overrides()).albums["a"], .review)
        XCTAssertEqual(Plan.make([p], Criteria(), Overrides(moved: ["a": .city])).albums["a"], .city)
    }

    func testThresholdOnlyMovesToReview() {
        let ps = [photo("a", 0, ["food": 0.6]), photo("b", 9000, ["food": 0.9])]
        var s = Criteria(); s.threshold = 0.7
        let plan = Plan.make(ps, s, Overrides())
        XCTAssertEqual(plan.counts[.review], 1); XCTAssertEqual(plan.counts[.food], 1)
        s.threshold = 0.5
        XCTAssertEqual(Plan.make(ps, s, Overrides()).counts[.review], 0)
    }

    func testGroupsFollowSimilarity() {
        var s = Criteria()
        XCTAssertEqual(Plan.make(burst(), s, Overrides()).groups.map(\.members), [["a", "b", "c"]])
        s.similarity = 1
        XCTAssertEqual(Plan.make(burst(), s, Overrides()).groups.map(\.members), [["a", "b", "c", "d"]])
        s.similarity = 0.1
        XCTAssertTrue(Plan.make(burst(), s, Overrides()).groups.isEmpty)
    }

    func testStaleGapAndLongPauseBreakGroups() {
        var ps = burst(); ps[0].gap = .init(neighbor: "deleted", distance: 0)
        XCTAssertEqual(Plan.make(ps, Criteria(), Overrides()).groups.first?.members, ["b", "c"])
        var far = Array(burst().prefix(2)); far[1].date = t0.addingTimeInterval(4000)
        XCTAssertTrue(Plan.make(far, Criteria(), Overrides()).groups.isEmpty)
    }

    func testWeightsChangePickAndUserPickWins() {
        var s = Criteria()
        let g = Plan.make(burst(), s, Overrides()).groups[0]
        XCTAssertEqual(g.best, "b"); XCTAssertEqual(g.reason, "표정이 가장 좋아요")
        s.faceWeight = 0
        XCTAssertEqual(Plan.make(burst(), s, Overrides()).groups[0].best, "c")
        let mine = Plan.make(burst(), s, Overrides(picked: ["a"]))
        XCTAssertEqual(mine.groups[0].chosen, "a"); XCTAssertEqual(mine.groups[0].best, "c")
        XCTAssertTrue(mine.prints.contains("a"))
        XCTAssertTrue(mine.groupsToReview(5, Overrides(picked: ["a"])).isEmpty)
    }

    func testPrintsSkipDocumentsAndDuplicates() {
        var s = Criteria(); s.printRatio = 1
        let ps = burst() + [photo("doc", 99_999, ["receipt": 0.9])]
        XCTAssertEqual(Plan.make(ps, s, Overrides()).prints, ["b", "d"])
        XCTAssertEqual(Plan.make(ps, s, Overrides(printed: ["b": false, "doc": true])).prints, ["d", "doc"])
    }

    func testRecordRoundTripAndCounts() throws {
        let ps = burst()
        XCTAssertEqual(try JSONDecoder().decode([PhotoRecord].self, from: JSONEncoder().encode(ps)), ps)
        let c = Plan.make(ps, Criteria(), Overrides()).counts
        XCTAssertEqual(Album.allCases.filter { $0 != .print }.reduce(0) { $0 + (c[$1] ?? 0) }, ps.count)
    }

    func testGalaxyStaysInsideDisc() {
        let d = Disc(width: 390, height: 300)
        for s in Star.layout(3000) { let p = d.point(s, rotation: 1); XCTAssertLessThan((p.x * p.x + p.y * p.y).squareRoot(), d.radius * 1.12) }
        XCTAssertGreaterThan(d.tile(30), d.tile(3000))
    }

    func testLargeLibraryIsFastEnoughForSliders() {
        let ps = (0..<8000).map { i in photo("p\(i)", Double(i) * 50, ["food": 0.6, "beach": 0.3]) { $0.gap = .init(neighbor: "p\(i + 1)", distance: Double(i % 7) / 7) } }
        measure { _ = Plan.make(ps, Criteria(), Overrides()) }
    }
}
