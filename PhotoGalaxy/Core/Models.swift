import Foundation

/// 사진이 들어가는 폴더. 앞의 여섯 개가 내용 분류, `review`는 확신이 낮은 사진, `print`는 잘 나온 사진 모음.
enum Album: Int, CaseIterable, Codable, Sendable, Identifiable {
    case people, food, nature, animal, city, document, review, print

    var id: Int { rawValue }
    static let content: [Album] = [.people, .food, .nature, .animal, .city, .document]

    var name: String {
        switch self {
        case .people: "사람"
        case .food: "음식·카페"
        case .nature: "풍경"
        case .animal: "동물"
        case .city: "거리·건물"
        case .document: "캡처·문서"
        case .review: "확인 필요"
        case .print: "인화함"
        }
    }
}

struct LabelHit: Codable, Sendable, Equatable {
    var name: String
    var confidence: Double
}

/// 사진 한 장의 분석 결과. 판단이 아니라 관찰값만 저장해서, 기준을 바꿔도 다시 분석하지 않아요.
struct PhotoRecord: Codable, Sendable, Identifiable, Equatable {
    static let currentVersion = 1

    var id: String
    var date: Date
    var version = PhotoRecord.currentVersion
    var isScreenshot = false
    var isUtility = false
    var labels: [LabelHit] = []
    var faceCount = 0
    /// 얼굴이 화면에서 차지하는 비율(0...1)
    var faceArea = 0.0
    /// 눈 뜸·웃음·얼굴 품질. 얼굴이 없으면 nil
    var face: Double?
    var sharpness = 0.0
    var light = 0.5
    /// Apple Vision의 미적 점수(-1...1)
    var aesthetic = 0.0
    /// 바로 다음(더 최근) 사진과의 거리
    var gap: Gap?

    struct Gap: Codable, Sendable, Equatable {
        var neighbor: String
        var distance: Double
    }
}

struct Criteria: Codable, Sendable, Equatable {
    /// 이 확신 이상일 때만 자동으로 앨범에 담아요
    var threshold = 0.5
    /// 비슷한 사진으로 볼 거리
    var similarity = 0.45
    var faceWeight = 0.7
    var sharpWeight = 0.6
    var lightWeight = 0.4
    /// 전체 중 인화함에 담을 비율
    var printRatio = 0.08
    /// 직접 확인할 비슷한 사진 묶음 수. 나머지는 추천대로 골라요
    var reviewLimit = 5
    var speed = 1.0
    var scope = Scope.all

    enum Scope: String, Codable, CaseIterable, Sendable {
        case month, year, all
        var name: String {
            switch self {
            case .month: "최근 30일"
            case .year: "최근 1년"
            case .all: "전체"
            }
        }
        func start(from now: Date) -> Date? {
            switch self {
            case .month: now.addingTimeInterval(-30 * 86_400)
            case .year: now.addingTimeInterval(-365 * 86_400)
            case .all: nil
            }
        }
    }
}

/// 사용자가 직접 정한 것. 자동 판단보다 항상 우선해요.
struct Overrides: Codable, Sendable, Equatable {
    var moved: [String: Album] = [:]
    var printed: [String: Bool] = [:]
    /// 비슷한 사진 묶음에서 직접 고르거나 확인한 사진
    var picked: Set<String> = []
}
