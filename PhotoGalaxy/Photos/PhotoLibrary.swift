import Photos
import UIKit

/// 사진 앱과 만나는 유일한 곳. 읽기와 앨범에 담기만 하고, 사진을 지우는 코드는 없어요.
enum PhotoLibrary {
    static var canRead: Bool {
        let s = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        return s == .authorized || s == .limited
    }

    /// 오래된 순서로 돌려줘요
    static func assets(since start: Date?) -> [PHAsset] {
        let o = PHFetchOptions()
        o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        if let start { o.predicate = NSPredicate(format: "creationDate >= %@", start as NSDate) }
        var out: [PHAsset] = []
        PHAsset.fetchAssets(with: .image, options: o).enumerateObjects { a, _, _ in
            if a.creationDate != nil { out.append(a) }
        }
        return out
    }

    /// 백그라운드에서만 부르세요(동기). 아이폰에 있는 만큼만 읽고 iCloud에서 내려받지는 않아요.
    static func image(_ asset: PHAsset, side: CGFloat, fill: Bool = false) -> UIImage? {
        for mode in [PHImageRequestOptionsDeliveryMode.highQualityFormat, .fastFormat] {
            let o = PHImageRequestOptions()
            o.isSynchronous = true
            o.isNetworkAccessAllowed = false
            o.deliveryMode = fill ? .fastFormat : mode
            o.resizeMode = .fast
            var out: UIImage?
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: side, height: side),
                                                  contentMode: fill ? .aspectFill : .aspectFit, options: o) { img, _ in out = img }
            if let out { return out }
        }
        return nil
    }

    /// 화면에 크게 보여줄 때. 원본이 iCloud에 있으면 내려받아요.
    static func display(_ id: String, side: CGFloat) async -> UIImage? {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return nil }
        let o = PHImageRequestOptions()
        o.isNetworkAccessAllowed = true
        o.deliveryMode = .highQualityFormat
        o.resizeMode = .fast
        return await withCheckedContinuation { c in
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: side, height: side), contentMode: .aspectFill, options: o) { img, _ in
                c.resume(returning: img)
            }
        }
    }
}

/// 정리 결과를 사진 앱의 '사진 은하' 폴더에 앨범으로 저장해요. 원본은 그대로 두고 앨범에 담기만 해요.
enum AlbumWriter {
    private struct Saved: Codable {
        var folder: String?
        var albums: [Int: String] = [:]
        /// 이 앱이 담은 사진. 직접 담은 사진은 건드리지 않으려고 기억해요
        var contents: [Int: Set<String>] = [:]
    }

    private final class Made: @unchecked Sendable { var folder: String?; var albums: [Int: String] = [:] }

    static func save(_ targets: [Album: Set<String>]) async throws {
        try await Task.detached(priority: .userInitiated) { try write(targets) }.value
    }

    private static func write(_ targets: [Album: Set<String>]) throws {
        var saved: Saved = Disk.load("albums.json") ?? Saved()
        let folder = saved.folder.flatMap { PHCollectionList.fetchCollectionLists(withLocalIdentifiers: [$0], options: nil).firstObject }
        func collection(_ a: Album) -> PHAssetCollection? {
            saved.albums[a.rawValue].flatMap { PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [$0], options: nil).firstObject }
        }
        let missing = targets.keys.filter { !(targets[$0] ?? []).isEmpty && collection($0) == nil }.sorted { $0.rawValue < $1.rawValue }

        if !missing.isEmpty {
            let made = Made()
            try PHPhotoLibrary.shared().performChangesAndWait {
                let children = missing.compactMap { a -> PHObjectPlaceholder? in
                    let p = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: a.name).placeholderForCreatedAssetCollection
                    made.albums[a.rawValue] = p.localIdentifier
                    return p
                }
                let list: PHCollectionListChangeRequest?
                if let folder {
                    list = PHCollectionListChangeRequest(for: folder)
                } else {
                    let r = PHCollectionListChangeRequest.creationRequestForCollectionList(withTitle: "사진 은하")
                    made.folder = r.placeholderForCreatedCollectionList.localIdentifier
                    list = r
                }
                list?.addChildCollections(children as NSArray)
            }
            if let f = made.folder { saved.folder = f }
            for (k, v) in made.albums { saved.albums[k] = v; saved.contents[k] = [] }
            try Disk.save(saved, "albums.json")
        }

        for (album, want) in targets {
            guard let c = collection(album) else { continue }
            var have: Set<String> = []
            PHAsset.fetchAssets(in: c, options: nil).enumerateObjects { a, _, _ in have.insert(a.localIdentifier) }
            let add = Array(want.subtracting(have)), drop = Array((saved.contents[album.rawValue] ?? []).intersection(have).subtracting(want))
            if !add.isEmpty || !drop.isEmpty {
                let adding = PHAsset.fetchAssets(withLocalIdentifiers: add, options: nil), dropping = PHAsset.fetchAssets(withLocalIdentifiers: drop, options: nil)
                try PHPhotoLibrary.shared().performChangesAndWait {
                    let r = PHAssetCollectionChangeRequest(for: c)
                    r?.addAssets(adding)
                    r?.removeAssets(dropping) // 앨범에서만 빠지고 사진은 남아요
                }
            }
            saved.contents[album.rawValue] = want
            try Disk.save(saved, "albums.json")
        }
    }
}

enum Disk {
    private static var root: URL {
        let u = URL.applicationSupportDirectory.appending(path: "PhotoGalaxy")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    static func load<T: Decodable>(_ name: String) -> T? {
        guard let d = try? Data(contentsOf: root.appending(path: name)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: d)
    }
    static func save<T: Encodable>(_ v: T, _ name: String) throws {
        try JSONEncoder().encode(v).write(to: root.appending(path: name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
