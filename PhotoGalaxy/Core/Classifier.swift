import Foundation

/// Vision 라벨을 폴더로 옮기는 규칙. 분류가 마음에 안 들면 `table`에 라벨을 더하면 돼요.
enum Classifier {
    struct Verdict: Equatable, Sendable {
        var album: Album
        var runnerUp: Album
        var confidence: Double
    }

    static let table: [Album: Set<String>] = [
        .people: ["people", "adult", "child", "baby", "teen", "crowd", "selfie", "bride", "groom"],
        .food: ["food", "drink", "coffee", "tea_drink", "dessert", "cake", "bread", "fruit", "vegetable", "meat", "seafood",
                "noodles", "rice", "soup", "salad", "pizza", "sushi", "tableware", "plate", "cup", "mug", "beer", "wine", "cocktail", "ice_cream"],
        .nature: ["sky", "ocean", "beach", "shore", "mountain", "hill", "forest", "tree", "flower", "lake", "river", "waterfall",
                  "sunset_sunrise", "snow", "cloudy", "blue_sky", "night_sky", "grass", "garden", "park", "land", "plant", "foliage", "water_body"],
        .animal: ["animal", "mammal", "dog", "cat", "bird", "fish", "insect", "reptile", "horse", "rabbit", "canine", "feline"],
        .city: ["building", "street", "road", "cityscape", "skyscraper", "bridge", "house", "tower", "storefront", "car", "vehicle",
                "bus", "train", "train_station", "sidewalk", "castle", "temple", "church", "structure"],
        .document: ["document", "printed_page", "receipt", "handwriting", "map", "chart", "diagram", "screenshot", "book",
                    "newspaper", "whiteboard", "text", "credit_card", "identity_document"],
    ]

    /// 넓은 상위 라벨은 다른 라벨과 자주 같이 나와서 조금 낮춰 봐요.
    static let broad: [String: Double] = ["structure": 0.55, "land": 0.6, "plant": 0.75, "sky": 0.7, "blue_sky": 0.7, "cloudy": 0.7, "tableware": 0.7,
                                          "vehicle": 0.8, "tree": 0.75, "grass": 0.7, "text": 0.7, "people": 0.85, "adult": 0.85, "foliage": 0.7]

    static func scores(_ p: PhotoRecord) -> [Album: Double] {
        var out: [Album: Double] = [:]
        for album in Album.content {
            let words = table[album] ?? []
            out[album] = p.labels.reduce(0) { best, hit in
                words.contains(hit.name) ? max(best, hit.confidence * (broad[hit.name] ?? 1)) : best
            }
        }
        if p.faceCount > 0 {
            // 배경에 작게 찍힌 얼굴은 약하게, 크게 찍힌 얼굴은 강하게
            out[.people] = max(out[.people] ?? 0, min(0.98, 0.45 + p.faceArea * 8))
        }
        if p.isUtility { out[.document] = max(out[.document] ?? 0, 0.6) }
        if p.isScreenshot { out[.document] = 1 }
        return out
    }

    static func classify(_ p: PhotoRecord) -> Verdict {
        let ranked = scores(p).sorted { ($0.value, -$0.key.rawValue) > ($1.value, -$1.key.rawValue) }
        let top = ranked[0], next = ranked[1]
        if p.isScreenshot { return Verdict(album: .document, runnerUp: next.key, confidence: 1) }
        guard top.value > 0 else { return Verdict(album: .nature, runnerUp: .city, confidence: 0) }
        // 2등이 바짝 붙어 있을수록 확신을 깎아요
        let ratio = next.value / top.value
        return Verdict(album: top.key, runnerUp: next.key, confidence: top.value * (1 - 0.35 * pow(ratio, 3)))
    }
}
