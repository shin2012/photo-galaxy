import Photos
import UIKit

/// 작은 사진 수천 장을 큰 그림 한 장에 모아요. 한 번에 그릴 수 있어서 은하가 부드럽게 움직여요.
struct Atlas: @unchecked Sendable {
    static let cell = 64, limit = 3000

    var ids: [String]
    var image: CGImage
    var columns: Int
    var rows: Int

    static func make(_ assets: [PHAsset]) async -> Atlas? {
        await Task.detached(priority: .userInitiated) { build(assets) }.value
    }

    private static func build(_ assets: [PHAsset]) -> Atlas? {
        // 너무 많으면 전체 기간에서 고르게 뽑아요. 개수와 앨범은 항상 전체 기준이에요
        let n = min(assets.count, limit)
        guard n > 0 else { return nil }
        let picked = (0..<n).map { assets[$0 * assets.count / n] }
        let cols = Int(Double(n).squareRoot().rounded(.up)), rows = (n + cols - 1) / cols
        guard let c = CGContext(data: nil, width: cols * cell, height: rows * cell, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.setFillColor(UIColor(white: 0.6, alpha: 1).cgColor)
        c.fill(CGRect(x: 0, y: 0, width: cols * cell, height: rows * cell))
        c.interpolationQuality = .medium
        for (i, a) in picked.enumerated() {
            if Task.isCancelled { return nil }
            autoreleasepool {
                guard let img = PhotoLibrary.image(a, side: CGFloat(cell), fill: true)?.upright.cgImage else { return }
                // CGContext는 아래가 0이라 줄을 뒤집어요
                let box = CGRect(x: i % cols * cell, y: (rows - 1 - i / cols) * cell, width: cell, height: cell)
                let k = max(box.width / CGFloat(img.width), box.height / CGFloat(img.height))
                let w = CGFloat(img.width) * k, h = CGFloat(img.height) * k
                c.saveGState()
                c.clip(to: box)
                c.draw(img, in: CGRect(x: box.midX - w / 2, y: box.midY - h / 2, width: w, height: h))
                c.restoreGState()
            }
        }
        return c.makeImage().map { Atlas(ids: picked.map(\.localIdentifier), image: $0, columns: cols, rows: rows) }
    }

    func thumbnail(_ i: Int) -> UIImage? {
        let s = Atlas.cell
        return image.cropping(to: CGRect(x: i % columns * s, y: i / columns * s, width: s, height: s)).map { UIImage(cgImage: $0) }
    }
}
