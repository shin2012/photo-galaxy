import CoreImage
import Photos
import UIKit
import Vision

/// 사진 한 장을 기기 안에서만 분석해요.
enum Analyzer {
    final class Print: @unchecked Sendable {
        let value: VNFeaturePrintObservation
        init(_ v: VNFeaturePrintObservation) { value = v }
        func distance(_ o: Print) -> Double {
            var d: Float = 0
            do { try value.computeDistance(&d, to: o.value) } catch { return 99 }
            return Double(d)
        }
    }

    private static let faces = CIDetector(ofType: CIDetectorTypeFace, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyLow])

    private static let faceLock = NSLock()

    static func analyze(_ asset: PHAsset) -> (PhotoRecord, Print?)? {
        autoreleasepool {
            guard let image = PhotoLibrary.image(asset, side: 512)?.upright, let cg = image.cgImage else { return nil }
            var r = PhotoRecord(id: asset.localIdentifier, date: asset.creationDate ?? .distantPast)
            r.isScreenshot = asset.mediaSubtypes.contains(.photoScreenshot)
            let handler = VNImageRequestHandler(cgImage: cg, options: [:])

            // 하나가 실패해도 나머지는 쓰도록 따로 실행해요
            let classify = VNClassifyImageRequest()
            try? handler.perform([classify])
            r.labels = (classify.results ?? []).filter { $0.confidence > 0.1 }.prefix(24)
                .map { LabelHit(name: $0.identifier, confidence: Double($0.confidence)) }

            let aesthetics = VNCalculateImageAestheticsScoresRequest()
            try? handler.perform([aesthetics])
            if let a = aesthetics.results?.first { r.aesthetic = Double(a.overallScore); r.isUtility = a.isUtility }

            let face = VNDetectFaceCaptureQualityRequest()
            try? handler.perform([face])
            if let found = face.results, !found.isEmpty {
                r.faceCount = found.count
                r.faceArea = found.reduce(0) { $0 + Double($1.boundingBox.width * $1.boundingBox.height) }
                let quality = found.reduce(0) { $0 + Double($1.faceCaptureQuality ?? 0.5) } / Double(found.count)
                r.face = expression(cg).map { quality * 0.4 + $0 * 0.6 } ?? quality * 0.7
            }

            (r.sharpness, r.light) = tone(cg)
            return (r, featurePrint(handler))
        }
    }

    static func featurePrint(_ asset: PHAsset) -> Print? {
        autoreleasepool {
            guard let cg = PhotoLibrary.image(asset, side: 512)?.upright.cgImage else { return nil }
            return featurePrint(VNImageRequestHandler(cgImage: cg, options: [:]))
        }
    }

    private static func featurePrint(_ handler: VNImageRequestHandler) -> Print? {
        let r = VNGenerateImageFeaturePrintRequest()
        try? handler.perform([r])
        return r.results?.first.map(Print.init)
    }

    /// 눈을 떴는지, 웃는지 (여러 명이면 평균)
    private static func expression(_ cg: CGImage) -> Double? {
        faceLock.lock()
        defer { faceLock.unlock() }
        let found = faces?.features(in: CIImage(cgImage: cg), options: [CIDetectorSmile: true, CIDetectorEyeBlink: true]).compactMap { $0 as? CIFaceFeature } ?? []
        guard !found.isEmpty else { return nil }
        return found.reduce(0) { $0 + ($1.leftEyeClosed || $1.rightEyeClosed ? 0 : 0.6) + ($1.hasSmile ? 0.4 : 0.1) } / Double(found.count)
    }

    /// 또렷함(라플라시안 평균)과 밝기(중간 밝기에 가까울수록 1)
    private static func tone(_ cg: CGImage) -> (Double, Double) {
        let n = 128
        var px = [UInt8](repeating: 0, count: n * n)
        let ok = px.withUnsafeMutableBytes { b -> Bool in
            guard let c = CGContext(data: b.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n,
                                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            c.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n))
            return true
        }
        guard ok else { return (0, 0.5) }
        var sum = 0, edge = 0
        for y in 1..<n - 1 {
            for x in 1..<n - 1 {
                let i = y * n + x, v = Int(px[i])
                sum += v
                edge += abs(4 * v - Int(px[i - 1]) - Int(px[i + 1]) - Int(px[i - n]) - Int(px[i + n]))
            }
        }
        let count = Double((n - 2) * (n - 2)), mean = Double(sum) / count / 255
        return (Double(edge) / count / 30, max(0, 1 - abs(mean - 0.5) * 2.2))
    }
}

extension UIImage {
    var upright: UIImage {
        guard imageOrientation != .up else { return self }
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        let s = CGSize(width: size.width * scale, height: size.height * scale)
        return UIGraphicsImageRenderer(size: s, format: f).image { _ in draw(in: CGRect(origin: .zero, size: s)) }
    }
}
